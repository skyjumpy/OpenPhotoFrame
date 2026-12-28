import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/slide_duration.dart';

void main() {
  test('offers 5 seconds to 15 minutes in ascending order', () {
    expect(slideDurationChoices.first, minSlideDurationSeconds);
    expect(slideDurationChoices.last, 15 * 60);
    expect(slideDurationChoices, [...slideDurationChoices]..sort());
  });
}
