import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/metadata_provider.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/domain/models/photo_order.dart';
import 'package:open_photo_frame/infrastructure/services/app_state_file.dart';
import 'package:open_photo_frame/infrastructure/services/json_config_service.dart';
import 'package:open_photo_frame/infrastructure/services/photo_metadata_index.dart';
import 'package:open_photo_frame/infrastructure/strategies/photo_order_strategy.dart';

class MemoryFile extends Fake implements AppStateFile {
  Map<String, dynamic>? content;
  int saves = 0;

  @override
  Future<Map<String, dynamic>?> load() async => content;

  @override
  Future<void> save(Map<String, dynamic> content) async {
    this.content = content;
    saves++;
  }
}

PhotoEntry photo(String name, {int year = 2020}) => PhotoEntry(
  file: File('/photos/$name'),
  date: DateTime(year),
  sizeBytes: 1,
);

String? nameOf(PhotoEntry? photo) => photo?.file.path.split('/').last;

void main() {
  late JsonConfigService config;
  late MemoryFile state;
  late MemoryFile metadataCache;
  late DateTime now;
  late Completer<List<PhotoMetadata>> metadata;

  setUp(() {
    config = JsonConfigService();
    state = MemoryFile();
    metadataCache = MemoryFile();
    now = DateTime(2026);
    metadata = Completer();
  });

  PhotoOrderStrategy newStrategy() => PhotoOrderStrategy(
    config: config,
    state: state,
    metadata: PhotoMetadataIndex(
      cache: metadataCache,
      readBatch: (_) => metadata.future,
    ),
    now: () => now,
  );

  List<String?> next(
    PhotoOrderStrategy strategy,
    List<PhotoEntry> photos,
    int count,
  ) => [for (var i = 0; i < count; i++) nameOf(strategy.nextPhoto(photos))];

  List<PhotoEntry> numbered(int count) => [
    for (var i = 0; i < count; i++) photo('$i.jpg'),
  ];

  group('random', () {
    test('shows every photo once per round', () {
      final strategy = newStrategy();
      final photos = numbered(30);
      String? last;
      for (var round = 0; round < 5; round++) {
        final shown = next(strategy, photos, 30);
        expect(shown.toSet(), hasLength(30));
        expect(shown.first, isNot(last));
        last = shown.last;
      }
    });

    test('continues the round after a restart', () async {
      final photos = numbered(10);
      final before = newStrategy();
      final shown = <String?>[];
      for (var i = 0; i < 6; i++) {
        shown.addAll(next(before, photos, 1));
        now = now.add(PhotoOrderStrategy.saveInterval);
      }
      final after = newStrategy();
      await after.prepare(photos);
      shown.addAll(next(after, photos, 4));
      expect(shown.toSet(), hasLength(10));
    });

    test('added and deleted photos fit into the round', () {
      final strategy = newStrategy();
      final photos = numbered(10);
      final shown = next(strategy, photos, 5);
      photos.removeWhere((photo) => !shown.contains(nameOf(photo)));
      photos.add(photo('added.jpg'));
      expect(next(strategy, photos, 1), ['added.jpg']);
    });

    test('a newly arrived photo that was already shown does not repeat', () {
      final strategy = newStrategy();
      final photos = numbered(5);
      next(strategy, photos, 1);
      final arrived = photo('arrived.jpg');
      photos.add(arrived);
      strategy.markShown(arrived);
      expect(next(strategy, photos, 4), isNot(contains('arrived.jpg')));
    });

    test('a partner is suitable and counts as shown', () {
      final strategy = newStrategy();
      final photos = numbered(10);
      final shown = next(strategy, photos, 1);
      bool isSuitable(PhotoEntry photo) =>
          ['1.jpg', '2.jpg'].contains(nameOf(photo));
      final expected = {'1.jpg', '2.jpg'}.difference(shown.toSet());
      for (var i = 0; i < expected.length; i++) {
        shown.add(nameOf(strategy.nextPartner(photos, isSuitable)));
      }
      expect(shown.toSet(), containsAll(['1.jpg', '2.jpg']));
      expect(strategy.nextPartner(photos, isSuitable), isNull);
      shown.addAll(next(strategy, photos, 10 - shown.length));
      expect(shown.toSet(), hasLength(10));
    });
  });

  group('sorted', () {
    setUp(() => config.photoOrder = PhotoOrder.name);

    test('starts again after the last photo', () {
      expect(next(newStrategy(), [photo('b'), photo('c'), photo('a')], 4), [
        'a',
        'b',
        'c',
        'a',
      ]);
    });

    test('a changed direction starts from its beginning', () {
      final strategy = newStrategy();
      final photos = numbered(5);
      next(strategy, photos, 2);
      config.photoOrderReversed = true;
      expect(next(strategy, photos, 2), ['4.jpg', '3.jpg']);
    });

    test('continues after a restart, also if the last photo is gone', () async {
      final photos = numbered(10);
      final before = newStrategy();
      for (var i = 0; i < 4; i++) {
        next(before, photos, 1);
        now = now.add(PhotoOrderStrategy.saveInterval);
      }
      final after = newStrategy();
      await after.prepare(photos);
      photos.removeAt(3);
      expect(next(after, photos, 2), ['4.jpg', '5.jpg']);
    });

    test('added photos take their place', () {
      final strategy = newStrategy();
      var photos = [photo('a'), photo('c')];
      next(strategy, photos, 1);
      photos = [...photos, photo('b')];
      expect(next(strategy, photos, 2), ['b', 'c']);
    });

    test('a partner comes from nearby and is left out later', () {
      final strategy = newStrategy();
      final photos = numbered(30);
      expect(next(strategy, photos, 1), ['0.jpg']);
      expect(
        nameOf(strategy.nextPartner(photos, (p) => nameOf(p) == '2.jpg')),
        '2.jpg',
      );
      expect(next(strategy, photos, 2), ['1.jpg', '3.jpg']);
      expect(
        strategy.nextPartner(photos, (p) => nameOf(p) == '20.jpg'),
        isNull,
      );
      // The next round has it again
      expect(next(strategy, photos, 26).last, '29.jpg');
      expect(next(strategy, photos, 3), ['0.jpg', '1.jpg', '2.jpg']);
    });

    test('there is no partner after the last photo', () {
      final strategy = newStrategy();
      final photos = numbered(3);
      next(strategy, photos, 3);
      expect(strategy.nextPartner(photos, (_) => true), isNull);
    });

    test('a partner is not repeated after a restart', () async {
      final photos = numbered(5);
      final before = newStrategy();
      next(before, photos, 1);
      before.nextPartner(photos, (_) => true);
      final after = newStrategy();
      await after.prepare(photos);
      expect(next(after, photos, 1), ['2.jpg']);
    });
  });

  test('the date order begins again once the dates are known', () async {
    config.photoOrder = PhotoOrder.date;
    final photos = [
      photo('a', year: 2001),
      photo('b', year: 2002),
      photo('c', year: 2003),
    ];
    final strategy = newStrategy();
    await strategy.prepare(photos);
    expect(next(strategy, photos, 2), ['a', 'b']); // By the date of the file

    metadata.complete([
      for (final year in [1990, 1970, 1980])
        (exif: ExifMetadata(captureDate: DateTime(year)), aspectRatio: null),
    ]);
    await pumpEventQueue();
    expect(next(strategy, photos, 3), ['b', 'c', 'a']);

    // A photo that arrives later does not start it again
    metadata = Completer();
    final more = [...photos, photo('d', year: 1975)];
    expect(next(strategy, more, 1), ['b']);
    metadata.complete([(exif: const ExifMetadata(), aspectRatio: null)]);
    await pumpEventQueue();
    expect(next(strategy, more, 1), ['d']);
  });

  test('other orders do not read the photo files', () async {
    final photos = numbered(3);
    next(newStrategy(), photos, 3);
    await pumpEventQueue();
    expect(photos.any((photo) => photo.exifLoaded), isFalse);
  });

  test('the position is not written for every photo', () {
    final strategy = newStrategy();
    final photos = numbered(50);
    for (var i = 0; i < 48; i++) {
      next(strategy, photos, 1);
      now = now.add(const Duration(seconds: 5));
    }
    expect(state.saves, 2); // Four minutes
  });

  test('an unreadable position starts from the beginning', () async {
    config.photoOrder = PhotoOrder.name;
    state.content = {'order': 'name', 'last': 7};
    final strategy = newStrategy();
    await strategy.prepare(numbered(3));
    expect(next(strategy, numbered(3), 1), ['0.jpg']);
  });
}
