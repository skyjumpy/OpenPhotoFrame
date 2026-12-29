import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/photo_repository.dart';
import 'package:open_photo_frame/domain/interfaces/playlist_strategy.dart';
import 'package:open_photo_frame/domain/interfaces/storage_provider.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/infrastructure/services/noop_sync_service.dart';
import 'package:open_photo_frame/infrastructure/services/photo_service.dart';
import 'package:open_photo_frame/ui/screens/slideshow_screen.dart';
import 'package:open_photo_frame/ui/widgets/photo_actions_menu.dart';
import 'package:open_photo_frame/ui/widgets/photo_slide.dart';

import 'screen_test_harness.dart';

class _Repository implements PhotoRepository {
  final _controller = StreamController<void>.broadcast();
  bool canDelete = true;

  @override
  List<PhotoEntry> photos = [];

  @override
  Stream<void> get onPhotosChanged => _controller.stream;

  void remove(PhotoEntry photo) {
    photo.file.deleteSync();
    photos = photos.where((p) => p != photo).toList();
    _controller.add(null);
  }

  @override
  Future<bool> deletePhoto(PhotoEntry photo) async {
    if (canDelete) remove(photo);
    return canDelete;
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<void> refresh() async {}

  @override
  Future<void> reinitialize() async {}

  @override
  void dispose() => _controller.close();
}

class _Storage extends Fake implements StorageProvider {
  @override
  bool get isReadOnly => true;

  @override
  Stream<void> get onDirectoryChanged => const Stream.empty();
}

class _FirstPhotoStrategy implements PlaylistStrategy {
  @override
  String get id => 'first';

  @override
  String get name => 'First';

  @override
  PhotoEntry? nextPhoto(List<PhotoEntry> photos) => photos.firstOrNull;
}

void main() {
  late Directory tempDir;
  late _Repository repository;
  late PhotoEntry a;
  late PhotoEntry b;

  setUp(() {
    setUpScreenTest();
    tempDir = Directory.systemTemp.createTempSync('delete_test_');
    PhotoEntry photo(String name) => PhotoEntry(
          file: File('${tempDir.path}/$name')..writeAsBytesSync(testPng),
          date: DateTime(2026),
          sizeBytes: testPng.length,
        );
    a = photo('a.png');
    b = photo('b.png');
    repository = _Repository()..photos = [a, b];
  });
  tearDown(() => tempDir.deleteSync(recursive: true));

  PhotoEntry? shown(WidgetTester tester) =>
      tester.widgetList<PhotoSlide>(find.byType(PhotoSlide)).lastOrNull?.photo;

  /// Lets real file reads and image decoding finish.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> run(
    WidgetTester tester,
    Future<void> Function() body, {
    String source = '',
  }) async {
    final config = MemoryConfig()
      ..activeSourceType = source
      ..syncIntervalMinutes = 0
      ..slideDurationSeconds = 600
      ..transitionDurationMs = 100
      ..showClock = false;
    final service = PhotoService(
      syncProviderFactory: NoOpSyncService.new,
      playlistStrategy: _FirstPhotoStrategy(),
      repository: repository,
      configProvider: config,
      storageProvider: _Storage(),
    );
    await tester.pumpWidget(testApp(config, service, const SlideshowScreen()));
    await settle(tester);
    expect(shown(tester), a);

    await body();

    // Remove the screen and let the background sync loop end
    await tester.pumpWidget(const SizedBox());
    service.dispose();
    await tester.pump(const Duration(minutes: 1));
  }

  Future<void> openDeleteQuestion(WidgetTester tester) async {
    await tester.longPress(find.byType(SlideshowScreen));
    await settle(tester);
    await tester.tap(find.text('Delete photo'));
    await settle(tester);
    expect(find.text('Delete this photo?'), findsOneWidget);
  }

  testWidgets('deletes the photo and shows another one', (tester) async {
    await run(tester, () async {
      await openDeleteQuestion(tester);
      expect(a.file.existsSync(), isTrue);

      await tester.pump(deleteButtonDelay);
      await tester.tap(find.text('Delete'));
      await settle(tester);

      expect(a.file.existsSync(), isFalse);
      expect(shown(tester), b);
    });
  });

  testWidgets('a quick second tap does not delete', (tester) async {
    await run(tester, () async {
      await tester.longPress(find.byType(SlideshowScreen));
      await settle(tester);
      await tester.tap(find.text('Delete photo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Delete'));
      await settle(tester);
      expect(a.file.existsSync(), isTrue);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(a.file.existsSync(), isTrue);
      expect(shown(tester), a);
    });
  });

  testWidgets('closes by itself and keeps the photo', (tester) async {
    await run(tester, () async {
      await openDeleteQuestion(tester);
      await tester.pump(photoMenuIdleTimeout);
      await settle(tester);
      expect(find.text('Delete this photo?'), findsNothing);
      expect(a.file.existsSync(), isTrue);

      await tester.pump(const Duration(seconds: 601)); // Slideshow goes on
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('deleting the last photo shows the empty screen', (tester) async {
    repository.photos = [a];
    await run(tester, () async {
      await openDeleteQuestion(tester);
      await tester.pump(deleteButtonDelay);
      await tester.tap(find.text('Delete'));
      await settle(tester);
      expect(shown(tester), isNull);
      expect(find.text('No photos found'), findsOneWidget);
    });
  });

  testWidgets('says so if the photo cannot be deleted', (tester) async {
    repository.canDelete = false;
    await run(tester, () async {
      await openDeleteQuestion(tester);
      await tester.pump(deleteButtonDelay);
      await tester.tap(find.text('Delete'));
      await settle(tester);
      expect(find.textContaining('could not be deleted'), findsOneWidget);
      expect(shown(tester), a);
    });
  });

  testWidgets('a photo removed by a sync is replaced', (tester) async {
    await run(tester, () async {
      repository.remove(a);
      await settle(tester);
      expect(shown(tester), b);
    });
  });

  testWidgets('a photo removed while the menu is open is replaced afterwards',
      (tester) async {
    await run(tester, () async {
      await tester.longPress(find.byType(SlideshowScreen));
      await settle(tester);
      repository.remove(a);
      await settle(tester);
      expect(shown(tester), a);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(shown(tester), b);
    });
  });

  testWidgets('offers no deletion for photos from a server', (tester) async {
    await run(tester, () async {
      await tester.longPress(find.byType(SlideshowScreen));
      await settle(tester);
      expect(find.text('Delete photo'), findsNothing);
    }, source: 'nextcloud_link');
  });
}
