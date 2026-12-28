import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import '../../domain/interfaces/config_provider.dart';
import '../../domain/interfaces/playlist_strategy.dart';
import '../../domain/models/photo_entry.dart';
import '../../domain/models/photo_order.dart';
import '../services/app_state_file.dart';
import '../services/photo_metadata_index.dart';
import 'weighted_freshness_strategy.dart';

// Based on PhotoOrderStrategy by Michael Taylor (mtayloooor),
// https://github.com/mtayloooor/OpenPhotoFrame, GPL-3.0.

/// Goes through the photos in the order chosen in the settings.
///
/// A different order starts from its beginning. The position is kept when the
/// app is restarted.
class PhotoOrderStrategy implements OrderedPlaylistStrategy {
  PhotoOrderStrategy({
    required ConfigProvider config,
    PhotoMetadataIndex? metadata,
    AppStateFile? state,
    PlaylistStrategy? shuffle,
    DateTime Function()? now,
  }) : _config = config,
       _metadata = metadata ?? PhotoMetadataIndex(),
       _state = state ?? AppStateFile('photo_order.json'),
       _shuffle = shuffle ?? WeightedFreshnessStrategy(),
       _now = now ?? DateTime.now;

  /// The position is written at most this often, to spare the flash memory.
  static const saveInterval = Duration(minutes: 2);

  /// How far ahead a sorted order looks for a partner.
  static const _partnerRange = 10;

  final ConfigProvider _config;
  final PhotoMetadataIndex _metadata;
  final AppStateFile _state;
  final PlaylistStrategy _shuffle;
  final DateTime Function() _now;
  final _log = Logger('PhotoOrderStrategy');

  /// The order that the position below belongs to
  String? _key;

  /// The photo picked last, and where it was in the sorted photos
  String? _lastPath;
  int _lastIndex = -1;

  /// Random order: shown in this round. Sorted order: shown before their turn,
  /// as a partner.
  Set<String> _shown = {};

  /// The sorted order began before all metadata was there
  bool _isProvisional = false;

  // The photos in order, and what they were sorted from
  List<PhotoEntry> _sorted = const [];
  List<PhotoEntry> _sortedFrom = const [];
  String? _sortedKey;
  bool _sortedWithMetadata = false;

  DateTime? _lastSave;
  bool _isLastPickSaved = false;

  @override
  String get id => 'photo_order';

  @override
  String get name => 'Photo order';

  PhotoOrder get _order => _config.photoOrder;

  bool get _isReversed => _order.hasDirection && _config.photoOrderReversed;

  @override
  Future<void> prepare(List<PhotoEntry> availablePhotos) async {
    final state = await _state.load();
    if (state != null && _key == null) {
      try {
        final shown = (state['shown'] as List).cast<String>().toSet();
        _lastPath = state['last'] as String?;
        _lastIndex = state['index'] as int;
        _isProvisional = state['provisional'] as bool;
        _shown = shown;
        _key = state['order'] as String;
      } catch (e) {
        _log.warning('Ignoring the unreadable position in the photo order', e);
        reset();
      }
    }
    if (_order.needsMetadata || _config.pairPortraitPhotos) {
      await _metadata.loadKnown(availablePhotos);
    }
  }

  @override
  PhotoEntry? nextPhoto(List<PhotoEntry> availablePhotos) {
    if (availablePhotos.isEmpty) return null;
    // The shapes of the photos are needed to find a partner
    if (_config.pairPortraitPhotos) _metadata.ensureLoaded(availablePhotos);
    final orderChanged = _followSetting();
    final photo = _order == PhotoOrder.shuffle
        ? _nextRandom(availablePhotos)
        : _nextInOrder(availablePhotos);
    if (photo == null) return null;

    _lastPath = photo.file.path;
    _save(availablePhotos, now: orderChanged);
    return photo;
  }

  @override
  PhotoEntry? nextPartner(
    List<PhotoEntry> availablePhotos,
    bool Function(PhotoEntry) isSuitable,
  ) {
    if (_followSetting() || _lastPath == null) return null;
    final PhotoEntry? partner;
    if (_order == PhotoOrder.shuffle) {
      partner = _shuffle.nextPhoto([
        for (final photo in availablePhotos)
          if (!_shown.contains(photo.file.path) &&
              photo.file.path != _lastPath &&
              isSuitable(photo))
            photo,
      ]);
    } else {
      partner = _sorted
          .skip(_positionAfterLast())
          .take(_partnerRange)
          .where(
            (photo) =>
                !_shown.contains(photo.file.path) &&
                photo.file.path != _lastPath &&
                availablePhotos.contains(photo) &&
                isSuitable(photo),
          )
          .firstOrNull;
    }
    if (partner == null) return null;
    _shown.add(partner.file.path);
    _save(availablePhotos, now: _isLastPickSaved);
    return partner;
  }

  @override
  void markShown(PhotoEntry photo) {
    // In a sorted order a new photo still has its turn between its neighbors
    if (_key == PhotoOrder.shuffle.name) _shown.add(photo.file.path);
  }

  @override
  void reset() {
    _key = null;
    _lastPath = null;
    _lastIndex = -1;
    _shown = {};
    _isProvisional = false;
  }

  /// Starts from the beginning if another order was chosen. Returns true then.
  bool _followSetting() {
    final key = _isReversed ? '${_order.name}_reversed' : _order.name;
    if (key == _key) return false;
    _log.info('Photo order is now $key');
    reset();
    _key = key;
    return true;
  }

  PhotoEntry? _nextRandom(List<PhotoEntry> availablePhotos) {
    var candidates = [
      for (final photo in availablePhotos)
        if (!_shown.contains(photo.file.path)) photo,
    ];
    if (candidates.isEmpty) {
      // Every photo was shown, so the next round begins
      _shown = {};
      candidates = [
        for (final photo in availablePhotos)
          if (photo.file.path != _lastPath) photo,
      ];
      if (candidates.isEmpty) candidates = availablePhotos;
    }
    final photo = _shuffle.nextPhoto(candidates);
    if (photo != null) _shown.add(photo.file.path);
    return photo;
  }

  PhotoEntry _nextInOrder(List<PhotoEntry> availablePhotos) {
    _sort(availablePhotos);
    var index = _positionAfterLast();
    while (index < _sorted.length &&
        _shown.remove(_sorted[index].file.path)) {
      index++; // Was already shown as a partner
    }
    if (index >= _sorted.length) {
      index = 0;
      _shown = {};
    }
    _lastIndex = index;
    return _sorted[index];
  }

  int _positionAfterLast() {
    if (_lastPath == null) return 0;
    final index = _sorted.indexWhere((photo) => photo.file.path == _lastPath);
    // If the last photo is gone, the one after it has moved up to its position
    return index >= 0 ? index + 1 : max(0, _lastIndex);
  }

  void _sort(List<PhotoEntry> availablePhotos) {
    final order = _order;
    var isComplete = true;
    if (order.needsMetadata) {
      isComplete = PhotoMetadataIndex.isComplete(availablePhotos);
      if (!isComplete) _metadata.ensureLoaded(availablePhotos);
    }

    if (!isComplete && _lastPath == null) {
      _isProvisional = true;
    } else if (isComplete && _isProvisional) {
      // Until now the photos could only be sorted by the dates of their files,
      // so the real order starts here
      _isProvisional = false;
      _lastPath = null;
      _lastIndex = -1;
      _shown = {};
    }

    // Sorting thousands of photos takes a moment on a slow frame, so do it only
    // if something changed. While metadata is being loaded the order stays.
    if (_sortedKey == _key &&
        _sortedWithMetadata == isComplete &&
        listEquals(_sortedFrom, availablePhotos)) {
      return;
    }
    _sorted = sortPhotos(availablePhotos, order, reverse: _isReversed);
    _sortedFrom = availablePhotos;
    _sortedKey = _key;
    _sortedWithMetadata = isComplete;
  }

  void _save(List<PhotoEntry> availablePhotos, {required bool now}) {
    final time = _now();
    final lastSave = _lastSave;
    if (!now &&
        lastSave != null &&
        time.difference(lastSave).abs() < saveInterval) {
      _isLastPickSaved = false;
      return;
    }
    _isLastPickSaved = true;
    _lastSave = time;
    // Forget photos that were deleted
    _shown = _shown.intersection({
      for (final photo in availablePhotos) photo.file.path,
    });
    _state.save({
      'order': _key,
      'last': _lastPath,
      'index': _lastIndex,
      'provisional': _isProvisional,
      'shown': _shown.toList(),
    });
  }

  void dispose() => _metadata.dispose();
}
