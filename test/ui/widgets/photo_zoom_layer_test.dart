import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/domain/models/photo_fit.dart';
import 'package:open_photo_frame/ui/widgets/photo_slide.dart';
import 'package:open_photo_frame/ui/widgets/photo_zoom_layer.dart';

const _screen = Size(800, 600);
const _center = Offset(400, 300);

void main() {
  late Directory tempDir;
  late PhotoEntry photoA;
  late PhotoEntry photoB;
  late List<String> events;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('zoom_test');
  });
  tearDownAll(() => tempDir.deleteSync(recursive: true));

  Future<PhotoEntry> createPhoto(String name, int width, int height) async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(Colors.teal, BlendMode.src);
    final image = await recorder.endRecording().toImage(width, height);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('${tempDir.path}/$name.png');
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    return PhotoEntry(file: file, date: DateTime(2026), sizeBytes: 1);
  }

  Widget buildLayer(
    PhotoEntry photo, {
    PhotoFit fit = PhotoFit.whole,
    double position = 0,
  }) {
    return MaterialApp(
      home: PhotoZoomLayer(
        photo: photo,
        screenSize: _screen,
        fit: fit,
        position: position,
        onNext: () => events.add('next'),
        onPrevious: () => events.add('previous'),
        onOpenSettings: () => events.add('settings'),
        onLongPress: (_) => events.add('longPress'),
        onZoomStart: () => events.add('zoomStart'),
        onZoomEnd: () => events.add('zoomEnd'),
      ),
    );
  }

  Future<void> pumpLayer(WidgetTester tester) async {
    await tester.runAsync(() async {
      if (File('${tempDir.path}/a.png').existsSync()) return;
      photoA = await createPhoto('a', 4000, 3000);
      photoB = await createPhoto('b', 400, 300);
    });
    events = [];
    await tester.pumpWidget(buildLayer(photoA));
    // As in the slideshow, the photo is already decoded when it is shown
    await tester.runAsync(() => precacheImage(
          PhotoSlide.createOptimizedProvider(photoA.file, _screen),
          tester.element(find.byType(PhotoZoomLayer)),
        ));
  }

  /// Scale and position of the zoomed photo, or null if not zoomed.
  Matrix4? zoom(WidgetTester tester) {
    final finder = find.descendant(
      of: find.byType(PhotoZoomLayer),
      matching: find.byType(Transform),
    );
    if (finder.evaluate().isEmpty) return null;
    return tester.widget<Transform>(finder).transform;
  }

  double scale(WidgetTester tester) => zoom(tester)!.storage[0];
  Offset offset(WidgetTester tester) {
    final translation = zoom(tester)!.getTranslation();
    return Offset(translation.x, translation.y);
  }

  Future<void> doubleTap(WidgetTester tester, Offset position) async {
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(position);
    await tester.pumpAndSettle();
  }

  Future<void> pinch(WidgetTester tester, double from, double to) async {
    final a = await tester.startGesture(_center - Offset(from, 0), pointer: 1);
    final b = await tester.startGesture(_center + Offset(from, 0), pointer: 2);
    for (var i = 1; i <= 10; i++) {
      final distance = from + (to - from) * i / 10;
      await a.moveTo(_center - Offset(distance, 0));
      await b.moveTo(_center + Offset(distance, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
  }

  group('not zoomed', () {
    testWidgets('taps navigate and open the settings', (tester) async {
      await pumpLayer(tester);
      await tester.tapAt(const Offset(50, 300));
      await tester.tapAt(const Offset(750, 300));
      expect(events, ['previous', 'next']);

      await tester.tapAt(_center);
      await tester.pump(const Duration(milliseconds: 400));
      expect(events, ['previous', 'next', 'settings']);
    });

    testWidgets('quick taps at the edge skip several photos', (tester) async {
      await pumpLayer(tester);
      await doubleTap(tester, const Offset(750, 300));
      expect(events, ['next', 'next']);
      expect(zoom(tester), isNull);
    });

    testWidgets('horizontal swipes navigate, vertical ones do not',
        (tester) async {
      await pumpLayer(tester);
      await tester.flingFrom(_center, const Offset(-200, 20), 1000);
      await tester.flingFrom(_center, const Offset(200, 20), 1000);
      await tester.flingFrom(_center, const Offset(20, 200), 1000);
      await tester.pumpAndSettle();
      expect(events, ['next', 'previous']);
    });

    testWidgets('pinching fingers together does nothing', (tester) async {
      await pumpLayer(tester);
      await pinch(tester, 200, 50);
      expect(events, isEmpty);
      expect(zoom(tester), isNull);
    });
  });

  group('zoom', () {
    testWidgets('pinch zooms up to the maximum', (tester) async {
      await pumpLayer(tester);
      await pinch(tester, 50, 100);
      expect(events, ['zoomStart']);
      // Less than 2, as the pinch is only recognized after some movement
      expect(scale(tester), inInclusiveRange(1.4, 2.0));

      await pinch(tester, 20, 300);
      expect(scale(tester), PhotoZoomLayer.maxScale);
      expect(events, ['zoomStart']);
    });

    testWidgets('pinching back to normal size ends the zoom', (tester) async {
      await pumpLayer(tester);
      await pinch(tester, 50, 100);
      await pinch(tester, 300, 50);
      expect(events, ['zoomStart', 'zoomEnd']);
      expect(zoom(tester), isNull);
    });

    testWidgets('double tap keeps the tapped point in place', (tester) async {
      await pumpLayer(tester);
      const position = Offset(300, 250);
      await doubleTap(tester, position);
      expect(events, ['zoomStart']);
      expect(scale(tester), PhotoZoomLayer.doubleTapScale);
      final fromCenter = position - _center;
      expect(
        fromCenter * scale(tester) + offset(tester),
        offsetMoreOrLessEquals(fromCenter, epsilon: 0.01),
      );
    });

    testWidgets('drag moves the photo but not off the screen, and never '
        'navigates', (tester) async {
      await pumpLayer(tester);
      await doubleTap(tester, _center);
      await tester.dragFrom(_center, const Offset(100, 60));
      await tester.pumpAndSettle();
      expect(offset(tester).dx, greaterThan(50));

      await tester.flingFrom(_center, const Offset(390, 290), 2000);
      await tester.flingFrom(_center, const Offset(390, 290), 2000);
      await tester.flingFrom(_center, const Offset(390, 290), 2000);
      await tester.pumpAndSettle();
      // Photo is 800x600 at scale 2.5
      expect(offset(tester), const Offset(600, 450));
      expect(events, ['zoomStart']);
    });

    testWidgets('a tap anywhere zooms out without another action',
        (tester) async {
      for (final position in [_center, const Offset(750, 300)]) {
        await pumpLayer(tester);
        await doubleTap(tester, _center);
        await tester.tapAt(position);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(events, ['zoomStart', 'zoomEnd']);
        expect(zoom(tester), isNull);
      }
    });

    testWidgets('zooms out after a minute without a touch', (tester) async {
      await pumpLayer(tester);
      await doubleTap(tester, _center);
      await tester.pump(const Duration(seconds: 50));
      await tester.dragFrom(_center, const Offset(100, 0));
      await tester.pump(const Duration(seconds: 50));
      await tester.pumpAndSettle();
      expect(events, ['zoomStart']);

      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(events, ['zoomStart', 'zoomEnd']);
    });

    testWidgets('a new photo is shown at normal size', (tester) async {
      await pumpLayer(tester);
      await doubleTap(tester, _center);
      await tester.pumpWidget(buildLayer(photoB));
      await tester.pumpAndSettle();
      expect(events, ['zoomStart', 'zoomEnd']);
      expect(zoom(tester), isNull);
    });
  });

  testWidgets('the cropped parts of a photo that fills the screen can be '
      'reached', (tester) async {
    await pumpLayer(tester);
    final wide = (await tester.runAsync(() => createPhoto('c', 1600, 600)))!;
    await tester.pumpWidget(buildLayer(wide, fit: PhotoFit.fill));
    await tester.runAsync(() => precacheImage(
          PhotoSlide.createOptimizedProvider(wide.file, _screen),
          tester.element(find.byType(PhotoZoomLayer)),
        ));
    await doubleTap(tester, _center);
    // The whole photo is there, twice as wide as the screen
    final photo = find.descendant(
      of: find.byType(PhotoZoomLayer),
      matching: find.byType(Image),
    ).first;
    expect(tester.getSize(photo).width, closeTo(1600, 3));
    expect(tester.getSize(photo).height, 600);

    for (var i = 0; i < 6; i++) {
      await tester.flingFrom(_center, const Offset(390, 290), 2000);
    }
    await tester.pumpAndSettle();
    expect(offset(tester).dx, closeTo((1600 * 2.5 - 800) / 2, 5));
    expect(offset(tester).dy, 450);
    expect(tester.getTopLeft(photo).dx, closeTo(0, 5));
  });

  group('long press', () {
    testWidgets('works anywhere and is not also a tap', (tester) async {
      await pumpLayer(tester);
      for (final x in [50.0, 400.0, 750.0]) {
        await tester.longPressAt(Offset(x, 300));
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(events, ['longPress', 'longPress', 'longPress']);
    });

    testWidgets('does nothing while zoomed', (tester) async {
      await pumpLayer(tester);
      await doubleTap(tester, _center);
      await tester.longPressAt(_center);
      expect(events, isNot(contains('longPress')));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('two resting fingers can still pinch', (tester) async {
      await pumpLayer(tester);
      final left = await tester.startGesture(const Offset(350, 300));
      await tester.pump(const Duration(milliseconds: 100));
      final right = await tester.startGesture(const Offset(450, 300));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      for (var i = 0; i < 5; i++) {
        await left.moveBy(const Offset(-20, 0));
        await right.moveBy(const Offset(20, 0));
        await tester.pump();
      }
      expect(events, ['zoomStart']);
      await left.up();
      await right.up();
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('loads a sharper image of limited size, and frees it',
      (tester) async {
    await pumpLayer(tester);
    final before = imageCache.currentSizeBytes;
    await doubleTap(tester, _center);

    // The last image is the sharper one, null until it is decoded
    ui.Image? decoded;
    for (var i = 0; i < 200 && decoded == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      decoded = tester.widgetList<RawImage>(find.byType(RawImage)).last.image;
    }
    expect(decoded?.width, 2000); // 2.5 x 800
    expect(decoded?.height, 1500);
    expect(imageCache.currentSizeBytes, greaterThan(before));

    await tester.tapAt(_center);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(imageCache.currentSizeBytes, before);
  });

  testWidgets('zooming starts and ends where the photo was moved to',
      (tester) async {
    await pumpLayer(tester);
    // 1200 high when it fills the screen, so 600 are hidden
    final photo = PhotoEntry(
      file: photoB.file,
      date: DateTime(2026),
      sizeBytes: 1,
    )..aspectRatio = 2 / 3;
    await tester.pumpWidget(
      buildLayer(photo, fit: PhotoFit.fill, position: -1),
    );
    await tester.tapAt(_center);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(_center);
    await tester.pump();
    final transform = zoom(tester)!;
    expect(transform.getMaxScaleOnAxis(), closeTo(1, 0.01));
    expect(transform.getTranslation().y, closeTo(300, 1)); // Its top is visible

    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(_center);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(zoom(tester), isNull);
  });
}
