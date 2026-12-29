import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../domain/interfaces/photo_repository.dart';
import '../../domain/interfaces/metadata_provider.dart';
import '../../domain/interfaces/storage_provider.dart';
import '../../domain/interfaces/config_provider.dart';
import '../../domain/models/media_type.dart';
import '../../domain/models/photo_entry.dart';
import '../services/shared_photo_folders.dart';

/// Finds the photos and videos in the photo folder, which is chosen by the
/// user or filled by a sync service, and follows its changes.
class HybridPhotoRepository implements PhotoRepository {
  final StorageProvider _storageProvider;
  final MetadataProvider _metadataProvider;
  final ConfigProvider _config;
  final _log = Logger('HybridPhotoRepository');

  List<PhotoEntry> _photos = [];
  final _photosController = StreamController<void>.broadcast();
  
  // FileSystem mode resources
  StreamSubscription? _dirWatcher;
  Timer? _pollTimer;
  Timer? _rescanTimer;
  Future<void>? _runningScan;
  bool _scanAgain = false;

  /// How often the photo folder is re-read in filesystem mode.
  ///
  /// The watcher alone is not enough: on Android and Linux it does not report
  /// changes in subfolders, and it can miss files written by other apps
  /// (such as Syncthing) on shared storage.
  final Duration pollInterval;

  /// Collects bursts of file events (many files synced at once) into one scan.
  static const _rescanDelay = Duration(milliseconds: 500);

  /// A video counts as complete once it has not changed for this long.
  static const _videoSettleTime = Duration(seconds: 10);

  HybridPhotoRepository({
    required StorageProvider storageProvider,
    required MetadataProvider metadataProvider,
    required ConfigProvider configProvider,
    this.pollInterval = const Duration(seconds: 15),
  })  : _storageProvider = storageProvider,
        _metadataProvider = metadataProvider,
        _config = configProvider;

  @override
  List<PhotoEntry> get photos => List.unmodifiable(_photos);

  @override
  Stream<void> get onPhotosChanged => _photosController.stream;
  
  @override
  Future<void> initialize() async {
    _log.info("Initializing HybridPhotoRepository...");
    await _scan();
  }
  
  @override
  Future<void> reinitialize() async {
    _log.info("Reinitializing HybridPhotoRepository...");
    
    // 1. Clean up ALL old resources
    await _cleanup();
    
    // 2. Clear photo list
    _photos = [];
    
    // 3. Scan with new configuration
    await _scan();
  }
  
  /// Clean up all resources (watchers, listeners)
  Future<void> _cleanup() async {
    // Stop FileSystem watcher and polling
    _pollTimer?.cancel();
    _pollTimer = null;
    _rescanTimer?.cancel();
    _rescanTimer = null;
    await _dirWatcher?.cancel();
    _dirWatcher = null;
  }
  
  /// Scan photos based on current configuration
  Future<void> _scan() async {
    await _requestAccess();
    await _scanFileSystem();
    _setupFileWatcher();
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(pollInterval, (_) {
      if (_runningScan == null) _scanFileSystem(onlyNotifyIfChanged: true);
    });
  }

  /// Shared folders need a permission, the app's own folder does not.
  Future<void> _requestAccess() async {
    final folder = _config.customPhotoPath ?? '';
    if (!Platform.isAndroid ||
        folder.isEmpty ||
        folder.contains('/Android/data/')) {
      return;
    }
    try {
      if (!await requestPhotoAccess()) {
        _log.warning("Photo permission not granted");
      }
    } catch (e) {
      _log.warning("Could not ask for the photo permission", e);
    }
  }

  void _setupFileWatcher() async {
    try {
      final localDir = await _storageProvider.getPhotoDirectory();
      _dirWatcher = localDir.watch(
        events: FileSystemEvent.all,
        recursive: true,
      ).listen((event) {
        bool shouldScan = false;
        
        if (event is FileSystemMoveEvent) {
          if (event.destination != null && !_isPartFile(event.destination!)) {
            shouldScan = true;
          }
          if (!_isPartFile(event.path)) {
            shouldScan = true;
          }
        } else {
          if (!_isPartFile(event.path)) {
            shouldScan = true;
          }
        }

        if (shouldScan) {
          _log.fine("File change detected: ${event.type} ${event.path}");
          _rescanTimer ??= Timer(_rescanDelay, () {
            _rescanTimer = null;
            _scanFileSystem();
          });
        }
      });
    } catch (e) {
      _log.warning("File watching not supported or failed", e);
    }
  }

  /// Unfinished files change all the time. Syncthing and the upload from phones
  /// keep them hidden.
  bool _isPartFile(String path) =>
      path.endsWith('.part') ||
      path.split(Platform.pathSeparator).last.startsWith('.');

  /// Scans the photo folder. Only one scan runs at a time: a request that comes
  /// in during a scan makes that scan run once more, and completes with it.
  Future<void> _scanFileSystem({bool onlyNotifyIfChanged = false}) {
    if (_runningScan != null) {
      _scanAgain = true;
      return _runningScan!;
    }

    return _runningScan = () async {
      try {
        var notifyAlways = !onlyNotifyIfChanged;
        do {
          _scanAgain = false;
          await _scanFileSystemOnce(notifyAlways: notifyAlways);
          notifyAlways = true;
        } while (_scanAgain && !_photosController.isClosed);
      } finally {
        _runningScan = null;
      }
    }();
  }

  Future<void> _scanFileSystemOnce({required bool notifyAlways}) async {
    try {
      final localDir = await _storageProvider.getPhotoDirectory();
      _log.fine("Scanning photos in: ${localDir.path}");

      final newPhotos = <PhotoEntry>[];

      if (await localDir.exists()) {
        final files = await _listMedia(localDir)
          ..sort((left, right) => left.path.compareTo(right.path));

        // Preserve existing PhotoEntry instances to maintain runtime state
        final existing = {for (final photo in _photos) photo.file.path: photo};

        for (final file in files) {
          final known = existing[file.path];
          if (known != null && !known.unplayable) {
            newPhotos.add(known);
            continue;
          }

          // Only get file stats (EXIF loaded lazily when displayed)
          final stat = await file.stat();
          if (stat.type == FileSystemEntityType.notFound) continue; // Just deleted
          if (_isBeingWritten(file, stat)) continue; // Picked up by a later scan
          if (known != null &&
              known.date == stat.modified &&
              known.sizeBytes == stat.size) {
            newPhotos.add(known); // Still the file that could not be shown
            continue;
          }
          newPhotos.add(PhotoEntry(
            file: file,
            date: stat.modified,  // File date for shuffle algorithm
            sizeBytes: stat.size,
          ));
        }
      } else {
        _log.info("Photo directory does not exist yet.");
      }

      final changed = !listEquals(newPhotos, _photos);
      _photos = newPhotos;
      if ((changed || notifyAlways) && !_photosController.isClosed) {
        _log.info("Scanned ${_photos.length} photos from filesystem.");
        _photosController.add(null);
      }
    } catch (e) {
      _log.severe("Error scanning photos from filesystem", e);
    }
  }

  /// True while a video is probably still being copied into the folder. Unlike
  /// a picture, a video that is cut off usually can't be shown at all.
  /// Syncthing keeps unfinished files hidden, other programs don't.
  bool _isBeingWritten(File file, FileStat stat) =>
      isVideoFile(file.path) &&
      DateTime.now().difference(stat.modified).abs() < _videoSettleTime;

  /// Lists all pictures and videos below [root], skipping hidden files and folders such as
  /// Syncthing's `.stversions` (deleted pictures) or Android's `.thumbnails`.
  Future<List<File>> _listMedia(Directory root) async {
    final images = <File>[];
    final pending = [root];

    while (pending.isNotEmpty) {
      final dir = pending.removeLast();
      try {
        await for (final entity in dir.list(followLinks: false)) {
          final name = entity.path.split(Platform.pathSeparator).last;
          if (name.startsWith('.')) continue;

          if (entity is Directory) {
            pending.add(entity);
          } else if (entity is File && isSlideshowFile(name)) {
            images.add(entity);
          }
        }
      } on FileSystemException catch (e) {
        if (identical(dir, root)) rethrow;
        _log.warning("Skipping folder that cannot be read: ${dir.path}", e);
      }
    }
    return images;
  }

  @override
  Future<void> refresh() => _useMediaStore
      ? _scanMediaStore()
      : _scanFileSystem(onlyNotifyIfChanged: true);

  @override
  Future<bool> deletePhoto(PhotoEntry photo) async {
    final path = photo.file.path;
    try {
      await _deleteFile(photo.file);
    } catch (e) {
      _log.warning("Could not delete $path", e);
      return false;
    }

    _log.info("Deleted $path");
    _photos = _photos.where((p) => p.file.path != path).toList();
    // A scan that is running now may still have seen the file
    if (_runningScan != null) _scanAgain = true;
    if (!_photosController.isClosed) _photosController.add(null);
    return true;
  }

  Future<void> _deleteFile(File file) async {
    if (!await file.exists()) return;
    try {
      await file.delete();
    } on FileSystemException {
      // Shared folders need a permission on Android 10 and older. Ask for it
      // only now, because the app's own folder works without.
      if (!Platform.isAndroid) rethrow;
      if (!await Permission.storage.request().isGranted) rethrow;
      await file.delete();
    }
  }

  @override
  void dispose() {
    _cleanup();
    _photosController.close();
  }
}
