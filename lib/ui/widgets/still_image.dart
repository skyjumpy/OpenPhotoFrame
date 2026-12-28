import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import '../../infrastructure/services/native_media_service.dart';

/// A HEIC picture or the first frame of a video, decoded by Android.
@immutable
class StillImage extends ImageProvider<StillImage> {
  const StillImage(this.file, {required this.maxSize});

  final File file;
  final int maxSize;

  @override
  Future<StillImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(StillImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load(key, decode));

  Future<ImageInfo> _load(StillImage key, ImageDecoderCallback decode) async {
    try {
      final bytes = await NativeMediaService.loadStill(file, maxSize);
      final codec = await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
      final frame = await codec.getNextFrame();
      codec.dispose();
      return ImageInfo(image: frame.image);
    } catch (_) {
      // Try again next time, the file may have been replaced by then
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is StillImage &&
      other.file.path == file.path &&
      other.maxSize == maxSize;

  @override
  int get hashCode => Object.hash(file.path, maxSize);
}

/// A small, already blurred and darkened copy of [source].
///
/// Used behind photos and videos. A live blur would be calculated again for
/// every single frame on screen, which a photo frame can't keep up with.
@immutable
class BlurredBackdropImage extends ImageProvider<BlurredBackdropImage> {
  const BlurredBackdropImage(this.source);

  final ImageProvider source;

  static const double _longestSide = 240;

  @override
  Future<BlurredBackdropImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    BlurredBackdropImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async {
    final original = await _resolveSource();
    try {
      final image = original.image;
      final scale = _longestSide / (Offset.zero & _sizeOf(image)).longestSide;
      final size = _sizeOf(image) * scale;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImageRect(
        image,
        Offset.zero & _sizeOf(image),
        Offset.zero & size,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: 2.5,
            sigmaY: 2.5,
            tileMode: TileMode.clamp,
          ),
      );
      canvas.drawColor(const Color(0x66000000), BlendMode.srcOver);
      final picture = recorder.endRecording();
      final blurred = await picture.toImage(
        size.width.ceil(),
        size.height.ceil(),
      );
      picture.dispose();
      return ImageInfo(image: blurred);
    } finally {
      original.dispose();
    }
  }

  static Size _sizeOf(ui.Image image) =>
      Size(image.width.toDouble(), image.height.toDouble());

  Future<ImageInfo> _resolveSource() {
    final completer = Completer<ImageInfo>();
    final stream = source.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (completer.isCompleted) {
          info.dispose();
          return;
        }
        completer.complete(info);
        stream.removeListener(listener);
      },
      onError: (error, stackTrace) {
        if (!completer.isCompleted) completer.completeError(error, stackTrace);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  @override
  bool operator ==(Object other) =>
      other is BlurredBackdropImage && other.source == source;

  @override
  int get hashCode => source.hashCode;
}
