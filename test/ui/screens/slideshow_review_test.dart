import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/photo_repository.dart';
import 'package:open_photo_frame/domain/interfaces/playlist_strategy.dart';
import 'package:open_photo_frame/domain/interfaces/storage_provider.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/infrastructure/services/noop_sync_service.dart';
import 'package:open_photo_frame/infrastructure/services/photo_service.dart';
import 'package:open_photo_frame/ui/screens/slideshow_screen.dart';
import 'package:open_photo_frame/ui/widgets/photo_review_bar.dart';
import 'package:open_photo_frame/ui/widgets/photo_slide.dart';

import 'screen_test_harness.dart';

class _Repository implements PhotoRepository {
  final _controller = StreamController<void>.broadcast();

  @override
  List<PhotoEntry> photos = [];

  @override
  Stream<void> get onPhotosChanged => _controller.stream;

  void update(List<PhotoEntry> newPhotos) {
    photos = newPhotos;
    _controller.add(null);
  }

  @override
  Future<bool> deletePhoto(PhotoEntry photo) async {
    photo.file.deleteSync();
    update([...photos]..remove(photo));
    return true;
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

/// Shows every photo once, in the order of the list.
class _InOrder extends Fake implements OrderedPlaylistStrategy {
  final _shown = <PhotoEntry>{};

  @override
  Future<void> prepare(List<PhotoEntry> availablePhotos) async {}

  @override
  void markShown(PhotoEntry photo) => _shown.add(photo);

  @override
  PhotoEntry? nextPhoto(List<PhotoEntry> photos) => nextPartner(
    photos,
    (_) => true,
  );

  @override
  PhotoEntry? nextPartner(
    List<PhotoEntry> photos,
    bool Function(PhotoEntry) isSuitable,
  ) {
    final photo = photos
        .where((photo) => !_shown.contains(photo) && isSuitable(photo))
        .firstOrNull;
    if (photo != null) _shown.add(photo);
    return photo;
  }
}


void main() {
  late Directory tempDir;
  late _Repository repository;
  late MemoryConfig config;

  setUp(() {
    setUpScreenTest();
    tempDir = Directory.systemTemp.createTempSync('review_test_');
    repository = _Repository();
    config = MemoryConfig()
      ..fillLandscapePhotos = true
      ..syncIntervalMinutes = 0
      ..slideDurationSeconds = 600
      ..transitionDurationMs = 100
      ..showClock = false;
  });
  tearDown(() => tempDir.deleteSync(recursive: true));

  /// Lets real file reads and image decoding finish.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// The shape is part of the name, such as "a_300x400".
  Future<PhotoEntry> photo(WidgetTester tester, String name) async {
    final size = name.split('_').last.split('x').map(int.parse).toList();
    return (await tester.runAsync(() async {
      // The system's clock for files is coarse
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.teal, BlendMode.src);
      final image = await recorder.endRecording().toImage(size[0], size[1]);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      return PhotoEntry(
        file: File('${tempDir.path}/$name.png')
          ..writeAsBytesSync(bytes!.buffer.asUint8List()),
        date: DateTime(2026),
        sizeBytes: 1,
      )
        ..aspectRatio = size[0] / size[1]
        ..setExifMetadata(captureDate: DateTime(2020));
    }))!;
  }

  Future<void> run(
    WidgetTester tester,
    List<String> names,
    Future<void> Function() body, {
    Size screen = const Size(1920, 1080),
  }) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repository.photos = [for (final name in names) await photo(tester, name)];
    final service = PhotoService(
      syncProviderFactory: NoOpSyncService.new,
      playlistStrategy: _InOrder(),
      repository: repository,
      configProvider: config,
      storageProvider: _Storage(),
    );
    await tester.pumpWidget(testApp(config, service, const SlideshowScreen()));
    await settle(tester);

    await body();

    // Remove the screen and let the background sync loop end
    await tester.pumpWidget(const SizedBox());
    service.dispose();
    await tester.pump(const Duration(minutes: 1));
  }

  List<PhotoSlide> slides(WidgetTester tester) =>
      tester.widgetList<PhotoSlide>(find.byType(PhotoSlide)).toList();

  String shown(WidgetTester tester) => slides(tester)
      .map((slide) => slide.photo.file.path.split('/').last.split('_').first)
      .join(' ');

  Future<void> swipe(WidgetTester tester, {required bool forward}) async {
    await tester.flingFrom(
      const Offset(960, 500),
      Offset(forward ? -400 : 400, 0),
      2000,
    );
    await settle(tester);
  }

  Future<void> startReview(WidgetTester tester) async {
    await tester.longPress(find.byType(SlideshowScreen));
    await settle(tester);
    await tester.tap(find.text('Look through new photos'));
    await settle(tester);
  }

  double position(WidgetTester tester) => slides(tester).first.position;

  testWidgets('a photo that fills the screen is moved by swiping up and down', (
    tester,
  ) async {
    // 1440 high when it fills the screen, so 360 are hidden
    await run(tester, ['a_400x300', 'b_400x300'], () async {
      final path = repository.photos.first.file.path;
      expect(position(tester), 0);

      final gesture = await tester.startGesture(const Offset(960, 500));
      await gesture.moveBy(const Offset(0, 40)); // Recognized as a swipe
      await gesture.moveBy(const Offset(0, 90));
      await tester.pump();
      expect(position(tester), -0.5);
      // Nothing is stored until the finger is lifted, and the photo stays
      expect(config.getPhotoPosition(path), 0);
      await tester.pump(const Duration(seconds: 700));
      expect(shown(tester), 'a');
      await gesture.up();
      await settle(tester);
      expect(config.getPhotoPosition(path), -0.5);
      expect(position(tester), -0.5);
      expect(shown(tester), 'a');

      // Not beyond the edge
      await tester.dragFrom(const Offset(960, 200), const Offset(0, 800));
      await settle(tester);
      expect(config.getPhotoPosition(path), -1);

      // The other photo has its own position, and the slideshow goes on
      await tester.pump(const Duration(seconds: 601));
      await settle(tester);
      expect(shown(tester), 'b');
      expect(position(tester), 0);
      await swipe(tester, forward: false);
      expect(shown(tester), 'a');
      expect(position(tester), -1);
    });
  });

  testWidgets('a photo shown whole is not moved', (tester) async {
    config.fillLandscapePhotos = false;
    await run(tester, ['a_400x300'], () async {
      await tester.dragFrom(const Offset(960, 200), const Offset(0, 300));
      await settle(tester);
      expect(config.getPhotoPosition(repository.photos.first.file.path), 0);
      expect(shown(tester), 'a');
    });
  });

  testWidgets('each photo of a pair is moved by itself', (tester) async {
    config.pairPortraitPhotos = true;
    await run(tester, ['a_300x400', 'b_300x400'], () async {
      expect(shown(tester), 'a b');
      await tester.dragFrom(const Offset(1600, 200), const Offset(0, -700));
      await settle(tester);
      final [a, b] = repository.photos;
      expect(config.getPhotoPosition(a.file.path), 0);
      expect(config.getPhotoPosition(b.file.path), 1);
    });
  });

  testWidgets('a single portrait photo is adjusted as if it was in a pair', (
    tester,
  ) async {
    config.pairPortraitPhotos = true;
    await run(tester, ['a_300x400', 'b_400x300'], () async {
      await startReview(tester);
      expect(shown(tester), 'b');
      await swipe(tester, forward: true);
      expect(shown(tester), 'a');
      expect(
        tester.getRect(find.byType(PhotoSlide)),
        const Rect.fromLTWH(481.5, 0, 957, 1080),
      );
      expect(find.textContaining('Swipe up or down'), findsOneWidget);
      await tester.dragFrom(const Offset(960, 200), const Offset(0, 700));
      await settle(tester);
      expect(config.getPhotoPosition(repository.photos.first.file.path), -1);
    });
  });

  testWidgets('new photos are looked through, the latest first', (
    tester,
  ) async {
    await run(tester, ['a_400x300', 'b_400x300', 'c_400x300'], () async {
      expect(shown(tester), 'a');
      await startReview(tester);
      expect(find.byType(PhotoReviewBar), findsOneWidget);
      expect(find.textContaining('Arrived: '), findsOneWidget);
      expect(shown(tester), 'c');

      // A photo that arrives meanwhile does not interrupt
      repository.update([
        ...repository.photos,
        await photo(tester, 'd_400x300'),
      ]);
      await settle(tester);
      expect(shown(tester), 'c');

      await tester.dragFrom(const Offset(960, 200), const Offset(0, 800));
      await settle(tester);
      expect(shown(tester), 'c');
      expect(position(tester), -1);

      // It waits for the user, and accidental taps do nothing
      await tester.pump(const Duration(minutes: 2));
      await tester.tapAt(const Offset(960, 300));
      await settle(tester);
      expect(shown(tester), 'c');

      final seen = <String>[];
      for (var i = 0; i < 4; i++) {
        await swipe(tester, forward: true);
        seen.add(shown(tester));
      }
      // The next one was already loaded when the new one arrived
      expect(seen, ['b', 'd', 'a', 'a']);
      await swipe(tester, forward: false);
      expect(shown(tester), 'd');

      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(find.byType(PhotoReviewBar), findsNothing);
      expect(shown(tester), 'd');
      // The normal order goes on where it was. The new photo was seen already.
      await swipe(tester, forward: true);
      expect(shown(tester), 'b');
      await swipe(tester, forward: true);
      expect(shown(tester), 'c');
    });
  });

  testWidgets('the slideshow goes on if nobody ends the review', (
    tester,
  ) async {
    config.slideDurationSeconds = 5;
    await run(tester, ['a_400x300', 'b_400x300', 'c_400x300'], () async {
      await startReview(tester);
      expect(shown(tester), 'c');
      await tester.pump(reviewIdleTimeout);
      await tester.pump();
      expect(find.byType(PhotoReviewBar), findsNothing);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(shown(tester), 'b'); // The normal order, a was shown before
    });
  });

  testWidgets('deleting in the review continues with the next photo', (
    tester,
  ) async {
    await run(tester, ['a_400x300', 'b_400x300', 'c_400x300'], () async {
      await startReview(tester);
      for (final next in ['b', 'a', '']) {
        await tester.longPress(find.byType(SlideshowScreen));
        await settle(tester);
        await tester.tap(find.text('Delete photo'));
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Delete'));
        await settle(tester);
        expect(shown(tester), next);
      }
    });
  });
}
