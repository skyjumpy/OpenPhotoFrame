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

void main() {
  setUp(setUpScreenTest);

  testWidgets('a 5 second duration changes the photo every 5 seconds', (
    tester,
  ) async {
    final config = MemoryConfig()..slideDurationSeconds = 5;
    final photos = FakePhotoService(Duration.zero);
    await tester.pumpWidget(testApp(config, photos, const SlideshowScreen()));

    await _advance(tester, 2);
    expect(_shownPhoto(tester), '/photo_0.png');
    await _advance(tester, 5);
    expect(_shownPhoto(tester), '/photo_1.png');
    await _advance(tester, 30);
    expect(photos.served, inInclusiveRange(6, 8));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('photos that load slower than the slide duration still appear', (
    tester,
  ) async {
    final config = MemoryConfig()..slideDurationSeconds = 5;
    final photos = FakePhotoService(const Duration(seconds: 7));
    await tester.pumpWidget(testApp(config, photos, const SlideshowScreen()));

    await _advance(tester, 40);
    expect(_shownPhoto(tester), isNot('/photo_0.png'));

    await tester.pumpWidget(const SizedBox());
    // Let the photo that is still loading finish
    await tester.pump(const Duration(seconds: 7));
  });
}
