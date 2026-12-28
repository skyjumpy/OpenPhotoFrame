import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/slide_duration.dart';

void main() {
  test('offers 5 seconds to 1 minute and keeps every minute up to 15', () {
    expect(slideDurationSteps.first, minSlideDurationSeconds);
    expect(slideDurationSteps.where((s) => s < 60), [5, 10, 15, 20, 30, 45]);
    expect(
      slideDurationSteps.where((s) => s >= 60),
      [for (var minute = 1; minute <= 15; minute++) minute * 60],
    );
  });

  test('every offered step maps to itself', () {
    for (var i = 0; i < slideDurationSteps.length; i++) {
      expect(nearestSlideDurationIndex(slideDurationSteps[i]), i);
    }
  });

  test('other values map to the closest step', () {
    int nearest(int s) => slideDurationSteps[nearestSlideDurationIndex(s)];
    expect(nearest(0), 5);
    expect(nearest(27), 30);
    expect(nearest(100), 120);
    expect(nearest(90), 60);
    expect(nearest(5000), 900);
  });
}
