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
import '../../domain/models/photo_order.dart';
import 'photo_review.dart';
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

  /// True if one of the photos has just arrived.
  bool isNew = false;

  /// Leaves out the photos for which [replace] returns null. If one of a pair is
  /// left, it stays alone. Returns false if nothing is left.
  bool update(PhotoEntry? Function(PhotoEntry) replace) {
    final oldPartner = partner;
    final left = [
      replace(photo),
      if (oldPartner != null) replace(oldPartner),
    ].nonNulls.toList();
    if (left.isEmpty) return false;
    photo = left.first;
    partner = left.length > 1 ? left.last : null;
    return true;
  }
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

  // Steps chosen early by peekNextPhoto(), so that they can be loaded before
  // it is their turn: one with a newly arrived picture, and one picked by the
  // strategy. The second one waits as long as there are new pictures.
  _HistoryStep? _upcomingNew;
  _HistoryStep? _upcoming;
  (PhotoOrder, bool)? _upcomingOrder;
  bool _wasOnlyPhoto = false; // When _upcoming was picked

  // Newly arrived pictures, waiting to be shown before the normal order resumes
  static const maxWaitingNewPhotos = 20;
  final List<PhotoEntry> _newPhotos = [];
  Set<String> _knownPaths = {};
  String? _knownSource;
  bool _isReinitializing = false;
  bool _isShowingNewPhoto = false;

  // While it is there, it decides what comes next instead of everything above
  PhotoReview? _review;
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
  bool get hasNewPhotos =>
      _upcomingNew != null || _newPhotos.isNotEmpty;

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
      _review?.update(_repository.photos);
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
    _forgetNewPhotos();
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
      _forgetNewPhotos();
      return;
    }

    final paths = photos.map((p) => p.file.path).toSet();
    final arrived = photos.where((p) => !_knownPaths.contains(p.file.path)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    _knownPaths = paths;
    _newPhotos.removeWhere((p) => !paths.contains(p.file.path));

    if (!_configProvider.showNewPhotosFirst) {
      _forgetNewPhotos();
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

  void _forgetNewPhotos() {
    _newPhotos.clear();
    _upcomingNew = null;
  }

  /// Resets slideshow state (history, current position)
  void _resetState() {
    _history.clear();
    _historyIndex = -1;
    _upcoming = null;
    _review = null;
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

  /// True between [startReview] and [endReview].
  bool get isReviewing => _review != null;

  /// From now on [nextPhoto] and [previousPhoto] go through all photos by the
  /// time they arrived, the latest first, and return null at either end. The
  /// normal order is not touched and continues after [endReview].
  ///
  /// With [only], just the photos at these paths are part of the review.
  Future<void> startReview({Set<String>? only}) async {
    // Photos sent a moment ago may not have been found yet
    await _repository.refresh();
    final photos = _repository.photos
        .where((photo) => only?.contains(photo.file.path) ?? true)
        .toList();
    final arrivals = await readArrivals([for (final p in photos) p.file.path]);
    _isShowingNewPhoto = false;
    // The photos may have changed in the meantime
    _review = PhotoReview(photos, arrivals, readShape: _readShape, only: only)
      ..update(_repository.photos);
  }

  void endReview() => _review = null;

  /// When [photo] arrived on this device. Only known during a review.
  DateTime? arrivalOf(PhotoEntry photo) => _review?.arrivalOf(photo);

  /// A photo seen in the review does not have to be shown as a new one again.
  PhotoEntry? _reviewed(PhotoEntry? photo) {
    if (photo == null) return null;
    bool isIt(PhotoEntry other) => other.file.path == photo.file.path;
    _newPhotos.removeWhere(isIt);
    if (!(_upcomingNew?.update((p) => isIt(p) ? null : p) ?? true)) {
      _upcomingNew = null;
    }
    return photo;
  }

  /// Returns the next newly arrived picture, or null if none is waiting.
  PhotoEntry? nextNewPhoto() {
    if (isReviewing) return null;
    final step = _chooseNewStep();
    if (step == null) return null;
    _upcomingNew = null;
    _orderedStrategy?.markShown(step.photo);
    return _show(step);
  }

  PhotoEntry _show(_HistoryStep step) {
    step.photo.lastShown = DateTime.now();
    _history.add(step);
    // Limit history size to prevent memory leaks (keep last 50)
    if (_history.length > 50) _history.removeAt(0);
    _historyIndex = _history.length - 1;
    _isShowingNewPhoto = step.isNew;
    return step.photo;
  }

  /// Forgets pictures that no longer exist, so that going back and forth does
  /// not lead to an empty screen.
  void _removeMissingFromHistory() {
    final paths = _repository.photos.map((p) => p.file.path).toSet();
    for (var i = _history.length - 1; i >= 0; i--) {
      if (_history[i].update((p) => paths.contains(p.file.path) ? p : null)) {
        continue;
      }
      _history.removeAt(i);
      if (i <= _historyIndex) _historyIndex--;
    }
  }

  PhotoEntry? nextPhoto() {
    if (_review case final review?) return _reviewed(review.next());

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
    final step = _chooseStep();
    _upcoming = null;
    return step == null ? null : _show(step);
  }

  /// The photo that [nextPhoto] will return, unless something changes until
  /// then. Does not move on, so that the photo can be loaded in advance.
  /// [partnerFor] can be asked for it, too.
  PhotoEntry? peekNextPhoto() {
    if (_review case final review?) return review.peekNext();
    if (_historyIndex < _history.length - 1) {
      return _history[_historyIndex + 1].photo;
    }
    return (_chooseNewStep() ?? _chooseStep())?.photo;
  }

  /// What to show when the photo on screen is gone. May be called again before
  /// the new one is on screen, which must not skip a photo in the review.
  PhotoEntry? replaceMissing() {
    if (_review case final review?) return _reviewed(review.current());
    return nextPhoto();
  }

  /// Takes the next newly arrived picture, or returns what was taken before.
  _HistoryStep? _chooseNewStep() {
    bool canShow(PhotoEntry p) => !p.unplayable && p.file.existsSync();
    final chosen = _upcomingNew;
    if (chosen != null &&
        chosen.update((p) => canShow(p) && containsPhoto(p) ? p : null)) {
      return chosen;
    }
    _upcomingNew = null;
    while (_newPhotos.isNotEmpty) {
      final photo = _newPhotos.removeAt(0);
      if (canShow(photo)) {
        return _upcomingNew = _HistoryStep(photo)..isNew = true;
      }
    }
    return null;
  }

  /// Picks a photo from the whole collection, or returns what was picked before.
  /// That is kept as long as it can be shown, because for the strategy it
  /// already counts as shown.
  _HistoryStep? _chooseStep() {
    final photos = _repository.photos.where((p) => !p.unplayable).toList();
    final order = (_configProvider.photoOrder, _configProvider.photoOrderReversed);
    final chosen = _upcoming;
    if (chosen != null &&
        _upcomingOrder == order &&
        // Don't repeat the only photo now that there are others
        (!_wasOnlyPhoto || photos.length == 1)) {
      // A rescan may have replaced the entries
      PhotoEntry? currentEntry(PhotoEntry old) =>
          photos.where((p) => p.file.path == old.file.path).firstOrNull;
      if (chosen.update(currentEntry)) return chosen;
    }
    _upcomingOrder = order;
    _wasOnlyPhoto = photos.length == 1;
    final photo = _playlistStrategy.nextPhoto(photos);
    return _upcoming = photo == null ? null : _HistoryStep(photo);
  }

  PhotoEntry? previousPhoto() {
    if (_review case final review?) return review.previous();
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
  /// returned by [nextPhoto], [previousPhoto], [nextNewPhoto] or
  /// [peekNextPhoto]. Null if [photo] is shown alone.
  ///
  /// Newly arrived photos are paired with each other first. Going back in the
  /// history shows the same pairs again.
  Future<PhotoEntry?> partnerFor(PhotoEntry photo) async {
    if (_review case final review?) return review.partnerFor(photo);
    final step = [
      if (_historyIndex >= 0) _history[_historyIndex],
      if (_historyIndex < _history.length - 1) _history[_historyIndex + 1],
      ?_upcomingNew,
      ?_upcoming,
    ].where((s) => s.photo.file.path == photo.file.path).firstOrNull;
    if (step == null) return null;

    await _readShape(photo);
    for (final newPhoto in _newPhotos.toList()) {
      await _readShape(newPhoto);
    }

    final partner = step.partner;
    if (partner != null && !partner.unplayable) return partner;
    // The latest step and those to come are still open, the others stay as they
    // were shown. It may also be gone or have got a partner while the shapes
    // were read.
    final isOpen = [_history.lastOrNull, _upcomingNew, _upcoming].contains(step);
    if (!isOpen || !_isPairable(photo)) return null;

    bool isSuitable(PhotoEntry candidate) =>
        candidate.file.path != photo.file.path &&
        _isPairable(candidate);

    final newPartner = _newPhotos.where(isSuitable).firstOrNull;
    if (newPartner != null) {
      _newPhotos.remove(newPartner);
      _orderedStrategy?.markShown(newPartner);
      step.isNew = true;
      if (step == _history.lastOrNull) _isShowingNewPhoto = true;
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
    if (_review case final review?) {
      return review.replaceUnplayable(photo, backwards: backwards);
    }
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
  Future<bool> deletePhoto(PhotoEntry photo) async {
    final deleted = await _repository.deletePhoto(photo);
    // Don't wait for the repository to report it
    if (deleted) _review?.update(_repository.photos);
    return deleted;
  }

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
