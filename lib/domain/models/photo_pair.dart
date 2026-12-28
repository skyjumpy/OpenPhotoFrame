import 'dart:ui';
import 'photo_fit.dart';

/// Two portrait photos side by side, each in its half of a landscape screen.
///
/// The idea and the reading of photo shapes ahead of time come from
/// LibrePhotoFrame by Simon Séhier (GPL-3.0),
/// https://github.com/saimonn/LibrePhotoFrame

/// Gap between the two photos, in physical pixels.
const double photoPairGap = 6;

/// How much of a photo must stay visible for it to be cropped automatically to
/// fill its half. 3:4 photos from phones are, taller ones are shown whole.
const double _minVisiblePart = 0.8;

bool canPairOnScreen(Size screenSize) => screenSize.width > screenSize.height;

/// The part of the screen that each photo of a pair gets.
Size photoPairCellSize(Size screenSize) =>
    Size((screenSize.width - photoPairGap) / 2, screenSize.height);

/// How a photo of a pair is shown if nothing was chosen for it.
PhotoFit automaticPairFit({
  required double? aspectRatio,
  required Size cellSize,
}) {
  if (aspectRatio == null) return PhotoFit.whole;
  final ratio = aspectRatio / cellSize.aspectRatio;
  final visiblePart = ratio < 1 ? ratio : 1 / ratio;
  return visiblePart >= _minVisiblePart ? PhotoFit.fill : PhotoFit.whole;
}

/// True if it is worth offering a choice for a photo of a pair: it does not
/// have the shape of its half already.
bool canChoosePairFit({
  required double? aspectRatio,
  required Size cellSize,
}) =>
    aspectRatio != null &&
    (aspectRatio / cellSize.aspectRatio - 1).abs() > 0.01;
