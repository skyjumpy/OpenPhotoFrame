import 'dart:ui';

/// How a photo is placed on the screen.
enum PhotoFit {
  /// The whole photo is visible, with borders where it does not fill the screen.
  whole,

  /// The photo fills the screen and is cropped, around its center unless it was
  /// moved.
  fill,
}

/// Photos that are at most this much wider than high count as square. Filling
/// a wide screen with them would cut off almost half of the photo.
const double _squareTolerance = 1.2;

/// How a photo is shown if nothing was chosen for it: landscape photos fill a
/// landscape screen if [fillLandscape] is set, all others are shown whole.
///
/// [aspectRatio] is width / height, or null if the photo could not be read.
PhotoFit automaticPhotoFit({
  required double? aspectRatio,
  required Size screenSize,
  required bool fillLandscape,
}) {
  final isLandscape = aspectRatio != null && aspectRatio > _squareTolerance;
  return fillLandscape && isLandscape && screenSize.width > screenSize.height
      ? PhotoFit.fill
      : PhotoFit.whole;
}

/// True if it is worth offering a choice for this photo: it is wider than high,
/// and does not have the shape of the screen already.
bool canChoosePhotoFit({
  required double? aspectRatio,
  required Size screenSize,
}) =>
    aspectRatio != null &&
    aspectRatio > 1 &&
    (aspectRatio / screenSize.aspectRatio - 1).abs() > 0.01;

/// How much of the height of a photo is cut off if it fills [area], in the unit
/// of [area]. The photo can be moved up and down by that much.
double hiddenPhotoHeight({
  required double? aspectRatio,
  required Size area,
  required PhotoFit fit,
}) {
  if (fit == PhotoFit.whole || aspectRatio == null || area.isEmpty) return 0;
  final hidden = area.width / aspectRatio - area.height;
  // Less than that is only a rounding difference
  return hidden > area.height * 0.01 ? hidden : 0;
}

/// True for photos clearly higher than wide. Square ones don't count.
bool isPortraitPhoto(double? aspectRatio) =>
    aspectRatio != null && aspectRatio * _squareTolerance <= 1;
