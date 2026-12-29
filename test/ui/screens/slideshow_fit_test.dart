import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/domain/models/photo_fit.dart';
import 'package:open_photo_frame/ui/screens/slideshow_screen.dart';
import 'package:open_photo_frame/ui/widgets/photo_slide.dart';
import 'package:open_photo_frame/ui/widgets/photo_zoom_layer.dart';

import 'screen_test_harness.dart';

class _OnePhotoService extends FakePhotoService {
  _OnePhotoService(this.photo) : super(Duration.zero);

  final PhotoEntry photo;

  @override
  bool get canDeletePhotos => false;

  @override
  bool get canReceivePhotos => false;

  @override
  PhotoEntry? nextPhoto() => photo;

  @override
  bool containsPhoto(PhotoEntry photo) => true;
}

void main() {
  late Directory tempDir;

  setUp(() {
    setUpScreenTest();
    tempDir = Directory.systemTemp.createTempSync('fit_test_');
  });
  tearDown(() => tempDir.deleteSync(recursive: true));

  /// Lets real file reads and image decoding finish.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<PhotoEntry> show(
    WidgetTester tester,
    MemoryConfig config,
    int width,
    int height,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final photo = (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.teal, BlendMode.src);
      final image = await recorder.endRecording().toImage(width, height);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('${tempDir.path}/photo.png')
        ..writeAsBytesSync(bytes!.buffer.asUint8List());
      return PhotoEntry(file: file, date: DateTime(2026), sizeBytes: 1);
    }))!;
    await tester.pumpWidget(
      testApp(config, _OnePhotoService(photo), const SlideshowScreen()),
    );
    await settle(tester);
    return photo;
  }

  PhotoFit shownFit(WidgetTester tester) {
    final fit = tester.widget<PhotoSlide>(find.byType(PhotoSlide)).fit;
    // Zooming must start from what the slide shows
    expect(tester.widget<PhotoZoomLayer>(find.byType(PhotoZoomLayer)).fit, fit);
    return fit;
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.longPress(find.byType(SlideshowScreen));
    await settle(tester);
    await tester.tap(find.text(label));
    await settle(tester);
  }

  testWidgets('a single photo can differ from the setting', (tester) async {
    final config = MemoryConfig()..fillLandscapePhotos = true;
    final photo = await show(tester, config, 400, 300);
    expect(shownFit(tester), PhotoFit.fill);

    await choose(tester, 'Show the whole photo');
    expect(shownFit(tester), PhotoFit.whole);
    expect(config.getPhotoFit(photo.file.path), PhotoFit.whole);

    // Back to the setting, which it then follows again
    await choose(tester, 'Fill the screen');
    expect(shownFit(tester), PhotoFit.fill);
    expect(config.getPhotoFit(photo.file.path), isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a single photo can fill the screen while the setting is off',
      (tester) async {
    final config = MemoryConfig();
    await show(tester, config, 400, 300);
    expect(shownFit(tester), PhotoFit.whole);

    await choose(tester, 'Fill the screen');
    expect(shownFit(tester), PhotoFit.fill);

    await tester.pumpWidget(const SizedBox());
  });

  for (final (name, width) in [('square', 400), ('portrait', 300)]) {
    testWidgets('a $name photo fills the screen only if chosen', (tester) async {
      final config = MemoryConfig()..fillLandscapePhotos = true;
      final photo = await show(tester, config, width, 400);
      expect(shownFit(tester), PhotoFit.whole);

      await choose(tester, 'Fill the screen');
      expect(shownFit(tester), PhotoFit.fill);

      await tester.dragFrom(const Offset(960, 100), const Offset(0, 900));
      await settle(tester);
      final position =
          tester.widget<PhotoSlide>(find.byType(PhotoSlide)).position;
      expect(position, isNegative);
      // In a pair a portrait photo keeps its own fit and position
      final path = photo.file.path;
      final isPortrait = width < 400;
      expect(config.getPhotoFit(path), isPortrait ? isNull : PhotoFit.fill);
      expect(config.getPhotoPosition(path), isPortrait ? 0 : isNegative);

      await choose(tester, 'Show the whole photo');
      expect(shownFit(tester), PhotoFit.whole);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
