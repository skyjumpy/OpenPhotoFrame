import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import '../../domain/models/media_type.dart';
import '../../domain/models/photo_entry.dart';
import '../../domain/models/photo_fit.dart';
import 'slide_video.dart';
import 'still_image.dart';

class PhotoSlide extends StatelessWidget {
  final PhotoEntry photo;
  final Size screenSize;
  final bool blurBorders;
  final PhotoFit fit;

  /// Shown in place of the picture as soon as it is ready to play.
  final SlideVideo? video;

  const PhotoSlide({
    super.key,
    required this.photo,
    required this.screenSize,
    required this.blurBorders,
    this.fit = PhotoFit.whole,
    this.video,
  });

  /// Creates an image provider optimized for the screen size.
  /// This significantly speeds up decoding on slower devices.
  static ImageProvider createOptimizedProvider(File file, Size screenSize) {
    // Use the larger dimension to ensure the image covers the screen
    // Adding some buffer for quality (1.2x)
    final targetSize = (screenSize.longestSide * 1.2).toInt();
    return createProvider(file, targetSize);
  }

  /// Decodes [file] with its longest side at most [size]. Videos are shown as
  /// their first frame.
  static ImageProvider createProvider(File file, int size) {
    if (isVideoFile(file.path) || isHeicFile(file.path)) {
      return StillImage(file, maxSize: size);
    }
    return ResizeImage(
      FileImage(file),
      width: size,
      height: size,
      policy: ResizeImagePolicy.fit,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Use ResizeImage for faster decoding - loads image at screen resolution
    final imageProvider = createOptimizedProvider(photo.file, screenSize);
    final boxFit = fit == PhotoFit.fill ? BoxFit.cover : BoxFit.contain;
    final video = this.video;
    final showsVideo = video != null &&
        (video.state == SlideVideoState.ready ||
            video.state == SlideVideoState.finished);

    return Stack(
      fit: StackFit.expand,
      children: [
        // No borders to blur if the photo fills the screen
        if (blurBorders && fit == PhotoFit.whole && photo.isVideo)
          Image(
            image: BlurredBackdropImage(imageProvider),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          )
        else if (blurBorders && fit == PhotoFit.whole) ...[
          Image(
            image: imageProvider,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
            color: Colors.black.withOpacity(0.4),
            ),
          ),
        ] else
          Container(
            color: Colors.black,
          ),
        // 2. Main Image
        // Positioned.fill gives the Image tight (full-screen) constraints so
        // BoxFit scales the photo up as well as down. A plain Center would leave the
        // Image at its intrinsic size, so smaller-than-screen photos would not
        // be scaled up. The image stays centered via the default alignment.
        Positioned.fill(
          child: Image(
            image: imageProvider,
            fit: boxFit,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          ),
        ),
        if (showsVideo) video.buildPicture(fit: boxFit),
      ],
    );
  }
}
