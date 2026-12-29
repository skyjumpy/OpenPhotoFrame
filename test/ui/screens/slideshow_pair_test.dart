import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/photo_repository.dart';
import 'package:open_photo_frame/domain/interfaces/playlist_strategy.dart';
import 'package:open_photo_frame/domain/interfaces/storage_provider.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/domain/models/photo_fit.dart';
import 'package:open_photo_frame/infrastructure/services/noop_sync_service.dart';
import 'package:open_photo_frame/infrastructure/services/photo_service.dart';
import 'package:open_photo_frame/ui/screens/slideshow_screen.dart';
import 'package:open_photo_frame/ui/widgets/photo_actions_menu.dart';
import 'package:open_photo_frame/ui/widgets/photo_info_overlay.dart';
import 'package:open_photo_frame/ui/widgets/photo_slide.dart';
import 'package:open_photo_frame/ui/widgets/photo_zoom_layer.dart';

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

const _left = Offset(300, 500);
const _right = Offset(1600, 500);

void main() {
  late Directory tempDir;
  late _Repository repository;
  late MemoryConfig config;

  setUp(() {
    setUpScreenTest();
    tempDir = Directory.systemTemp.createTempSync('pair_test_');
    repository = _Repository();
    config = MemoryConfig()
      ..pairPortraitPhotos = true
      ..showPhotoInfo = true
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

  testWidgets('shows portrait photos in pairs and others alone', (
    tester,
  ) async {
    await run(tester, ['a_300x400', 'b_400x300', 'c_300x400', 'd_300x400'],
        () async {
      expect(shown(tester), 'a c');
      for (final slide in slides(tester)) {
        expect(slide.screenSize, const Size(957, 1080));
      }
      expect(
        tester.getRect(find.byType(PhotoSlide).first),
        const Rect.fromLTWH(0, 0, 957, 1080),
      );
      expect(
        tester.getRect(find.byType(PhotoSlide).last),
        const Rect.fromLTWH(963, 0, 957, 1080),
      );
      // Each photo has its own date, in its own half
      expect(find.byType(PhotoInfoOverlay), findsNWidgets(2));

      await swipe(tester, forward: true);
      expect(shown(tester), 'b');
      expect(slides(tester).single.screenSize, const Size(1920, 1080));
      expect(find.byType(PhotoInfoOverlay), findsOneWidget);

      // No partner is left
      await swipe(tester, forward: true);
      expect(shown(tester), 'd');

      // Going back shows the same pair
      await swipe(tester, forward: false);
      expect(shown(tester), 'b');
      await swipe(tester, forward: false);
      expect(shown(tester), 'a c');
      await swipe(tester, forward: true);
      expect(shown(tester), 'b');
    });
  });

  /// Whether a photo is in memory, decoded for [area].
  Future<bool> isLoaded(String name, Size area) async {
    final file = File('${tempDir.path}/$name.png');
    final status = await PhotoSlide.createOptimizedProvider(
      file,
      area,
    ).obtainCacheStatus(configuration: ImageConfiguration.empty);
    return status!.live;
  }

  testWidgets('has the next pair ready', (tester) async {
    const half = Size(957, 1080);
    const all = Size(1920, 1080);
    await run(tester, [
      'a_400x300',
      'b_300x400',
      'c_300x400',
      'd_300x400',
      'e_400x300',
    ], () async {
      expect(shown(tester), 'a');
      expect(await isLoaded('b_300x400', half), isTrue);
      expect(await isLoaded('c_300x400', half), isTrue);
      expect(await isLoaded('d_300x400', half), isFalse);

      // Without its partner the photo gets another one
      await tester.runAsync(
        () => repository.deletePhoto(repository.photos[2]),
      );
      await settle(tester);
      expect(shown(tester), 'a');
      expect(await isLoaded('c_300x400', half), isFalse);
      expect(await isLoaded('d_300x400', half), isTrue);

      // Shown at once, without time to load anything
      await tester.flingFrom(const Offset(960, 500), const Offset(-400, 0), 2000);
      await tester.pump();
      expect(shown(tester), 'a b d');
      await settle(tester);
      expect(shown(tester), 'b d');
      expect(await isLoaded('e_400x300', all), isTrue);
    });
  });

  testWidgets('a pair that is ready waits for new photos', (tester) async {
    await run(tester, ['a_400x300', 'b_300x400', 'c_300x400'], () async {
      final arrived = [
        await photo(tester, 'x_400x300'),
        await photo(tester, 'y_300x400'),
        await photo(tester, 'z_300x400'),
      ];
      repository.update([...repository.photos, ...arrived]);
      await settle(tester);
      expect(shown(tester), 'x');
      await swipe(tester, forward: true);
      expect(shown(tester), 'y z');
      await swipe(tester, forward: true);
      expect(shown(tester), 'b c');
      await swipe(tester, forward: false);
      expect(shown(tester), 'y z');
    });
  });

  testWidgets('shows single photos if the option is off', (tester) async {
    config = MemoryConfig()
      ..syncIntervalMinutes = 0
      ..showClock = false;
    await run(tester, ['a_300x400', 'b_300x400'], () async {
      expect(shown(tester), 'a');
    });
  });

  testWidgets('shows single photos on an upright screen', (tester) async {
    await run(tester, ['a_300x400', 'b_300x400'], () async {
      expect(shown(tester), 'a');
    }, screen: const Size(1080, 1920));
  });

  testWidgets('a photo that cannot be read is no partner', (tester) async {
    final broken = PhotoEntry(
      file: File('${tempDir.path}/broken_.png')..writeAsStringSync('nothing'),
      date: DateTime(2026),
      sizeBytes: 1,
    )..aspectRatio = 0.75;
    await run(tester, ['a_300x400'], () async {
      expect(shown(tester), 'a');
      repository.photos = [
        ...repository.photos,
        await photo(tester, 'b_300x400'),
        broken,
      ];
      await swipe(tester, forward: true);
      expect(shown(tester), 'b');
      expect(slides(tester).single.screenSize, const Size(1920, 1080));
    });
  });

  testWidgets('new photos are paired with each other', (tester) async {
    config.showNewPhotosFirst = true;
    await run(tester, ['a_400x300', 'b_300x400'], () async {
      expect(shown(tester), 'a');
      repository.update([
        ...repository.photos,
        await photo(tester, 'n1_300x400'),
        await photo(tester, 'n2_400x300'),
        await photo(tester, 'n3_300x400'),
      ]);
      await settle(tester);
      expect(shown(tester), 'n1 n3');
      await swipe(tester, forward: true);
      expect(shown(tester), 'n2');
      await swipe(tester, forward: true);
      expect(shown(tester), 'b');
    });
  });

  testWidgets('deletes the photo that was held, the other one stays', (
    tester,
  ) async {
    await run(tester, ['a_300x400', 'b_300x400', 'c_400x300'], () async {
      expect(shown(tester), 'a b');
      await tester.longPressAt(_left);
      await settle(tester);
      await tester.tap(find.text('Delete photo'));
      await settle(tester);
      await tester.pump(deleteButtonDelay);
      await tester.tap(find.text('Delete'));
      await settle(tester);
      expect(File('${tempDir.path}/a_300x400.png').existsSync(), isFalse);
      expect(File('${tempDir.path}/b_300x400.png').existsSync(), isTrue);
      expect(shown(tester), 'b');
    });
  });

  testWidgets('the menu changes the fit of the photo that was held', (
    tester,
  ) async {
    await run(tester, ['a_300x400', 'b_300x600', 'c_400x300'], () async {
      PhotoFit fit(int index) => slides(tester)[index].fit;
      expect([fit(0), fit(1)], [PhotoFit.fill, PhotoFit.whole]);

      await tester.longPressAt(_right);
      await settle(tester);
      await tester.tap(find.text('Fill the screen'));
      await settle(tester);
      expect([fit(0), fit(1)], [PhotoFit.fill, PhotoFit.fill]);

      await tester.longPressAt(_left);
      await settle(tester);
      await tester.tap(find.text('Show the whole photo'));
      await settle(tester);
      expect([fit(0), fit(1)], [PhotoFit.whole, PhotoFit.fill]);
      expect(config.getPhotoFit(slides(tester).first.photo.file.path),
          PhotoFit.whole);
    });
  });

  testWidgets('zooms the photo that was touched, and back to its half', (
    tester,
  ) async {
    await run(tester, ['a_300x400', 'b_300x600'], () async {
      final zoomed = find.descendant(
        of: find.byType(PhotoZoomLayer),
        matching: find.byType(Image),
      );
      Future<void> pinchAt(Offset center) async {
        final first = await tester.startGesture(center - const Offset(0, 60));
        final second = await tester.startGesture(center + const Offset(0, 60));
        await first.moveBy(const Offset(0, -20));
        await second.moveBy(const Offset(0, 20));
        await tester.pump();
        // Almost still at its place in its half
        final layer = tester.getRect(zoomed.first);
        expect(layer.contains(center), isTrue);
        expect(layer.center.dx < 960, center.dx < 960);
        await first.moveBy(const Offset(0, -120));
        await second.moveBy(const Offset(0, 120));
        await first.up();
        await second.up();
        await tester.pump();
      }

      for (final (position, name) in [(_right, 'b'), (_left, 'a')]) {
        await pinchAt(position);
        final image = tester.widget<Image>(zoomed.first).image as ResizeImage;
        final path = (image.imageProvider as FileImage).file.path;
        expect(path, contains('/${name}_'));

        // Ends exactly where the slide shows it
        await tester.tapAt(position);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 249));
        expect(
          tester.getCenter(zoomed.first).dx,
          closeTo(position == _left ? 478.5 : 1441.5, 2),
        );
        await settle(tester);
        expect(zoomed, findsNothing);
      }
    });
  });
}
