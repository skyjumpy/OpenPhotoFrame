import 'dart:io';
import 'dart:isolate';

import '../../domain/models/photo_entry.dart';
import '../../domain/models/photo_fit.dart';

/// When each of the files at [paths] arrived in its folder.
typedef ArrivalReader = Future<List<DateTime>> Function(List<String> paths);

/// Reads when files arrived. The modification date is of no use for that,
/// because Syncthing and the upload from phones keep the original one. The
/// system itself sets the change date used here, and nobody can turn it back.
Future<List<DateTime>> readArrivals(List<String> paths) =>
    Isolate.run(() => [for (final path in paths) _arrivalOf(path)]);

DateTime _arrivalOf(String path) => FileStat.statSync(path).changed;

/// What is on the screen at one time: a photo, or a pair of portrait photos.
class _Step {
  _Step(PhotoEntry photo) : photos = [photo];

  final List<PhotoEntry> photos;
}

/// Goes through the photos by the time they arrived, the latest first.
class PhotoReview {
  /// [arrivals] has the time of each of the [photos]. With [only], photos that
  /// arrive later are left out unless they are at one of these paths.
  PhotoReview(
    List<PhotoEntry> photos,
    List<DateTime> arrivals, {
    required Future<void> Function(PhotoEntry) readShape,
    Set<String>? only,
  }) : _readShape = readShape,
       _only = only {
    for (final (index, photo) in photos.indexed) {
      _arrivals[photo.file.path] = arrivals[index];
    }
    _waiting.addAll(photos);
    _sort(_waiting);
  }

  /// How far ahead a second portrait photo is looked for. Not further, or a
  /// new photo would come with a very old one although others are nearer.
  static const _partnerSearch = 10;

  /// Photos form a pair only if they arrived within this time, so that those
  /// of one delivery are not mixed with old ones.
  static const _deliveryTime = Duration(hours: 1);

  final Future<void> Function(PhotoEntry) _readShape;
  final Set<String>? _only;
  final Map<String, DateTime> _arrivals = {};
  final List<PhotoEntry> _waiting = []; // Not reached yet
  final List<_Step> _steps = [];
  int _index = -1;

  // The current step was removed, and _index is at the one before it
  bool _isCurrentGone = false;

  DateTime? arrivalOf(PhotoEntry photo) => _arrivals[photo.file.path];

  void _sort(List<PhotoEntry> photos) => photos.sort((a, b) {
    final byArrival = arrivalOf(b)!.compareTo(arrivalOf(a)!);
    return byArrival != 0 ? byArrival : a.file.path.compareTo(b.file.path);
  });

  /// The photo that [next] will return. Null at the end.
  PhotoEntry? peekNext() {
    while (_index + 1 >= _steps.length) {
      if (_waiting.isEmpty) return null;
      final photo = _waiting.removeAt(0);
      if (!photo.unplayable) _steps.add(_Step(photo));
    }
    return _steps[_index + 1].photos.first;
  }

  PhotoEntry? next() {
    final photo = peekNext();
    if (photo == null) return null;
    _index++;
    _isCurrentGone = false;
    return photo;
  }

  /// The photo to show now. If the last one is gone, that is the one after it,
  /// or else the one before it.
  PhotoEntry? current() => _index >= 0 && !_isCurrentGone
      ? _steps[_index].photos.first
      : next() ?? previous();

  /// Null at the beginning.
  PhotoEntry? previous() {
    final index = _isCurrentGone ? _index : _index - 1;
    if (index < 0) return null;
    _index = index;
    _isCurrentGone = false;
    return _steps[index].photos.first;
  }

  /// The second portrait photo to show next to [photo], if there is one.
  Future<PhotoEntry?> partnerFor(PhotoEntry photo) async {
    final step = _steps
        .where((step) => step.photos.first.file.path == photo.file.path)
        .firstOrNull;
    if (step == null) return null;
    // Steps that others follow stay as they were shown
    if (step.photos.length == 1 && step == _steps.last) {
      final arrival = arrivalOf(photo)!;
      final candidates = _waiting
          .take(_partnerSearch)
          .where((p) => arrival.difference(arrivalOf(p)!).abs() <= _deliveryTime)
          .toList();
      for (final candidate in [photo, ...candidates]) {
        await _readShape(candidate);
      }
      final partner = candidates
          // It may be gone, or used, since the shapes were read
          .where((p) => _isPairable(p) && _waiting.contains(p))
          .firstOrNull;
      if (partner != null &&
          _isPairable(photo) &&
          step.photos.length == 1 &&
          step == _steps.lastOrNull) {
        _waiting.remove(partner);
        step.photos.add(partner);
      }
    }
    return step.photos.length > 1 ? step.photos[1] : null;
  }

  static bool _isPairable(PhotoEntry photo) =>
      !photo.isVideo && !photo.unplayable && isPortraitPhoto(photo.aspectRatio);

  /// Leaves out photos that are gone, and puts those that have just arrived in
  /// front of the ones that are still waiting.
  void update(List<PhotoEntry> photos) {
    final paths = {for (final photo in photos) photo.file.path};
    _arrivals.removeWhere((path, _) => !paths.contains(path));
    _removeWhere((photo) => !paths.contains(photo.file.path));

    final arrived = photos
        .where((photo) => !_arrivals.containsKey(photo.file.path))
        .where((photo) => _only?.contains(photo.file.path) ?? true)
        .toList();
    if (arrived.isEmpty) return;
    for (final photo in arrived) {
      _arrivals[photo.file.path] = _arrivalOf(photo.file.path);
    }
    _sort(arrived);
    _waiting.insertAll(0, arrived);
  }

  /// Leaves out [photo], which can't be shown. Returns what comes instead.
  PhotoEntry? replaceUnplayable(PhotoEntry photo, {required bool backwards}) {
    photo.unplayable = true;
    _removeWhere((other) => other.file.path == photo.file.path);
    return backwards ? previous() ?? next() : next() ?? previous();
  }

  void _removeWhere(bool Function(PhotoEntry) test) {
    _waiting.removeWhere(test);
    for (var i = _steps.length - 1; i >= 0; i--) {
      final photos = _steps[i].photos..removeWhere(test);
      if (photos.isNotEmpty) continue;
      _steps.removeAt(i);
      if (i == _index) _isCurrentGone = true;
      if (i <= _index) _index--;
    }
  }
}
