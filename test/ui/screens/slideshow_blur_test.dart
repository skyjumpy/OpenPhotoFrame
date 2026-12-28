import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/ui/screens/slideshow_screen.dart';
import 'package:open_photo_frame/ui/widgets/photo_slide.dart';
import 'package:open_photo_frame/ui/widgets/still_image.dart';

import 'screen_test_harness.dart';

class _BlurConfig extends MemoryConfig {
  @override
  bool get blurBorders => true;
}

class _TwoPhotoService extends FakePhotoService {
  _TwoPhotoService(this.photos) : super(Duration.zero);

  final List<PhotoEntry> photos;

  @override
  PhotoEntry? nextPhoto() => photos[served++ % photos.length];
}

void main() {
  late Directory tempDir;

  setUp(() {
    setUpScreenTest();
    tempDir = Directory.systemTemp.createTempSync('blur_test_');
  });
  tearDown(() => tempDir.deleteSync(recursive: true));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// A photo with a red left and a blue right half.
  Future<PhotoEntry> createPhoto(WidgetTester tester, String name) async =>
      (await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder)
          ..drawColor(const Color(0xFFFF0000), BlendMode.src)
          ..drawRect(
            const Rect.fromLTWH(150, 0, 150, 400),
            Paint()..color = const Color(0xFF0000FF),
          );
        final image = await recorder.endRecording().toImage(300, 400);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('${tempDir.path}/$name.png')
          ..writeAsBytesSync(bytes!.buffer.asUint8List());
        return PhotoEntry(file: file, date: DateTime(2026), sizeBytes: 1);
      }))!;

  /// The small images behind the photos on screen.
  List<ui.Image> backdrops(WidgetTester tester) => [
    for (final element in find.byType(RawImage).evaluate())
      if ((element.widget as RawImage).fit == BoxFit.cover)
        (element.widget as RawImage).image!,
  ];

  testWidgets('photos get a small blurred background without a live filter',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final photos = [
      await createPhoto(tester, 'a'),
      await createPhoto(tester, 'b'),
    ];
    await tester.pumpWidget(
      testApp(_BlurConfig(), _TwoPhotoService(photos), const SlideshowScreen()),
    );
    await settle(tester);

    expect(find.byType(BackdropFilter), findsNothing);
    final backdrop = backdrops(tester).single;
    expect([backdrop.width, backdrop.height], [180, 240]);

    // Darkened, with the hard edge in the middle blurred
    final pixels = (await tester.runAsync(backdrop.toByteData))!;
    int red(int x) => pixels.getUint8((120 * 180 + x) * 4);
    expect(red(20), closeTo(153, 2));
    expect(red(90), inInclusiveRange(40, 110));
    expect(red(160), closeTo(0, 2));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the background is there as soon as a photo appears',
      (tester) async {
    final photos = [
      await createPhoto(tester, 'a'),
      await createPhoto(tester, 'b'),
    ];
    await tester.pumpWidget(
      testApp(_BlurConfig(), _TwoPhotoService(photos), const SlideshowScreen()),
    );
    for (var i = 0; i < 100 && find.byType(PhotoSlide).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(find.byType(PhotoSlide), findsOneWidget);
    expect(
      imageCache.statusForKey(
        BlurredBackdropImage(
          PhotoSlide.createOptimizedProvider(
            photos.first.file,
            tester.view.physicalSize,
          ),
        ),
      ).keepAlive,
      isTrue,
    );
    expect(backdrops(tester), hasLength(1));

    await tester.pumpWidget(const SizedBox());
  });
}
