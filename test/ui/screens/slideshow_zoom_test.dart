import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/ui/screens/slideshow_screen.dart';
import 'package:open_photo_frame/ui/widgets/photo_slide.dart';

import 'screen_test_harness.dart';

/// Advances the fake clock, giving the engine real time to decode images.
Future<void> _advance(WidgetTester tester, int seconds) async {
  for (var i = 0; i < seconds * 2; i++) {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

String _shownPhoto(WidgetTester tester) =>
    tester.widgetList<PhotoSlide>(find.byType(PhotoSlide)).last.photo.file.path;

Future<void> _doubleTapCenter(WidgetTester tester) async {
  await tester.tap(find.byType(SlideshowScreen));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(find.byType(SlideshowScreen));
}

void main() {
  setUp(setUpScreenTest);

  testWidgets('pauses while zoomed and continues afterwards', (tester) async {
    final config = MemoryConfig()..slideDurationSeconds = 5;
    final photos = FakePhotoService(Duration.zero);
    await tester.pumpWidget(testApp(config, photos, const SlideshowScreen()));
    await _advance(tester, 2);
    expect(_shownPhoto(tester), '/photo_0.png');

    await _doubleTapCenter(tester);
    await _advance(tester, 40);
    expect(_shownPhoto(tester), '/photo_0.png');

    await tester.tap(find.byType(SlideshowScreen)); // Zoom out
    await _advance(tester, 3);
    expect(_shownPhoto(tester), '/photo_0.png');
    await _advance(tester, 5);
    expect(_shownPhoto(tester), isNot('/photo_0.png'));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a photo that is still loading does not replace the zoomed one',
      (tester) async {
    final config = MemoryConfig()..slideDurationSeconds = 5;
    final photos = FakePhotoService(const Duration(seconds: 4));
    await tester.pumpWidget(testApp(config, photos, const SlideshowScreen()));
    await _advance(tester, 6);
    expect(_shownPhoto(tester), '/photo_0.png');
    while (photos.served < 2) {
      await _advance(tester, 1);
    }

    await _doubleTapCenter(tester);
    await _advance(tester, 20);
    expect(_shownPhoto(tester), '/photo_0.png');

    await tester.tap(find.byType(SlideshowScreen)); // Zoom out
    await _advance(tester, 12);
    expect(_shownPhoto(tester), isNot('/photo_0.png'));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
