import 'dart:ui';

/// How a photo is placed on the screen of the frame. The names are part of the
/// protocol with the frame.
enum PhotoFit { whole, fill }

/// What the frame tells about how it shows photos.
class FrameScreen {
  const FrameScreen({
    this.size = const Size(1280, 800),
    this.fillLandscape = false,
    this.pairPortrait = false,
    this.blurBorders = true,
  });

  factory FrameScreen.fromJson(Map<String, dynamic> json) {
    final width = json['width'];
    final height = json['height'];
    const other = FrameScreen();
    return FrameScreen(
      size: width is num && height is num && width > 0 && height > 0
          ? Size(width.toDouble(), height.toDouble())
          : other.size,
      fillLandscape: json['fillLandscape'] == true,
      pairPortrait: json['pairPortrait'] == true,
      blurBorders: json['blurBorders'] != false,
    );
  }

  final Size size;
  final bool fillLandscape;
  final bool pairPortrait;
  final bool blurBorders;
}

/// Where the frame puts a photo. These are the rules of the frame app, see
/// `lib/domain/models/photo_fit.dart` and `photo_pair.dart` there. A test of
/// the frame app checks that both agree.
class PhotoLayout {
  PhotoLayout(
    this.screen, {
    required this.aspectRatio,
    required bool isVideo,
  }) : isInPair =
           !isVideo &&
           screen.pairPortrait &&
           screen.size.width > screen.size.height &&
           _isPortrait(aspectRatio);

  static const _squareTolerance = 1.2;
  static const _pairGap = 6.0;
  static const _minVisiblePartInPair = 0.8;

  static bool _isPortrait(double aspectRatio) =>
      aspectRatio * _squareTolerance <= 1;

  final FrameScreen screen;

  /// Width / height of the photo.
  final double aspectRatio;

  /// True if the photo usually shares the screen with another portrait photo.
  final bool isInPair;

  /// The frame keeps separate choices for portrait photos that are alone.
  bool get isPortraitAlone => !isInPair && _isPortrait(aspectRatio);

  /// The part of the screen that the photo gets.
  Size get cell => isInPair
      ? Size((screen.size.width - _pairGap) / 2, screen.size.height)
      : screen.size;

  /// How the photo is shown if nothing was chosen for it.
  PhotoFit get automaticFit {
    if (isInPair) {
      final ratio = aspectRatio / cell.aspectRatio;
      final visiblePart = ratio < 1 ? ratio : 1 / ratio;
      return visiblePart >= _minVisiblePartInPair
          ? PhotoFit.fill
          : PhotoFit.whole;
    }
    final isLandscape = aspectRatio > _squareTolerance;
    return screen.fillLandscape &&
            isLandscape &&
            screen.size.width > screen.size.height
        ? PhotoFit.fill
        : PhotoFit.whole;
  }

  /// False if the photo already has the shape of its cell.
  bool get canChooseFit => (aspectRatio / cell.aspectRatio - 1).abs() > 0.01;

  /// How much of the height is cut off, as a part of the height of the cell.
  /// The photo can be moved up and down by that much.
  double hiddenHeight(PhotoFit fit) {
    if (fit == PhotoFit.whole) return 0;
    final hidden = cell.width / aspectRatio / cell.height - 1;
    return hidden > 0.01 ? hidden : 0;
  }
}

/// What was chosen for one photo.
class PhotoChoice {
  const PhotoChoice({this.fit, this.position = 0});

  /// Null to follow the setting of the frame.
  final PhotoFit? fit;

  /// The visible part of a photo that is cut off at the top and bottom, from -1
  /// (its top) to 1 (its bottom).
  final double position;
}
