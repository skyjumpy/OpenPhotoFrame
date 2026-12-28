import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:logging/logging.dart';

import '../../domain/interfaces/metadata_provider.dart';
import '../../domain/models/photo_entry.dart';
import 'app_state_file.dart';
import 'exif_metadata_provider.dart';

// Based on PhotoMetadataIndexer by Michael Taylor (mtayloooor),
// https://github.com/mtayloooor/OpenPhotoFrame, GPL-3.0.

/// Reads the metadata of the files at [paths]: one result per path, in order.
typedef MetadataBatchReader =
    Future<List<ExifMetadata>> Function(List<String> paths);

/// Loads the metadata of all photos in the background, for orders that depend
/// on it. Otherwise it is only loaded when a photo is shown.
///
/// The results are kept in a file, so that every photo is read only once.
class PhotoMetadataIndex {
  PhotoMetadataIndex({AppStateFile? cache, MetadataBatchReader? readBatch})
    : _cache = cache ?? AppStateFile('photo_metadata.json'),
      _readBatch = readBatch ?? _readInIsolate;

  /// Few enough to need little memory, enough to make up for the isolate.
  static const batchSize = 20;

  /// After this many photos the results are saved, so that a restart does not
  /// begin from scratch.
  static const _saveEvery = 200;

  final AppStateFile _cache;
  final MetadataBatchReader _readBatch;
  final _log = Logger('PhotoMetadataIndex');
  bool _isRunning = false;
  bool _isDisposed = false;

  static bool isComplete(List<PhotoEntry> photos) =>
      photos.every((photo) => photo.exifLoaded);

  /// Fills in what is already known from earlier.
  Future<void> loadKnown(List<PhotoEntry> photos) async {
    if (isComplete(photos)) return;
    final known = await _cache.load();
    if (known == null) return;
    for (final photo in photos) {
      if (photo.exifLoaded) continue;
      final values = known[photo.file.path];
      if (values is! List || values.length != 5) continue;
      final [modified, size, captured, latitude, longitude] = values;
      // The file was changed since then
      if (modified != photo.date.millisecondsSinceEpoch ||
          size != photo.sizeBytes) {
        continue;
      }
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
    if (_isRunning || _isDisposed || isComplete(photos)) return;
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
    final missing = photos.where((photo) => !photo.exifLoaded).toList();
    if (missing.isEmpty) return;
    _log.info('Reading the metadata of ${missing.length} photos');

    for (var start = 0; start < missing.length; start += batchSize) {
      if (_isDisposed) return;
      final batch = missing.skip(start).take(batchSize).toList();
      final results = await _readBatch([
        for (final photo in batch) photo.file.path,
      ]);
      for (final (index, photo) in batch.indexed) {
        if (photo.exifLoaded) continue; // Shown in the meantime
        photo.setExifMetadata(
          captureDate: results[index].captureDate,
          latitude: results[index].location?.latitude,
          longitude: results[index].location?.longitude,
        );
      }
      if ((start + batchSize) % _saveEvery == 0) await _save(photos);
    }
    await _save(photos);
    _log.info('Metadata of all photos is loaded');
  }

  Future<void> _save(List<PhotoEntry> photos) => _cache.save({
    for (final photo in photos)
      if (photo.exifLoaded)
        photo.file.path: [
          photo.date.millisecondsSinceEpoch,
          photo.sizeBytes,
          photo.captureDate?.millisecondsSinceEpoch,
          photo.latitude,
          photo.longitude,
        ],
  });

  void dispose() => _isDisposed = true;
}

Future<List<ExifMetadata>> _readInIsolate(List<String> paths) =>
    Isolate.run(() async {
      final provider = ExifMetadataProvider(
        maxBytes: ExifMetadataProvider.minExifBytes,
      );
      return [
        for (final path in paths) await provider.getExifMetadata(File(path)),
      ];
    });
