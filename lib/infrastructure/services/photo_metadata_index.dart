import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:logging/logging.dart';

import '../../domain/interfaces/metadata_provider.dart';
import '../../domain/models/photo_entry.dart';
import 'app_state_file.dart';
import 'exif_metadata_provider.dart';
import 'photo_shape_reader.dart';

// Based on PhotoMetadataIndexer by Michael Taylor (mtayloooor),
// https://github.com/mtayloooor/OpenPhotoFrame, GPL-3.0.

/// What is read from a photo, see [PhotoEntry.aspectRatio] for the shape.
typedef PhotoMetadata = ({ExifMetadata exif, double? aspectRatio});

/// Reads the metadata of the files at [paths]: one result per path, in order.
typedef MetadataBatchReader =
    Future<List<PhotoMetadata>> Function(List<String> paths);

/// Loads the metadata of all photos in the background, for orders that depend
/// on it, and for pairs of portrait photos. Otherwise it is only loaded when a
/// photo is shown.
///
/// The results are kept in a file, so that every photo is read only once.
class PhotoMetadataIndex {
  PhotoMetadataIndex({AppStateFile? cache, MetadataBatchReader? readBatch})
    : _cache = cache ?? AppStateFile(_cacheName),
      _readBatch = readBatch ?? _readInIsolate;

  /// Few enough to need little memory, enough to make up for the isolate.
  static const batchSize = 20;

  /// After this many photos the results are saved, so that a restart does not
  /// begin from scratch.
  static const _saveEvery = 200;

  /// The first version may lack places, because the app did not have the
  /// permission to see them on Android 10 and newer.
  static const _cacheName = 'photo_metadata_2.json';

  final AppStateFile _cache;
  final MetadataBatchReader _readBatch;
  final _log = Logger('PhotoMetadataIndex');
  bool _isRunning = false;
  bool _isDisposed = false;

  /// True if all dates and places are there. The shapes may still be missing.
  static bool isComplete(List<PhotoEntry> photos) =>
      photos.every((photo) => photo.exifLoaded);

  static bool _isDone(PhotoEntry photo) =>
      photo.exifLoaded && photo.isShapeRead;

  /// Fills in what is already known from earlier.
  Future<void> loadKnown(List<PhotoEntry> photos) async {
    if (photos.every(_isDone)) return;
    final known = await _cache.load();
    if (known == null) return;
    for (final photo in photos) {
      if (_isDone(photo)) continue;
      final values = known[photo.file.path];
      if (values is! List || values.length != 6) continue;
      final [modified, size, captured, latitude, longitude, shape] = values;
      // The file was changed since then
      if (modified != photo.date.millisecondsSinceEpoch ||
          size != photo.sizeBytes) {
        continue;
      }
      if (!photo.isShapeRead) photo.aspectRatio = (shape as num?)?.toDouble();
      if (photo.exifLoaded) continue;
      photo.setExifMetadata(
        captureDate: captured is int
            ? DateTime.fromMillisecondsSinceEpoch(captured)
            : null,
        latitude: (latitude as num?)?.toDouble(),
        longitude: (longitude as num?)?.toDouble(),
      );
    }
  }

  /// Starts to load what is missing for [photos], unless that is already
  /// running. Returns at once.
  void ensureLoaded(List<PhotoEntry> photos) {
    if (_isRunning || _isDisposed || photos.every(_isDone)) return;
    _isRunning = true;
    unawaited(() async {
      try {
        await _load(photos);
      } catch (e, stackTrace) {
        _log.warning('Could not load the photo metadata', e, stackTrace);
      } finally {
        _isRunning = false;
      }
    }());
  }

  Future<void> _load(List<PhotoEntry> photos) async {
    await loadKnown(photos);
    final missing = photos.where((photo) => !_isDone(photo)).toList();
    if (missing.isEmpty) return;
    _log.info('Reading the metadata of ${missing.length} photos');

    for (var start = 0; start < missing.length; start += batchSize) {
      if (_isDisposed) return;
      final batch = missing.skip(start).take(batchSize).toList();
      final results = await _readBatch([
        for (final photo in batch) photo.file.path,
      ]);
      for (final (index, photo) in batch.indexed) {
        final (:exif, :aspectRatio) = results[index];
        // Unless it was shown in the meantime
        if (!photo.isShapeRead) photo.aspectRatio = aspectRatio;
        if (photo.exifLoaded) continue;
        photo.setExifMetadata(
          captureDate: exif.captureDate,
          latitude: exif.location?.latitude,
          longitude: exif.location?.longitude,
        );
      }
      if ((start + batchSize) % _saveEvery == 0) await _save(photos);
    }
    await _save(photos);
    _log.info('Metadata of all photos is loaded');
  }

  Future<void> _save(List<PhotoEntry> photos) => _cache.save({
    for (final photo in photos)
      if (_isDone(photo))
        photo.file.path: [
          photo.date.millisecondsSinceEpoch,
          photo.sizeBytes,
          photo.captureDate?.millisecondsSinceEpoch,
          photo.latitude,
          photo.longitude,
          photo.aspectRatio,
        ],
  });

  void dispose() => _isDisposed = true;
}

Future<List<PhotoMetadata>> _readInIsolate(List<String> paths) =>
    Isolate.run(() async {
      final provider = ExifMetadataProvider(
        maxBytes: ExifMetadataProvider.minExifBytes,
      );
      return [
        for (final path in paths)
          (
            exif: await provider.getExifMetadata(File(path)),
            aspectRatio: await readAspectRatio(File(path)),
          ),
      ];
    });
