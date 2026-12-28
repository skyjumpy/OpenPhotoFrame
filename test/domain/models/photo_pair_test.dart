import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/photo_fit.dart';
import 'package:open_photo_frame/domain/models/photo_pair.dart';

void main() {
  const screen = Size(1920, 1080);

  test('only clearly upright photos count as portrait', () {
    expect(isPortraitPhoto(3 / 4), isTrue);
    expect(isPortraitPhoto(9 / 16), isTrue);
    expect(isPortraitPhoto(1), isFalse);
    expect(isPortraitPhoto(0.9), isFalse);
    expect(isPortraitPhoto(4 / 3), isFalse);
    expect(isPortraitPhoto(null), isFalse);
  });

  test('pairs need a landscape screen', () {
    expect(canPairOnScreen(screen), isTrue);
    expect(canPairOnScreen(screen.flipped), isFalse);
    expect(photoPairCellSize(screen), const Size(957, 1080));
  });

  test('only photos that lose little are cropped to fill their half', () {
    PhotoFit fit(double? aspectRatio) => automaticPairFit(
      aspectRatio: aspectRatio,
      cellSize: photoPairCellSize(screen),
    );
    expect(fit(3 / 4), PhotoFit.fill);
    expect(fit(2 / 3), PhotoFit.whole);
    expect(fit(9 / 16), PhotoFit.whole);
    expect(fit(null), PhotoFit.whole);
  });
}
