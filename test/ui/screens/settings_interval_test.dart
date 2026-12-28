import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/ui/screens/settings_screen.dart';

import 'screen_test_harness.dart';

void main() {
  setUp(setUpScreenTest);

  testWidgets('settings offer and save 5 seconds, and keep longer values', (
    tester,
  ) async {
    final config = MemoryConfig()..slideDurationSeconds = 600;
    await tester.pumpWidget(
      testApp(
        config,
        FakePhotoService(Duration.zero),
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );

    Future<void> open() async {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> back() async {
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.text('10 min'), findsOneWidget);
    await back();
    expect(config.slideDurationSeconds, 600);

    await open();
    await tester.drag(find.byType(Slider).first, const Offset(-2000, 0));
    await tester.pumpAndSettle();
    expect(find.text('5 sec'), findsOneWidget);
    await back();
    expect(config.slideDurationSeconds, 5);
  });
}
