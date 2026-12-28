import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import '../../domain/interfaces/config_provider.dart';
import '../../domain/interfaces/playlist_strategy.dart';
import '../../domain/interfaces/sync_provider.dart';
import '../../domain/interfaces/storage_provider.dart';
import '../../domain/interfaces/photo_repository.dart';
import '../../domain/models/photo_entry.dart';
import '../../domain/models/photo_fit.dart';
import 'photo_shape_reader.dart';

/// Factory function type that creates a SyncProvider from current config
typedef SyncProviderFactory = SyncProvider Function();

enum SyncStatusKind {
  success,
  cancelled,
  error,
}

class SyncStatus {
  const SyncStatus.success()
    : kind = SyncStatusKind.success,
      error = null;

  const SyncStatus.cancelled()
    : kind = SyncStatusKind.cancelled,
      error = null;

  const SyncStatus.error(this.error) : kind = SyncStatusKind.error;

  final SyncStatusKind kind;
  final Object? error;
}

/// What was on the screen at one time: a photo, or a pair of portrait photos.
class _HistoryStep {
  _HistoryStep(this.photo);

  PhotoEntry photo;
  PhotoEntry? partner;
}

class PhotoService extends ChangeNotifier {
  final SyncProviderFactory _syncProviderFactory;
  final PlaylistStrategy _playlistStrategy;
  final PhotoRepository _repository;
  final ConfigProvider _configProvider;
  final StorageProvider _storageProvider;
  final _log = Logger('PhotoService');

  bool _isInitialized = false;
  bool _syncLoopRunning = false;
  
  // Sync state management
  bool _isSyncing = false;
  bool _cancelRequested = false;
  Completer<void>? _currentSyncCompleter;
  SyncProgress? _syncProgress;
  SyncStatus? _syncStatus;
  
  // History management
  final List<_HistoryStep> _history = [];
  int _historyIndex = -1;
  
  // Newly arrived pictures, waiting to be shown before the normal order resumes
  static const maxWaitingNewPhotos = 20;
  final List<PhotoEntry> _newPhotos = [];
  Set<String> _knownPaths = {};
  String? _knownSource;
  bool _isReinitializing = false;
  bool _isShowingNewPhoto = false;
  final _photosChangedController = StreamController<void>.broadcast();
  StreamSubscription? _repositorySubscription;

  // Directory change subscription
  StreamSubscription? _directoryChangeSubscription;

  PhotoService({
    required SyncProviderFactory syncProviderFactory,
    required PlaylistStrategy playlistStrategy,
    required PhotoRepository repository,
    required ConfigProvider configProvider,
    required StorageProvider storageProvider,
  })  : _syncProviderFactory = syncProviderFactory,
        _playlistStrategy = playlistStrategy,
        _repository = repository,
        _configProvider = configProvider,
        _storageProvider = storageProvider;

  OrderedPlaylistStrategy? get _orderedStrategy =>
      switch (_playlistStrategy) {
        final OrderedPlaylistStrategy strategy => strategy,
        _ => null,
      };

  Stream<void> get onPhotosChanged => _photosChangedController.stream;

  /// True if newly arrived pictures are waiting to be shown.
  bool get hasNewPhotos => _newPhotos.isNotEmpty;

  /// True if the picture returned last is a newly arrived one.
  bool get isShowingNewPhoto => _isShowingNewPhoto;
  
  /// Returns true if a sync is currently in progress
  bool get isSyncing => _isSyncing;
  SyncProgress? get syncProgress => _syncProgress;
  SyncStatus? get syncStatus => _syncStatus;

  Future<void> initialize() async {
    if (_isInitialized) return;
    _log.info("Initializing PhotoService...");
    
    // 1. Initialize Repository (Load local photos)
    _repositorySubscription = _repository.onPhotosChanged.listen((_) {
      _detectNewPhotos();
      _removeMissingFromHistory();
      _photosChangedController.add(null);
    });
    await _repository.initialize();
    await _orderedStrategy?.prepare(_repository.photos);
    _rememberCurrentPhotos();
    
    // 2. Listen for directory changes
    _directoryChangeSubscription = _storageProvider.onDirectoryChanged.listen((_) {
      _onDirectoryChanged();
    });
    
    // 3. Start Sync in Background
    _startBackgroundSync();
    
    _isInitialized = true;
  }

  void _updateSyncState({
    bool? isSyncing,
    SyncProgress? progress,
    bool clearProgress = false,
    SyncStatus? status,
    bool clearStatus = false,
  }) {
    var changed = false;

    if (isSyncing != null && _isSyncing != isSyncing) {
      _isSyncing = isSyncing;
      changed = true;
    }

    if (clearProgress) {
      if (_syncProgress != null) {
        _syncProgress = null;
        changed = true;
      }
    } else if (progress != null) {
      _syncProgress = progress;
      changed = true;
    }

    if (clearStatus) {
      if (_syncStatus != null) {
        _syncStatus = null;
        changed = true;
      }
    } else if (status != null && _syncStatus != status) {
      _syncStatus = status;
      changed = true;
    }

    if (changed) {
      notifyListeners();
    }
  }
  
  /// Called when the photo directory changes (e.g., user selected different folder)
  Future<void> _onDirectoryChanged() async {
    _log.info("Photo directory changed, reinitializing...");
    
    // 1. Reset slideshow state (history is no longer valid)
    _resetState();
    
    _orderedStrategy?.reset();
    
    // 2. Reinitialize repository with new directory
    _isReinitializing = true;
    try {
      await _repository.reinitialize();
    } finally {
      _isReinitializing = false;
      _rememberCurrentPhotos();
    }
    
    _log.info("Directory change complete");
  }
  
  /// Identifies the configured photo source. When it changes, all its pictures
  /// are different, but they did not just arrive.
  String get _currentSource {
    final type = _configProvider.activeSourceType;
    final albumId = _configProvider.getSourceConfig(type)['albumId'];
    return '$type|${_configProvider.customPhotoPath}|$albumId';
  }

  /// Takes the current pictures as already known, so none of them counts as new.
  void _rememberCurrentPhotos() {
    _knownPaths = _repository.photos.map((p) => p.file.path).toSet();
    _knownSource = _currentSource;
    _newPhotos.clear();
  }

  /// Queues pictures that were not there at the last change.
  ///
  /// Compares paths instead of file dates, because sync tools such as Syncthing
  /// keep the original date of a picture.
  void _detectNewPhotos() {
    if (_isReinitializing || _knownPaths.isEmpty || _knownSource != _currentSource) {
      _rememberCurrentPhotos();
      return;
    }

    final photos = _repository.photos;
    // Storage may be briefly unavailable. Keep what we know, so that the whole
    // collection does not count as new when it comes back.
    if (photos.isEmpty) {
      _newPhotos.clear();
      return;
    }

    final paths = photos.map((p) => p.file.path).toSet();
    final arrived = photos.where((p) => !_knownPaths.contains(p.file.path)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    _knownPaths = paths;
    _newPhotos.removeWhere((p) => !paths.contains(p.file.path));

    if (!_configProvider.showNewPhotosFirst) {
      _newPhotos.clear();
      return;
    }
    if (arrived.isEmpty) return;

    _log.info("${arrived.length} new photo(s) arrived");
    _newPhotos.addAll(arrived);
    // After a large delivery show only the latest ones. The others are part of
    // the normal order.
    if (_newPhotos.length > maxWaitingNewPhotos) {
      _newPhotos.removeRange(0, _newPhotos.length - maxWaitingNewPhotos);
    }
  }

  /// Resets slideshow state (history, current position)
  void _resetState() {
    _history.clear();
    _historyIndex = -1;
    _isShowingNewPhoto = false;
    _log.info("Slideshow state reset");
  }

  void _startBackgroundSync() {
    if (_syncLoopRunning) return;
    _syncLoopRunning = true;

    unawaited(() async {
      while (_syncLoopRunning) {
      // Read current config values (they might change via settings)
        final intervalMinutes = _configProvider.syncIntervalMinutes;

        // If interval is 0, sync is disabled
        if (intervalMinutes <= 0) {
          _log.info("Auto-sync is disabled. Checking again in 1 minute...");
          await Future.delayed(const Duration(minutes: 1));
          continue;
        }

        // Skip if a sync is already running (e.g., manual sync from settings)
        if (_isSyncing) {
          _log.info("Sync already in progress, skipping scheduled sync");
          await Future.delayed(Duration(minutes: intervalMinutes));
          continue;
        }

        try {
          await _executeSync();
        } catch (e, stackTrace) {
          _log.warning("Scheduled sync failed, will retry on next interval", e, stackTrace);
        }

        // Wait for configured interval before next sync
        await Future.delayed(Duration(minutes: intervalMinutes));
      }
    }());
  }
  
  /// Triggers a manual sync. If a sync is already running, it will be cancelled first.
  /// Returns a Future that completes when the new sync is done.
  Future<void> triggerSync() async {
    _log.info("Manual sync triggered");
    
    // If a sync is already running, request cancellation and wait for it
    if (_isSyncing) {
      _log.info("Cancelling current sync...");
      _cancelRequested = true;
      
      // Wait for the current sync to finish
      if (_currentSyncCompleter != null) {
        await _currentSyncCompleter!.future;
      }
    }
    
    // Now execute the new sync
    await _executeSync();
  }
  
  /// Internal method that actually executes the sync
  Future<void> _executeSync() async {
    // Skip sync if storage is read-only (external user folder)
    if (_storageProvider.isReadOnly) {
      _log.info("Storage is read-only (local folder mode), skipping sync");
      return;
    }
    
    if (_isSyncing) return; // Double-check
    
    _cancelRequested = false;
    _currentSyncCompleter = Completer<void>();
    _updateSyncState(
      isSyncing: true,
      clearProgress: true,
      clearStatus: true,
    );
    
    final deleteOrphaned = _configProvider.deleteOrphanedFiles;
    
    try {
      // Create a fresh SyncProvider with current config settings
      final syncProvider = _syncProviderFactory();
      _log.info("Starting sync (delete orphaned: $deleteOrphaned)");
      await syncProvider.sync(
        deleteOrphanedFiles: deleteOrphaned,
        onProgress: (progress) {
          _updateSyncState(progress: progress);
        },
      );
      
      // Save timestamp of successful sync
      _configProvider.lastSuccessfulSync = DateTime.now();
      await _configProvider.save();
      
      _log.info("Sync completed successfully");
      _updateSyncState(status: const SyncStatus.success());
      // Repository watcher will pick up changes automatically
    } catch (e, stackTrace) {
      if (_cancelRequested) {
        _log.info("Sync was cancelled");
        _updateSyncState(status: const SyncStatus.cancelled());
      } else {
        _log.warning("Sync failed", e, stackTrace);
        _updateSyncState(status: SyncStatus.error(e));
        rethrow;
      }
    } finally {
      _cancelRequested = false;
      _currentSyncCompleter?.complete();
      _currentSyncCompleter = null;
      _updateSyncState(isSyncing: false, clearProgress: true);
    }
  }

  /// Returns the next newly arrived picture, or null if none is waiting.
  PhotoEntry? nextNewPhoto() {
    while (_newPhotos.isNotEmpty) {
      final photo = _newPhotos.removeAt(0);
      if (photo.unplayable) continue;
      if (!photo.file.existsSync()) continue; // Deleted in the meantime
      _addToHistory(photo);
      _orderedStrategy?.markShown(photo);
      _isShowingNewPhoto = true;
      return photo;
    }
    return null;
  }

  void _addToHistory(PhotoEntry photo) {
    photo.lastShown = DateTime.now();
    _history.add(_HistoryStep(photo));
    // Limit history size to prevent memory leaks (keep last 50)
    if (_history.length > 50) _history.removeAt(0);
    _historyIndex = _history.length - 1;
  }

  /// Forgets pictures that no longer exist, so that going back and forth does
  /// not lead to an empty screen.
  void _removeMissingFromHistory() {
    final paths = _repository.photos.map((p) => p.file.path).toSet();
    bool isMissing(PhotoEntry? photo) => !paths.contains(photo?.file.path);
    for (var i = _history.length - 1; i >= 0; i--) {
      final step = _history[i];
      if (isMissing(step.partner)) step.partner = null;
      if (!isMissing(step.photo)) continue;
      final partner = step.partner;
      if (partner != null) {
        // The other photo of the pair stays
        step.photo = partner;
        step.partner = null;
        continue;
      }
      _history.removeAt(i);
      if (i <= _historyIndex) _historyIndex--;
    }
  }

  PhotoEntry? nextPhoto() {
    // 1. If we are in the past, move forward in history
    if (_historyIndex < _history.length - 1) {
      _historyIndex++;
      _isShowingNewPhoto = false;
      return _history[_historyIndex].photo;
    }

    // 2. Newly arrived pictures come before the normal order
    final newPhoto = nextNewPhoto();
    if (newPhoto != null) return newPhoto;
    _isShowingNewPhoto = false;

    // 3. Otherwise, pick one from the whole collection
    final photos = _repository.photos.where((p) => !p.unplayable).toList();
    final photo = _playlistStrategy.nextPhoto(photos);
    
    if (photo != null) {
      _addToHistory(photo);
    }
    return photo;
  }

  PhotoEntry? previousPhoto() {
    _isShowingNewPhoto = false;
    if (_historyIndex < 0) return null;
    if (_historyIndex > 0) {
      _historyIndex--;
      return _history[_historyIndex].photo;
    }
    // If we are at the start, stay there
    return _history[_historyIndex].photo;
  }
  
  /// Returns the second portrait photo to show next to [photo], which was just
  /// returned by [nextPhoto], [previousPhoto] or [nextNewPhoto]. Null if
  /// [photo] is shown alone.
  ///
  /// Newly arrived photos are paired with each other first. Going back in the
  /// history shows the same pairs again.
  Future<PhotoEntry?> partnerFor(PhotoEntry photo) async {
    if (_historyIndex < 0) return null;
    final step = _history[_historyIndex];
    if (step.photo.file.path != photo.file.path) return null;

    await _readShape(photo);
    for (final newPhoto in _newPhotos.toList()) {
      await _readShape(newPhoto);
    }

    final partner = step.partner;
    if (partner != null && !partner.unplayable) return partner;
    // Only the latest step is still open, the others stay as they were shown.
    // It may also be gone or have got a partner while the shapes were read.
    if (_history.lastOrNull != step || !_isPairable(photo)) return null;

    bool isSuitable(PhotoEntry candidate) =>
        candidate.file.path != photo.file.path &&
        _isPairable(candidate);

    final newPartner = _newPhotos.where(isSuitable).firstOrNull;
    if (newPartner != null) {
      _newPhotos.remove(newPartner);
      _orderedStrategy?.markShown(newPartner);
      _isShowingNewPhoto = true;
    }
    final found = newPartner ??
        _orderedStrategy?.nextPartner(_repository.photos, isSuitable);
    if (found == null || !found.file.existsSync()) return null;
    found.lastShown = DateTime.now();
    return step.partner = found;
  }

  bool _isPairable(PhotoEntry photo) =>
      !photo.isVideo &&
      !photo.unplayable &&
      isPortraitPhoto(photo.aspectRatio);

  Future<void> _readShape(PhotoEntry photo) async {
    if (photo.isShapeRead) return;
    final aspectRatio = await readAspectRatio(photo.file);
    if (!photo.isShapeRead) photo.aspectRatio = aspectRatio;
  }

  /// Returns what to show instead of [photo], which this device can't show, and
  /// leaves [photo] out from now on. With [backwards] the search goes back in
  /// the history. Returns null if there is nothing else.
  PhotoEntry? replaceUnplayable(PhotoEntry photo, {bool backwards = false}) {
    photo.unplayable = true;
    for (var i = _history.length - 1; i >= 0; i--) {
      if (!identical(_history[i].photo, photo)) continue;
      _history.removeAt(i);
      if (i < _historyIndex || (i == _historyIndex && !backwards)) {
        _historyIndex--;
      }
    }
    if (_history.isEmpty) _historyIndex = -1;
    if (backwards && _historyIndex > 0) return previousPhoto();
    // Nothing further back, so stay with the oldest one
    if (backwards && _history.isNotEmpty) {
      _historyIndex = 0;
      _isShowingNewPhoto = false;
      return _history.first.photo;
    }
    return nextPhoto();
  }

  /// False if the pictures are downloaded from a server: the next sync would
  /// bring a deleted picture back.
  bool get canDeletePhotos =>
      _configProvider.activeSourceType != 'nextcloud_link';

  /// True if pictures from phones can be added: the folder is read directly,
  /// and no server decides what is in it.
  bool get canReceivePhotos => !const {
    'nextcloud_link',
    'device_photos',
  }.contains(_configProvider.activeSourceType);

  /// Deletes the picture from the device. Returns false if that failed.
  Future<bool> deletePhoto(PhotoEntry photo) => _repository.deletePhoto(photo);

  /// Check if a photo is still in the current photo list
  bool containsPhoto(PhotoEntry photo) {
    return _repository.photos.any((p) => p.file.path == photo.file.path);
  }
  
  @override
  void dispose() {
    _syncLoopRunning = false;
    _directoryChangeSubscription?.cancel();
    _repositorySubscription?.cancel();
    _photosChangedController.close();
    _repository.dispose();
    super.dispose();
  }
}
