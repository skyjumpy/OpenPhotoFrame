import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/metadata_provider.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/infrastructure/services/app_state_file.dart';
import 'package:open_photo_frame/infrastructure/services/photo_metadata_index.dart';

/// Taken on 2024-12-25 at 14:30 in Vienna.
const _jpegWithExif =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/4QC6RXhpZgAATU0AKgAAAAgAAodpAAQAAAABAAAAJoglAAQAAAABAAAATAAAAAAAAZADAAIAAAAUAAAAOAAAAAAyMDI0OjEyOjI1IDE0OjMwOjAwAAAEAAEAAgAAAAJOAAAAAAIABQAAAAMAAACCAAMAAgAAAAJFAAAAAAQABQAAAAMAAACaAAAAAAAAADAAAAABAAAADAAAAAEAAAAAAAAAAQAAABAAAAABAAAAFgAAAAEAAAAeAAAAAf/Z';

void main() {
  late Directory directory;
  late List<List<String>> batches;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('metadata_index');
    batches = [];
  });
  tearDown(() => directory.deleteSync(recursive: true));

  AppStateFile cache() =>
      AppStateFile('metadata.json', directory: () async => directory);

  PhotoMetadataIndex newIndex() => PhotoMetadataIndex(
    cache: cache(),
    readBatch: (paths) async {
      batches.add(paths);
      return [
        for (final _ in paths)
          (
            exif: ExifMetadata(
              captureDate: DateTime(2010, 5),
              location: const GpsCoordinates(48, 16),
            ),
            aspectRatio: 0.75,
          ),
      ];
    },
  );

  List<PhotoEntry> newPhotos(int count) => [
    for (var i = 0; i < count; i++)
      PhotoEntry(file: File('/$i.jpg'), date: DateTime(2020), sizeBytes: 1),
  ];

  Future<void> load(PhotoMetadataIndex index, List<PhotoEntry> photos) async {
    index.ensureLoaded(photos);
    // Loaded is not enough: the results also have to be saved
    final file = File('${directory.path}/metadata.json');
    while (!PhotoMetadataIndex.isComplete(photos) || !file.existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  test('reads small batches, and every photo only once', () async {
    final photos = newPhotos(45);
    await load(newIndex(), photos);
    expect([for (final batch in batches) batch.length], [20, 20, 5]);
    expect(photos.last.captureDate, DateTime(2010, 5));

    // After a restart
    batches.clear();
    final again = newPhotos(45);
    await newIndex().loadKnown(again);
    expect(PhotoMetadataIndex.isComplete(again), isTrue);
    expect(again.last.captureDate, DateTime(2010, 5));
    expect(again.last.latitude, 48);
    expect(again.last.aspectRatio, 0.75);

    // Only what was added or changed is read
    final changed = [
      ...newPhotos(44),
      PhotoEntry(file: File('/44.jpg'), date: DateTime(2021), sizeBytes: 1),
      PhotoEntry(file: File('/new.jpg'), date: DateTime(2021), sizeBytes: 1),
    ];
    await load(newIndex(), changed);
    expect(batches, [
      ['/44.jpg', '/new.jpg'],
    ]);
  });

  test('a damaged file is ignored', () async {
    File('${directory.path}/metadata.json').writeAsStringSync('{"/0.jpg": [');
    final photos = newPhotos(1);
    await newIndex().loadKnown(photos);
    expect(photos.single.exifLoaded, isFalse);
  });

  test('reads the date and place of real files in the background', () async {
    File(
      '${directory.path}/IMG-20230704-WA0001.jpg',
    ).writeAsStringSync('no EXIF');
    final file = File('${directory.path}/photo.jpg')
      ..writeAsBytesSync(base64Decode(_jpegWithExif));
    final photos = [
      PhotoEntry(file: file, date: DateTime(2020), sizeBytes: 1),
      PhotoEntry(
        file: File('${directory.path}/IMG-20230704-WA0001.jpg'),
        date: DateTime(2020),
        sizeBytes: 1,
      ),
    ];
    await load(PhotoMetadataIndex(cache: cache()), photos);
    expect(photos.first.captureDate, DateTime(2024, 12, 25, 14, 30));
    expect(photos.first.latitude, closeTo(48.2, 0.001));
    // Nothing inside, so the name counts
    expect(photos.last.captureDate, DateTime(2023, 7, 4));
  });
}
