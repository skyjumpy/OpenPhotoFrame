import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import '../../domain/interfaces/config_provider.dart';
import '../../domain/interfaces/playlist_strategy.dart';
import '../../domain/interfaces/sync_provider.dart';
import '../../domain/interfaces/storage_provider.dart';
import '../../domain/interfaces/photo_repository.dart';
import '../../domain/models/photo_entry.dart';
import '../../domain/models/photo_order.dart';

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
  final List<PhotoEntry> _history = [];
  int _historyIndex = -1;

  // Picked early by peekNextPhoto(), and shown when it is its turn
  PhotoEntry? _pickedPhoto;
  (PhotoOrder, bool)? _pickedOrder;
  bool _wasOnlyPhoto = false; // When it was picked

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
    _pickedPhoto = null;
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
    _history.add(photo);
    // Limit history size to prevent memory leaks (keep last 50)
    if (_history.length > 50) _history.removeAt(0);
    _historyIndex = _history.length - 1;
  }

  /// Forgets pictures that no longer exist, so that going back and forth does
  /// not lead to an empty screen.
  void _removeMissingFromHistory() {
    final paths = _repository.photos.map((p) => p.file.path).toSet();
    for (var i = _history.length - 1; i >= 0; i--) {
      if (paths.contains(_history[i].file.path)) continue;
      _history.removeAt(i);
      if (i <= _historyIndex) _historyIndex--;
    }
  }

  PhotoEntry? nextPhoto() {
    // 1. If we are in the past, move forward in history
    if (_historyIndex < _history.length - 1) {
      _historyIndex++;
      _isShowingNewPhoto = false;
      return _history[_historyIndex];
    }

    // 2. Newly arrived pictures come before the normal order
    final newPhoto = nextNewPhoto();
    if (newPhoto != null) return newPhoto;
    _isShowingNewPhoto = false;

    // 3. Otherwise, pick one from the whole collection
    final photo = _pickPhoto();
    _pickedPhoto = null;

    if (photo != null) {
      _addToHistory(photo);
    }
    return photo;
  }

  /// The photo that [nextPhoto] will return, unless something changes until
  /// then. Does not move on, so that the photo can be loaded in advance.
  PhotoEntry? peekNextPhoto() {
    if (_historyIndex < _history.length - 1) return _history[_historyIndex + 1];
    for (final photo in _newPhotos) {
      if (!photo.unplayable && photo.file.existsSync()) return photo;
    }
    return _pickPhoto();
  }

  /// Picks a photo from the whole collection, or returns the one picked before.
  /// It is kept as long as it can be shown, because for the strategy it already
  /// counts as shown.
  PhotoEntry? _pickPhoto() {
    final photos = _repository.photos.where((p) => !p.unplayable).toList();
    final order = (_configProvider.photoOrder, _configProvider.photoOrderReversed);
    final pickedPath = _pickedPhoto?.file.path;
    if (pickedPath != null &&
        _pickedOrder == order &&
        // Don't repeat the only photo now that there are others
        (!_wasOnlyPhoto || photos.length == 1)) {
      // A rescan may have replaced the entry
      for (final photo in photos) {
        if (photo.file.path == pickedPath) return _pickedPhoto = photo;
      }
    }
    _pickedOrder = order;
    _wasOnlyPhoto = photos.length == 1;
    return _pickedPhoto = _playlistStrategy.nextPhoto(photos);
  }

  PhotoEntry? previousPhoto() {
    _isShowingNewPhoto = false;
    if (_historyIndex < 0) return null;
    if (_historyIndex > 0) {
      _historyIndex--;
      return _history[_historyIndex];
    }
    // If we are at the start, stay there
    return _history[_historyIndex];
  }
  
  /// Returns what to show instead of [photo], which this device can't show, and
  /// leaves [photo] out from now on. With [backwards] the search goes back in
  /// the history. Returns null if there is nothing else.
  PhotoEntry? replaceUnplayable(PhotoEntry photo, {bool backwards = false}) {
    photo.unplayable = true;
    for (var i = _history.length - 1; i >= 0; i--) {
      if (!identical(_history[i], photo)) continue;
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
      return _history.first;
    }
    return nextPhoto();
  }

  /// False if the pictures are downloaded from a server: the next sync would
  /// bring a deleted picture back.
  bool get canDeletePhotos =>
      _configProvider.activeSourceType != 'nextcloud_link';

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
