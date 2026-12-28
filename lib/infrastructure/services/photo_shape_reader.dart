import 'dart:io';
import 'dart:typed_data';

/// Returns the width / height of a picture as it is shown, so after applying
/// its EXIF rotation. Null if unknown: unreadable files, videos and HEIC.
///
/// Reads only a few small pieces of the file. Flutter's own way loads all of
/// it, which is too much for a small frame with thousands of photos.
Future<double?> readAspectRatio(File file) async {
  RandomAccessFile? reader;
  try {
    reader = await file.open();
    final head = await reader.read(30);
    if (head.length < 30) return null;
    final (int, int)? size;
    if (head[0] == 0xFF && head[1] == 0xD8) {
      size = await _jpegSize(reader);
    } else if (_hasText(head, 1, 'PNG')) {
      final data = ByteData.sublistView(head);
      size = (data.getUint32(16), data.getUint32(20));
    } else if (_hasText(head, 0, 'RIFF') && _hasText(head, 8, 'WEBP')) {
      size = _webpSize(head);
    } else {
      size = null;
    }
    if (size == null || size.$1 <= 0 || size.$2 <= 0) return null;
    return size.$1 / size.$2;
  } catch (_) {
    return null; // Damaged or just deleted
  } finally {
    await reader?.close();
  }
}

bool _hasText(Uint8List bytes, int offset, String text) =>
    bytes.length >= offset + text.length &&
    String.fromCharCodes(bytes, offset, offset + text.length) == text;

/// Walks through the segments of a JPEG file up to the one with the size.
Future<(int, int)?> _jpegSize(RandomAccessFile reader) async {
  var position = 2;
  var isTurned = false;
  while (true) {
    await reader.setPosition(position);
    final header = await reader.read(9);
    if (header.length < 9 || header[0] != 0xFF) return null;
    final marker = header[1];
    if (marker == 0xFF) {
      position++; // Padding
      continue;
    }
    final data = ByteData.sublistView(header);
    final length = data.getUint16(2);
    final isFrameHeader =
        marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isFrameHeader) {
      final height = data.getUint16(5);
      final width = data.getUint16(7);
      return isTurned ? (height, width) : (width, height);
    }
    // Start of the picture data, without a size before it
    if (marker == 0xDA || marker == 0xD9 || length < 2) return null;
    if (marker == 0xE1 && !isTurned) {
      await reader.setPosition(position + 4);
      // The rotation is always near the start of the EXIF data
      final size = length - 2 < 4096 ? length - 2 : 4096;
      isTurned = _isTurnedByExif(await reader.read(size));
    }
    position += 2 + length;
  }
}

/// True if the EXIF data says to turn the picture by 90 degrees either way.
bool _isTurnedByExif(Uint8List segment) {
  const tiff = 6; // After "Exif\0\0"
  if (!_hasText(segment, 0, 'Exif') || segment.length < tiff + 8) return false;
  final data = ByteData.sublistView(segment, tiff);
  final endian = _hasText(segment, tiff, 'II') ? Endian.little : Endian.big;
  final directory = data.getUint32(4, endian);
  if (directory + 2 > data.lengthInBytes) return false;
  final count = data.getUint16(directory, endian);
  for (var i = 0; i < count; i++) {
    final entry = directory + 2 + i * 12;
    if (entry + 12 > data.lengthInBytes) return false;
    if (data.getUint16(entry, endian) != 0x0112) continue;
    final orientation = data.getUint16(entry + 8, endian);
    return orientation >= 5 && orientation <= 8;
  }
  return false;
}

(int, int)? _webpSize(Uint8List head) {
  final data = ByteData.sublistView(head);
  int uint24(int offset) =>
      data.getUint16(offset, Endian.little) | head[offset + 2] << 16;

  if (_hasText(head, 12, 'VP8X')) return (uint24(24) + 1, uint24(27) + 1);
  if (_hasText(head, 12, 'VP8L')) {
    final bits = data.getUint32(21, Endian.little);
    return ((bits & 0x3FFF) + 1, (bits >> 14 & 0x3FFF) + 1);
  }
  if (_hasText(head, 12, 'VP8 ')) {
    return (
      data.getUint16(26, Endian.little) & 0x3FFF,
      data.getUint16(28, Endian.little) & 0x3FFF,
    );
  }
  return null;
}
