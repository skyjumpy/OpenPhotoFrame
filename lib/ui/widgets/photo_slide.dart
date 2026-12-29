import 'dart:io';
import 'package:flutter/material.dart';
import '../../domain/interfaces/config_provider.dart';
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

  /// The visible part if the photo is too high, see
  /// [ConfigProvider.getPhotoPosition].
  final double position;

  /// Shown in place of the picture as soon as it is ready to play.
  final SlideVideo? video;

  const PhotoSlide({
    super.key,
    required this.photo,
    required this.screenSize,
    required this.blurBorders,
    this.fit = PhotoFit.whole,
    this.position = 0,
    this.video,
  });

  /// Creates an image provider optimized for the screen size.
  /// This significantly speeds up decoding on slower devices.
  static ImageProvider createOptimizedProvider(File file, Size screenSize) {
    return createProvider(file, decodeSize(screenSize));
  }

  /// The longest side of the images that [createOptimizedProvider] loads.
  static int decodeSize(Size screenSize) {
    // Use the larger dimension to ensure the image covers the screen
    // Adding some buffer for quality (1.2x)
    return (screenSize.longestSide * 1.2).toInt();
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
    // Has no effect in a direction in which nothing is cut off. A photo shown
    // whole stays in the middle.
    final alignment =
        fit == PhotoFit.fill ? Alignment(0, position) : Alignment.center;
    final video = this.video;
    final showsVideo = video != null &&
        (video.state == SlideVideoState.ready ||
            video.state == SlideVideoState.finished);

    return Stack(
      fit: StackFit.expand,
      children: [
        // No borders to blur if the photo fills the screen
        if (blurBorders && fit == PhotoFit.whole)
          // Not a BackdropFilter, which blurs the whole screen again for every
          // frame. On small photo frames that is slow, and the memory use of
          // the app was seen growing until Android closed it.
          Image(
            image: BlurredBackdropImage(imageProvider),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          )
        else
          Container(
            color: Colors.black,
          ),
        // 2. Main Image
        // Positioned.fill gives the Image tight (full-screen) constraints so
        // BoxFit scales the photo up as well as down. A plain Center would leave the
        // Image at its intrinsic size, so smaller-than-screen photos would not
        // be scaled up.
        Positioned.fill(
          child: Image(
            image: imageProvider,
            fit: boxFit,
            alignment: alignment,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          ),
        ),
        if (showsVideo) video.buildPicture(fit: boxFit, alignment: alignment),
      ],
    );
  }
}
