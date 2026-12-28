import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/photo_fit.dart';

void main() {
  const landscape = Size(1920, 1080);
  const portrait = Size(1080, 1920);

  PhotoFit fit(double? aspectRatio, {Size screen = landscape, bool on = true}) =>
      automaticPhotoFit(
        aspectRatio: aspectRatio,
        screenSize: screen,
        fillLandscape: on,
      );

  test('only landscape photos fill the screen', () {
    expect(fit(4 / 3), PhotoFit.fill);
    expect(fit(3 / 2), PhotoFit.fill);
    expect(fit(5 / 4), PhotoFit.fill);
    expect(fit(3), PhotoFit.fill);
    expect(fit(1), PhotoFit.whole);
    expect(fit(1.05), PhotoFit.whole); // Nearly square
    expect(fit(3 / 4), PhotoFit.whole);
    expect(fit(null), PhotoFit.whole);
  });

  test('photos are shown whole if the setting is off or the screen is upright',
      () {
    expect(fit(4 / 3, on: false), PhotoFit.whole);
    expect(fit(4 / 3, screen: portrait), PhotoFit.whole);
  });

  test('a choice is offered only where it makes a difference', () {
    bool canChoose(double? aspectRatio) =>
        canChoosePhotoFit(aspectRatio: aspectRatio, screenSize: landscape);
    expect(canChoose(4 / 3), isTrue);
    expect(canChoose(1.05), isTrue);
    expect(canChoose(16 / 9), isFalse);
    expect(canChoose(3 / 4), isFalse);
    expect(canChoose(null), isFalse);
  });
}
