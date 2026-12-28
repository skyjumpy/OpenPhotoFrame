import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/infrastructure/services/photo_shape_reader.dart';

/// Pictures of 8 x 4 pixels. The turned one is shown as 4 x 8.
const _pictures = {
  'plain.jpg':
      '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAAEAAgBAREA/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/9oACAEBAAA/APn+v//Z',
  'turned.jpg':
      '/9j/4AAQSkZJRgABAQAAAQABAAD/4QAiRXhpZgAATU0AKgAAAAgAAQESAAMAAAABAAYAAAAAAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAAEAAgBAREA/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/9oACAEBAAA/APn+v//Z',
  'progressive_upside_down.jpg':
      '/9j/4AAQSkZJRgABAQAAAQABAAD/4QAiRXhpZgAATU0AKgAAAAgAAQESAAMAAAABAAMAAAAAAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wgALCAAEAAgBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAAB//aAAgBAQAAAAE//8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABBQJ//8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQAGPwJ//8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPyF//9oACAEBAAAAEH//xAAUEAEAAAAAAAAAAAAAAAAAAAAA/9oACAEBAAE/EH//2Q==',
  'photo.png':
      'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAECAAAAACWpiEsAAAAC0lEQVR4nGNgIAwAACQAAbZm3wQAAAAASUVORK5CYII=',
  'lossy.webp':
      'UklGRiQAAABXRUJQVlA4IBgAAAAwAQCdASoIAAQAAUAmJaQAA3AA/v02aAA=',
  'lossless.webp':
      'UklGRhoAAABXRUJQVlA4TA4AAAAvB8AAAAcQEf0PRET/Aw==',
  'extended.webp':
      'UklGRlgAAABXRUJQVlA4WAoAAAAIAAAABwAAAwAAVlA4IBgAAAAwAQCdASoIAAQAAUAmJaQAA3AA/v02aABFWElGGgAAAE1NACoAAAAIAAEBEgADAAAAAQADAAAAAAAA',
};

void main() {
  late Directory directory;

  setUp(() => directory = Directory.systemTemp.createTempSync('shape_test'));
  tearDown(() => directory.deleteSync(recursive: true));

  File write(String name, List<int> bytes) =>
      File('${directory.path}/$name')..writeAsBytesSync(bytes);

  for (final MapEntry(key: name, value: data) in _pictures.entries) {
    test('reads the shape of $name', () async {
      final file = write(name, base64Decode(data));
      final aspectRatio = await readAspectRatio(file);
      expect(aspectRatio, name == 'turned.jpg' ? 0.5 : 2);

      // The same as Flutter will show it
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final image = (await codec.getNextFrame()).image;
      expect(aspectRatio, image.width / image.height);
    });
  }

  test('unreadable files have no shape', () async {
    final jpeg = base64Decode(_pictures['plain.jpg']!);
    expect(await readAspectRatio(write('cut.jpg', jpeg.sublist(0, 60))), null);
    expect(await readAspectRatio(write('empty.jpg', [])), null);
    expect(await readAspectRatio(write('a.mp4', List.filled(99, 0))), null);
    expect(await readAspectRatio(File('${directory.path}/none.jpg')), null);
  });
}
