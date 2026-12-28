import 'dart:ui';

/// How a photo is placed on the screen.
enum PhotoFit {
  /// The whole photo is visible, with borders where it does not fill the screen.
  whole,

  /// The photo fills the screen, cropped evenly around its center.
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

/// True for photos clearly higher than wide. Square ones don't count.
bool isPortraitPhoto(double? aspectRatio) =>
    aspectRatio != null && aspectRatio * _squareTolerance <= 1;
