import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/file_name_date.dart';

void main() {
  final day = DateTime(2024, 12, 25);
  final time = DateTime(2024, 12, 25, 14, 30, 5);
  final names = {
    'IMG-20241225-WA0001.jpg': day,
    'VID-20241225-WA0001.mp4': day,
    'WhatsApp Image 2024-12-25 at 14.30.05.jpeg': time,
    'WhatsApp Image 2024-12-25 at 14.30.05 (1).jpeg': time,
    'IMG_20241225_143005.jpg': time,
    'PXL_20241225_143005123.jpg': time,
    'Screenshot_20241225-143005.png': time,
    '20241225143005.jpg': time,
    '2024-12-25_14-30-05.jpg': time,
    '2024-12-25.jpg': day,
    'IMG_20241225_253000.jpg': day, // Not a time
    'IMG_1234.sync-conflict-20241225-143005-ABCDEFG.jpg': null,
    'IMG_20241225_143005.sync-conflict-20260101-080000-ABCDEFG.jpg': time,
    'photo.jpg': null,
    '123456789.jpg': null,
    'IMG_20241325.jpg': null,
    '20240230.jpg': null,
    '18991231.jpg': null,
    '29991231.jpg': null, // In the future
  };
  for (final MapEntry(key: name, value: date) in names.entries) {
    test('$name: $date', () {
      expect(dateFromFileName('/DCIM/2020-01-01/$name'), date);
    });
  }
}
