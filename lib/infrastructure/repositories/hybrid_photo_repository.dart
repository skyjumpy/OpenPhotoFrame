import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../domain/interfaces/photo_repository.dart';
import '../../domain/interfaces/metadata_provider.dart';
import '../../domain/interfaces/storage_provider.dart';
import '../../domain/interfaces/config_provider.dart';
import '../../domain/models/media_type.dart';
import '../../domain/models/photo_entry.dart';

const PermissionRequestOption _devicePhotoPermissionRequest =
    PermissionRequestOption(
      androidPermission: AndroidPermission(
        type: RequestType.image,
        mediaLocation: false,
      ),
    );

/// A PhotoRepository that can switch between FileSystem and MediaStore sources.
/// 
/// - For 'app_folder' and 'local_folder': Uses FileSystem scanning
/// - For 'device_photos': Uses Android MediaStore API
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
  
  // MediaStore mode resources
  Map<String, String> _assetIds = {}; // By file path
  String? _selectedAlbumId;
  bool _mediaStoreListenerRegistered = false;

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
  
  bool get _useMediaStore => _config.activeSourceType == 'device_photos';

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
    
    // Remove MediaStore listener
    if (_mediaStoreListenerRegistered) {
      PhotoManager.removeChangeCallback(_onMediaStoreChanged);
      _mediaStoreListenerRegistered = false;
    }
  }
  
  /// Scan photos based on current configuration
  Future<void> _scan() async {
    if (_useMediaStore) {
      await _scanMediaStore();
      _setupMediaStoreListener();
    } else {
      await _scanFileSystem();
      _setupFileWatcher();
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(pollInterval, (_) {
        if (_runningScan == null) _scanFileSystem(onlyNotifyIfChanged: true);
      });
    }
  }

  // ============================================================
  // FileSystem Mode (App Folder / Local Folder)
  // ============================================================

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

  // ============================================================
  // MediaStore Mode (Device Photos)
  // ============================================================
  
  void _setupMediaStoreListener() {
    if (!_mediaStoreListenerRegistered) {
      PhotoManager.addChangeCallback(_onMediaStoreChanged);
      _mediaStoreListenerRegistered = true;
    }
  }
  
  void _onMediaStoreChanged(dynamic call) {
    _log.info("MediaStore change detected");
    _scanMediaStore();
  }
  
  Future<void> _scanMediaStore() async {
    try {
      // Request permission
      final permission = await PhotoManager.requestPermissionExtend(
        requestOption: _devicePhotoPermissionRequest,
      );
      if (!permission.hasAccess) {
        _log.warning("Photo permission not granted");
        _photos = [];
        _photosController.add(null);
        return;
      }
      
      // Load selected album from config (persistence across restarts)
      final sourceConfig = _config.getSourceConfig('device_photos');
      _selectedAlbumId = sourceConfig['albumId'] as String?;
      _log.fine("Loaded album selection from config: $_selectedAlbumId");
      
      // Get the selected album or use all photos
      List<AssetEntity> assets;
      
      // Common filter options for all album queries
      final filterOption = FilterOptionGroup(
        imageOption: const FilterOption(
          sizeConstraint: SizeConstraint(ignoreSize: true),
        ),
        orders: [const OrderOption(type: OrderOptionType.createDate, asc: false)],
      );
      
      if (_selectedAlbumId != null) {
        // Get specific album - must use same filterOption for proper SQL generation
        final albums = await PhotoManager.getAssetPathList(
          type: RequestType.image,
          filterOption: filterOption,
        );
        _log.fine("Available albums: ${albums.map((a) => '${a.name}(${a.id})').join(', ')}");
        
        // Find the selected album, or null if not found
        AssetPathEntity? album;
        try {
          album = albums.firstWhere((a) => a.id == _selectedAlbumId);
          _log.fine("Found matching album: ${album.name}");
        } catch (e) {
          _log.warning("Selected album not found: $_selectedAlbumId, falling back to all photos");
          album = null;
        }
        
        if (album != null) {
          final count = await album.assetCountAsync;
          _log.fine("Album '${album.name}' has $count photos");
          if (count > 0) {
            assets = await album.getAssetListRange(start: 0, end: count);
          } else {
            // Album is empty
            _log.info("Selected album is empty");
            _photos = [];
            _photosController.add(null);
            return;
          }
        } else {
          // Album not found - fall through to get all photos
          _selectedAlbumId = null;
          assets = await _getAllPhotos();
        }
      } else {
        assets = await _getAllPhotos();
      }
      
      _log.fine("Found ${assets.length} assets in MediaStore");
      
      // Convert AssetEntity to PhotoEntry
      final newPhotos = <PhotoEntry>[];
      final assetIds = <String, String>{};
      
      for (final asset in assets) {
        // Get the actual file
        final file = await asset.file;
        if (file == null) continue;
        assetIds[file.path] = asset.id;
        
        // Preserve existing PhotoEntry instances
        final existingIndex = _photos.indexWhere((p) => p.file.path == file.path);
        
        if (existingIndex != -1) {
          newPhotos.add(_photos[existingIndex]);
        } else {
          // Get GPS coordinates from AssetEntity if available (fast - no file I/O)
          final latLng = await asset.latlngAsync();
          final hasLocation = latLng != null && (latLng.latitude != 0 || latLng.longitude != 0);
          
          // For MediaStore: modifiedDateTime for shuffle, createDateTime as captureDate
          final entry = PhotoEntry(
            file: file,
            date: asset.modifiedDateTime,  // File date for shuffle algorithm
            sizeBytes: asset.width * asset.height,  // Approximate size from dimensions
          );
          // Set EXIF data from MediaStore (already available, no need for lazy loading)
          entry.setExifMetadata(
            captureDate: asset.createDateTime,
            latitude: hasLocation ? latLng.latitude : null,
            longitude: hasLocation ? latLng.longitude : null,
          );
          newPhotos.add(entry);
        }
      }
      
      _photos = newPhotos;
      _assetIds = assetIds;
      _log.info("Scanned ${_photos.length} photos from MediaStore.");
      _photosController.add(null);
      
    } catch (e) {
      _log.severe("Error scanning photos from MediaStore", e);
    }
  }
  
  /// Helper to get all photos from MediaStore
  Future<List<AssetEntity>> _getAllPhotos() async {
    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      filterOption: FilterOptionGroup(
        imageOption: const FilterOption(
          sizeConstraint: SizeConstraint(ignoreSize: true),
        ),
        orders: [const OrderOption(type: OrderOptionType.createDate, asc: false)],
      ),
    );
    
    if (albums.isEmpty) {
      _log.info("No photo albums found");
      return [];
    }
    
    // Use "Recent" or first album (contains all photos)
    final allPhotosAlbum = albums.first;
    final count = await allPhotosAlbum.assetCountAsync;
    return allPhotosAlbum.getAssetListRange(start: 0, end: count);
  }
  
  /// Set the album to scan (for Device Photos mode)
  void setSelectedAlbum(String? albumId) {
    _selectedAlbumId = albumId;
    // Store in config for persistence (including null for "all photos")
    _config.setSourceConfig('device_photos', {'albumId': albumId});
    // Trigger rescan with new album selection
    _scanMediaStore();
  }
  
  /// Get available albums (for UI picker)
  Future<List<AssetPathEntity>> getAvailableAlbums() async {
    final permission = await PhotoManager.requestPermissionExtend(
      requestOption: _devicePhotoPermissionRequest,
    );
    if (!permission.hasAccess) return [];
    
    return PhotoManager.getAssetPathList(type: RequestType.image);
  }

  // ============================================================
  // Common
  // ============================================================

  @override
  Future<void> refresh() => _useMediaStore
      ? _scanMediaStore()
      : _scanFileSystem(onlyNotifyIfChanged: true);

  @override
  Future<bool> deletePhoto(PhotoEntry photo) async {
    final path = photo.file.path;
    try {
      final deleted = _useMediaStore
          ? await _deleteFromMediaStore(path)
          : await _deleteFile(photo.file);
      if (!deleted) return false;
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

  Future<bool> _deleteFile(File file) async {
    if (!await file.exists()) return true;
    try {
      await file.delete();
    } on FileSystemException {
      // Shared folders need a permission on Android 10 and older. Ask for it
      // only now, because the app's own folder works without.
      if (!Platform.isAndroid) rethrow;
      if (!await Permission.storage.request().isGranted) rethrow;
      await file.delete();
    }
    return true;
  }

  Future<bool> _deleteFromMediaStore(String path) async {
    final id = _assetIds[path];
    if (id == null) return false;
    // Needed on Android 10 and older. Newer versions ask the user themselves.
    await Permission.storage.request();
    final deleted = await PhotoManager.editor.deleteWithIds([id]);
    return deleted.contains(id);
  }

  @override
  void dispose() {
    _cleanup();
    _photosController.close();
  }
}
