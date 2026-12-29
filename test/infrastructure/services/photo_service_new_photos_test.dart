import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/photo_repository.dart';
import 'package:open_photo_frame/domain/interfaces/playlist_strategy.dart';
import 'package:open_photo_frame/domain/interfaces/storage_provider.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/domain/models/photo_order.dart';
import 'package:open_photo_frame/infrastructure/services/json_config_service.dart';
import 'package:open_photo_frame/infrastructure/services/noop_sync_service.dart';
import 'package:open_photo_frame/infrastructure/services/photo_service.dart';

class FakeRepository implements PhotoRepository {
  final _controller = StreamController<void>.broadcast(sync: true);

  @override
  List<PhotoEntry> photos = [];

  @override
  Stream<void> get onPhotosChanged => _controller.stream;

  void update(List<PhotoEntry> newPhotos) {
    photos = newPhotos;
    _controller.add(null);
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<void> refresh() async {}

  @override
  Future<void> reinitialize() async => _controller.add(null);

  @override
  Future<bool> deletePhoto(PhotoEntry photo) async {
    photo.file.deleteSync();
    update(photos.where((p) => p != photo).toList());
    return true;
  }

  @override
  void dispose() => _controller.close();
}

class FakeStorageProvider implements StorageProvider {
  final directoryChanged = StreamController<void>.broadcast();

  @override
  Future<Directory> getPhotoDirectory() async => Directory.systemTemp;

  @override
  bool get isReadOnly => true;

  @override
  Stream<void> get onDirectoryChanged => directoryChanged.stream;
}

/// Always picks the first picture, so anything else must be a new picture.
class FirstPhotoStrategy implements PlaylistStrategy {
  @override
  String get id => 'first';

  @override
  String get name => 'First';

  @override
  PhotoEntry? nextPhoto(List<PhotoEntry> photos) => photos.firstOrNull;
}

class RecordingStrategy extends FirstPhotoStrategy
    implements OrderedPlaylistStrategy {
  final calls = <String>[];

  @override
  Future<void> prepare(List<PhotoEntry> photos) async =>
      calls.add('prepare ${photos.length}');

  @override
  void markShown(PhotoEntry photo) =>
      calls.add('shown ${photo.file.path.split('/').last}');

  @override
  void reset() => calls.add('reset');

  @override
  PhotoEntry? nextPartner(
    List<PhotoEntry> photos,
    bool Function(PhotoEntry) isSuitable,
  ) => null;
}

/// Shows the pictures in turn and counts how many were picked.
class InTurnStrategy implements PlaylistStrategy {
  int picked = 0;

  @override
  String get id => 'turn';

  @override
  String get name => 'Turn';

  @override
  PhotoEntry? nextPhoto(List<PhotoEntry> photos) =>
      photos.isEmpty ? null : photos[picked++ % photos.length];
}

void main() {
  late Directory tempDir;
  late FakeRepository repository;
  late FakeStorageProvider storage;
  late JsonConfigService config;
  late PhotoService service;
  late PhotoEntry old;

  // Sync tools keep the original date, so new pictures can have any date
  PhotoEntry photo(String name, {int year = 2015}) {
    final file = File('${tempDir.path}/$name')..writeAsStringSync('image');
    return PhotoEntry(file: file, date: DateTime(year), sizeBytes: 5);
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('new_photos_test_');
    old = photo('old.jpg', year: 2026);
    repository = FakeRepository()..photos = [old];
    storage = FakeStorageProvider();
    config = JsonConfigService()..syncIntervalMinutes = 0;
    service = PhotoService(
      syncProviderFactory: NoOpSyncService.new,
      playlistStrategy: FirstPhotoStrategy(),
      repository: repository,
      configProvider: config,
      storageProvider: storage,
    );
    await service.initialize();
  });

  tearDown(() async {
    service.dispose();
    await storage.directoryChanged.close();
    await tempDir.delete(recursive: true);
  });

  test('pictures present at start are not new', () {
    repository.update([old]);
    expect(service.hasNewPhotos, isFalse);
    expect(service.nextPhoto(), old);
    expect(service.isShowingNewPhoto, isFalse);
  });

  test('shows arrived pictures once, then resumes the shuffle', () {
    final a = photo('a.jpg', year: 2010);
    final b = photo('b.jpg', year: 2005);
    repository.update([old, a, b]);

    expect(service.nextPhoto(), b);
    expect(service.isShowingNewPhoto, isTrue);
    expect(service.nextPhoto(), a);
    expect(service.isShowingNewPhoto, isTrue);
    expect(service.nextPhoto(), old);
    expect(service.isShowingNewPhoto, isFalse);
  });

  test('goes through the photos of one upload only', () async {
    final a = photo('a.jpg');
    final b = photo('b.jpg');
    repository.update([old, a, b]);
    await service.startReview(only: {a.file.path});
    expect(service.nextPhoto(), a);
    expect(service.peekNextPhoto(), isNull);
    expect(service.nextPhoto(), isNull);

    // Another picture that arrived is still shown first afterwards
    service.endReview();
    expect(service.nextPhoto(), b);
    expect(service.nextPhoto(), old);
  });

  test('tells the photo order about new pictures and other folders', () async {
    final strategy = RecordingStrategy();
    final ordered = PhotoService(
      syncProviderFactory: NoOpSyncService.new,
      playlistStrategy: strategy,
      repository: repository,
      configProvider: config,
      storageProvider: storage,
    );
    await ordered.initialize();
    repository.update([old, photo('a.jpg')]);
    ordered.nextPhoto();
    ordered.nextPhoto();
    storage.directoryChanged.add(null);
    await pumpEventQueue();
    expect(strategy.calls, ['prepare 1', 'shown a.jpg', 'reset']);
  });

  test('skips new pictures that vanish while waiting', () {
    final a = photo('a.jpg', year: 2010);
    final b = photo('b.jpg', year: 2011);
    final c = photo('c.jpg', year: 2012);
    repository.update([old, a, b, c]);

    repository.update([old, b, c]); // a: noticed by the repository
    b.file.deleteSync(); // b: not noticed yet
    expect(service.nextPhoto(), c);
    expect(service.nextPhoto(), old);
  });

  test('a large delivery only queues the latest pictures', () {
    const max = PhotoService.maxWaitingNewPhotos;
    final many = [for (var i = 0; i < max + 30; i++) photo('$i.jpg', year: 1900 + i)];
    repository.update([old, ...many]);

    final shown = [for (var i = 0; i < max; i++) service.nextPhoto()];
    expect(shown, many.sublist(30));
    expect(service.nextPhoto(), old);
  });

  test('collection is not new after storage was briefly unavailable', () {
    final a = photo('a.jpg');
    repository.update([old, a]);
    service.nextPhoto();

    repository.update([]);
    repository.update([old, a]);
    expect(service.hasNewPhotos, isFalse);
  });

  test('pictures of another folder are not new', () async {
    repository.photos = [photo('a.jpg'), photo('b.jpg')];
    storage.directoryChanged.add(null);
    await pumpEventQueue();
    expect(service.hasNewPhotos, isFalse);

    config.customPhotoPath = '/other';
    repository.update([photo('c.jpg')]);
    expect(service.hasNewPhotos, isFalse);

    final d = photo('d.jpg');
    repository.update([...repository.photos, d]);
    expect(service.nextPhoto(), d);
  });

  test('can be switched off', () {
    config.showNewPhotosFirst = false;
    repository.update([old, photo('a.jpg')]);
    expect(service.hasNewPhotos, isFalse);

    config.showNewPhotosFirst = true;
    repository.update(repository.photos);
    expect(service.hasNewPhotos, isFalse);
  });

  test('can go back to earlier pictures after a new one', () {
    service.nextPhoto();
    final a = photo('a.jpg');
    repository.update([old, a]);
    service.nextNewPhoto();

    expect(service.previousPhoto(), old);
    expect(service.isShowingNewPhoto, isFalse);
    expect(service.nextPhoto(), a);
  });

  test('a deleted picture disappears from the history', () async {
    final a = photo('a.jpg');
    final b = photo('b.jpg');
    service.nextPhoto(); // old
    repository.update([old, a, b]);
    expect(service.nextPhoto(), a);
    expect(service.nextPhoto(), b);
    expect(service.previousPhoto(), a);

    expect(await service.deletePhoto(a), isTrue);

    expect(service.containsPhoto(a), isFalse);
    expect(service.nextPhoto(), b);
    expect(service.previousPhoto(), old);
  });

  test('going back after deleting the only picture shown is safe', () async {
    final a = photo('a.jpg');
    service.nextPhoto();
    repository.update([old, a]);
    await service.deletePhoto(old);
    expect(service.previousPhoto(), isNull);
    expect(service.nextPhoto(), a);
  });

  group('a file that cannot be shown', () {
    late PhotoEntry a, b;

    setUp(() {
      a = photo('a.mp4', year: 2010);
      b = photo('b.png', year: 2011);
      service.nextPhoto();
      repository.update([old, a, b]);
      expect([service.nextPhoto(), service.nextPhoto()], [a, b]);
    });

    test('is skipped on the way back, and not picked again', () {
      expect(service.previousPhoto(), a);
      expect(service.replaceUnplayable(a, backwards: true), old);
      expect(service.nextPhoto(), b);
      expect(service.previousPhoto(), old);
    });

    test('is skipped on the way forward', () {
      service.previousPhoto();
      service.previousPhoto();
      expect(service.nextPhoto(), a);
      expect(service.replaceUnplayable(a), b);
      expect(service.previousPhoto(), old);
    });

    test('leaves nothing if it was the only one', () {
      repository.update([a]);
      expect(service.nextPhoto(), a);
      expect(service.replaceUnplayable(a), isNull);
      expect(service.previousPhoto(), isNull);
    });
  });

  group('looking at the next picture', () {
    late InTurnStrategy strategy;
    late PhotoService service;
    late PhotoEntry a, b, c;

    setUp(() async {
      strategy = InTurnStrategy();
      a = photo('a.jpg');
      b = photo('b.jpg');
      c = photo('c.jpg');
      repository.photos = [a, b, c];
      service = PhotoService(
        syncProviderFactory: NoOpSyncService.new,
        playlistStrategy: strategy,
        repository: repository,
        configProvider: config,
        storageProvider: storage,
      );
      await service.initialize();
      expect(service.nextPhoto(), a);
    });

    test('does not move on and picks only once', () {
      expect(service.peekNextPhoto(), b);
      expect(service.peekNextPhoto(), b);
      expect(strategy.picked, 2);
      expect(service.previousPhoto(), a);
      expect(service.nextPhoto(), b);
      expect(service.nextPhoto(), c);
      expect(strategy.picked, 3);
    });

    test('follows the history after going back', () {
      service.nextPhoto();
      expect(service.peekNextPhoto(), c);
      service.previousPhoto();
      expect(service.peekNextPhoto(), b);
      expect(service.nextPhoto(), b);
      expect(service.nextPhoto(), c);
    });

    test('a new picture goes first, the picked one follows', () {
      expect(service.peekNextPhoto(), b);
      final arrived = photo('new.jpg');
      repository.update([a, b, c, arrived]);

      expect(service.peekNextPhoto(), arrived);
      expect(service.isShowingNewPhoto, isFalse);
      expect(service.nextPhoto(), arrived);
      expect(service.isShowingNewPhoto, isTrue);
      expect(service.nextPhoto(), b);
    });

    test('a new picture that vanished is left out', () {
      final arrived = photo('new.jpg');
      repository.update([a, b, c, arrived]);
      arrived.file.deleteSync();
      expect(service.peekNextPhoto(), b);
      expect(service.nextPhoto(), b);
    });

    test('picks another one if the picked one is deleted or unplayable', () {
      expect(service.peekNextPhoto(), b);
      repository.update([a, c]);
      final other = service.peekNextPhoto();
      expect(other, isNot(b));
      expect(service.nextPhoto(), other);

      final next = service.peekNextPhoto()!..unplayable = true;
      expect(service.nextPhoto(), isNot(next));
    });

    test('uses the current entry of a picture after a rescan', () {
      expect(service.peekNextPhoto(), b);
      final rescanned = photo('b.jpg', year: 2020);
      repository.update([a, rescanned, c]);
      expect(service.nextPhoto(), same(rescanned));
    });

    test('picks again if the order was changed', () {
      service.peekNextPhoto();
      config.photoOrder = PhotoOrder.name;
      expect(service.peekNextPhoto(), c);
      config.photoOrderReversed = !config.photoOrderReversed;
      expect(service.peekNextPhoto(), a);
      expect(strategy.picked, 4);
    });

    test('does not repeat the only picture once there are others', () {
      config.showNewPhotosFirst = false;
      repository.update([a]);
      expect(service.peekNextPhoto(), a);
      repository.update([a, old, b, c]);
      expect(service.nextPhoto(), b);
    });
  });

  test('pictures from a server cannot be deleted', () {
    expect(service.canDeletePhotos, isTrue);
    config.activeSourceType = 'nextcloud_link';
    expect(service.canDeletePhotos, isFalse);
  });

  test('pictures from phones go only into a folder that is read directly', () {
    expect(service.canReceivePhotos, isTrue);
    config.activeSourceType = 'nextcloud_link';
    expect(service.canReceivePhotos, isFalse);
  });
}
