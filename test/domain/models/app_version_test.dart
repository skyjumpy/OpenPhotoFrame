import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/app_version.dart';

void main() {
  bool newer(String a, String b) =>
      AppVersion.tryParse(a)! > AppVersion.tryParse(b)!;

  test('orders versions by number, not by text', () {
    expect(newer('1.12.1-dev.100', '1.12.1-dev.21'), isTrue);
    expect(newer('1.13.0-dev.5', '1.12.9'), isTrue);
    expect(newer('1.12.1', '1.12.1-dev.99'), isTrue);
    expect(newer('1.12.1-dev.99', '1.12.1'), isFalse);
    expect(newer('1.12.1-dev.21', '1.12.1-dev.21'), isFalse);
  });

  test('rejects anything else', () {
    for (final name in ['', 'v1.2.3', '1.2', '1.2.3-beta', '1.2.3-dev.x']) {
      expect(AppVersion.tryParse(name), isNull, reason: name);
    }
  });
}
