import 'dart:io';
import 'package:exif_reader/exif_reader.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import '../../domain/models/media_type.dart';

/// Lets Android read files that Flutter can't decode by itself.
class NativeMediaService {
  static const _channel = MethodChannel('io.github.micw.openphotoframe/media');
  static final _log = Logger('NativeMediaService');

  /// Returns a JPEG of a HEIC picture, or of the first frame of a video, with
  /// its longest side at most [maxSize]. Throws if this device can't show the
  /// file, which includes videos that are too large for its video decoder.
  static Future<Uint8List> loadStill(File file, int maxSize) async {
    final bytes = isVideoFile(file.path)
        ? await _channel.invokeMethod<Uint8List>('loadVideoStill', {
            'path': file.path,
            'maxSize': maxSize,
          })
        : await _channel.invokeMethod<Uint8List>('loadHeic', {
            'path': file.path,
            'maxSize': maxSize,
            'orientation': await _readOrientation(file),
          });
    return bytes!;
  }

  /// EXIF orientation (1 to 8). Old Android versions don't apply it to HEIC.
  static Future<int> _readOrientation(File file) async {
    try {
      final exif = await readExifFromBytes(await file.readAsBytes());
      final values = exif.tags['Image Orientation']?.values.toList();
      final value = values?.firstOrNull;
      return value is int ? value : 1;
    } catch (e) {
      _log.warning('No orientation in ${file.path}: $e');
      return 1;
    }
  }
}
