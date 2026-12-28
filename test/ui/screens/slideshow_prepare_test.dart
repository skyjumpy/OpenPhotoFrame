import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/display_controller.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/infrastructure/services/photo_service.dart';
import 'package:open_photo_frame/ui/screens/slideshow_screen.dart';
import 'package:open_photo_frame/ui/widgets/photo_slide.dart';
import 'package:open_photo_frame/ui/widgets/still_image.dart';
import 'package:provider/provider.dart';

import 'screen_test_harness.dart';

/// A photo that takes a while to read, like a large photo on a slow frame.
class _SlowFile extends Fake implements File {
  _SlowFile(this.path, this.reads);

  @override
  final String path;
  final List<String> reads;

  @override
  Future<int> length() async => testPng.length;

  @override
  Future<Uint8List> readAsBytes() async {
    reads.add(path);
    await Future<void>.delayed(const Duration(seconds: 3));
    return testPng;
  }

  @override
  bool existsSync() => true;
}

/// Shows /0.png, /1.png and so on, and can go back.
class _Photos extends FakePhotoService {
  _Photos() : super(Duration.zero);

  final reads = <String>[];
  late final photos = [
    for (var i = 0; i < 100; i++)
      PhotoEntry(
        file: _SlowFile('/$i.png', reads),
        date: DateTime(2026),
        sizeBytes: testPng.length,
      ),
  ];
  int index = -1;

  @override
  PhotoEntry? nextPhoto() => photos[++index];

  @override
  PhotoEntry? previousPhoto() => photos[--index];

  @override
  PhotoEntry? peekNextPhoto() => photos[index + 1];
}

class _BlurConfig extends MemoryConfig {
  @override
  bool get blurBorders => true;
}

class _Display extends Fake implements DisplayController {
  @override
  Future<DisplayControlResult> setMode(DisplayMode mode) async =>
      const DisplayControlResult.success();
}

void main() {
  late _Photos photos;

  setUp(() {
    setUpScreenTest();
    photos = _Photos();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (_) async => const StandardMessageCodec().encodeMessage([null]),
        );
  });

  Future<void> advance(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds * 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
  }

  Future<void> start(WidgetTester tester, MemoryConfig config) async {
    config
      ..slideDurationSeconds = 10
      ..transitionDurationMs = 1000;
    await tester.pumpWidget(
      Provider<DisplayController>.value(
        value: _Display(),
        child: testApp(config, photos, const SlideshowScreen()),
      ),
    );
    await advance(tester, 5); // 3 s loading, 1 s transition
  }

  /// Ends the test, letting photos that are still loading finish.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await advance(tester, 4);
  }

  List<String> shown(WidgetTester tester) => [
    for (final slide in tester.widgetList<PhotoSlide>(find.byType(PhotoSlide)))
      slide.photo.file.path,
  ];

  ImageProvider provider(WidgetTester tester, int i) =>
      PhotoSlide.createOptimizedProvider(
        photos.photos[i].file,
        tester.view.physicalSize,
      );

  Future<bool> isHeld(WidgetTester tester, int i) async =>
      (await provider(
        tester,
        i,
      ).obtainCacheStatus(configuration: ImageConfiguration.empty))!.live;

  testWidgets('photos change on time although they load slowly', (
    tester,
  ) async {
    await start(tester, MemoryConfig());
    expect(shown(tester), ['/0.png']);
    expect(photos.reads, ['/0.png', '/1.png']);

    for (var i = 1; i < 6; i++) {
      await advance(tester, 10);
      expect(shown(tester).last, '/$i.png');
    }
    // Every photo was read once, and only one ahead
    expect(photos.reads, [for (var i = 0; i <= 6; i++) '/$i.png']);

    await finish(tester);
  });

  testWidgets('a swipe shows the next photo at once', (tester) async {
    await start(tester, MemoryConfig());
    await advance(tester, 3);

    await tester.fling(find.byType(SlideshowScreen), const Offset(-400, 0), 2000);
    await tester.pump(const Duration(milliseconds: 50));
    expect(shown(tester), ['/0.png', '/1.png']);

    await finish(tester);
  });

  testWidgets('holds only the next photo and its background', (tester) async {
    await start(tester, _BlurConfig());
    await advance(tester, 5);

    // Even if the cache has no room for them
    imageCache.clear();
    expect(await isHeld(tester, 1), isTrue);
    expect(
      imageCache.statusForKey(BlurredBackdropImage(provider(tester, 1))).live,
      isTrue,
    );
    expect(imageCache.liveImageCount, 4); // Two photos, two backgrounds

    await advance(tester, 10);
    imageCache.clear();
    expect(shown(tester), ['/1.png']);
    expect([for (var i = 0; i < 4; i++) await isHeld(tester, i)],
        [false, true, true, false]);

    await finish(tester);
    imageCache.clear();
    expect(imageCache.liveImageCount, 0);
  });

  testWidgets('holds nothing while the display is off', (tester) async {
    final now = DateTime.now();
    final night = now.subtract(const Duration(hours: 1));
    final day = now.add(const Duration(hours: 2));
    final config = MemoryConfig()
      ..dayStartHour = day.hour
      ..dayStartMinute = day.minute
      ..nightStartHour = night.hour
      ..nightStartMinute = night.minute;
    await start(tester, config);
    await advance(tester, 4);
    expect(await isHeld(tester, 1), isTrue);

    config
      ..scheduleEnabled = true
      ..notifyListeners();
    await advance(tester, 30);
    expect(imageCache.currentSize, 0);
    expect(imageCache.liveImageCount, 1);
    expect(photos.reads, ['/0.png', '/1.png']);

    config
      ..scheduleEnabled = false
      ..notifyListeners();
    await advance(tester, 5);
    expect(await isHeld(tester, 1), isTrue);

    await finish(tester);
  });

  testWidgets('holds nothing while the app is in the background', (
    tester,
  ) async {
    await start(tester, MemoryConfig());
    await advance(tester, 4);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await advance(tester, 1);
    imageCache.clear();
    expect(await isHeld(tester, 1), isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await advance(tester, 5);
    expect(await isHeld(tester, 1), isTrue);

    await finish(tester);
  });

  testWidgets('limits the image cache to a few photos', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await start(tester, MemoryConfig());
    expect(imageCache.maximumSizeBytes, 3 * 2304 * 2304 * 4);
    await finish(tester);
  });
}
