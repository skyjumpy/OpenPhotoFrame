import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import '../../domain/models/photo_entry.dart';
import '../../domain/models/photo_fit.dart';

class PhotoSlide extends StatelessWidget {
  final PhotoEntry photo;
  final Size screenSize;
  final bool blurBorders;
  final PhotoFit fit;

  const PhotoSlide({
    super.key,
    required this.photo,
    required this.screenSize,
    required this.blurBorders,
    this.fit = PhotoFit.whole,
  });

  /// Creates a ResizeImage provider optimized for the screen size.
  /// This significantly speeds up decoding on slower devices.
  static ImageProvider createOptimizedProvider(File file, Size screenSize) {
    // Use the larger dimension to ensure the image covers the screen
    // Adding some buffer for quality (1.2x)
    final targetSize = (screenSize.longestSide * 1.2).toInt();
    return ResizeImage(
      FileImage(file),
      width: targetSize,
      height: targetSize,
      policy: ResizeImagePolicy.fit,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Use ResizeImage for faster decoding - loads image at screen resolution
    final imageProvider = createOptimizedProvider(photo.file, screenSize);

    return Stack(
      fit: StackFit.expand,
      children: [
        // No borders to blur if the photo fills the screen
        if (blurBorders && fit == PhotoFit.whole) ...[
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
            fit: fit == PhotoFit.fill ? BoxFit.cover : BoxFit.contain,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          ),
        ),
      ],
    );
  }
}
