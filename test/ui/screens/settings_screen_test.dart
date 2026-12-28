import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/ui/screens/settings_screen.dart';

import 'screen_test_harness.dart';

void main() {
  setUp(setUpScreenTest);

  Future<void> openSettings(
    WidgetTester tester,
    MemoryConfig config, {
    Size size = const Size(1920, 1080),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('a tapped slide duration is saved right away', (tester) async {
    final config = MemoryConfig()..slideDurationSeconds = 600;
    await openSettings(tester, config);

    await tap(tester, find.text('5 sec'));
    expect(config.slideDurationSeconds, 5);
    expect(find.text('5 sec per photo'), findsOneWidget);
  });

  testWidgets('a duration without a button is shown and kept', (tester) async {
    final config = MemoryConfig()..slideDurationSeconds = 420;
    await openSettings(tester, config);

    expect(find.text('7 min'), findsOneWidget);
    await tap(tester, find.text('Back to slideshow'));
    expect(find.text('open'), findsOneWidget);
    expect(config.slideDurationSeconds, 420);
  });

  testWidgets('settings for new photos are saved', (tester) async {
    final config = MemoryConfig();
    await openSettings(tester, config);

    await tap(tester, find.text('2 min').last);
    expect(config.newPhotoDurationSeconds, 120);
    await tap(tester, find.text('Show new photos right away'));
    expect(config.showNewPhotosFirst, isFalse);
    expect(find.text('Show each new photo for'), findsNothing);
  });

  testWidgets('the night schedule is saved only when leaving, also with the '
      'Android back button', (tester) async {
    final config = MemoryConfig()
      ..nightStartHour = 22
      ..nightStartMinute = 10;
    await openSettings(tester, config);

    await tap(tester, find.text('Night'));
    await tap(tester, find.text('Turn off at night'));
    // 22:10 moves to the next full quarter hour
    await tap(tester, find.byIcon(Icons.add).at(1));
    expect(find.text('22:15'), findsOneWidget);
    expect(config.scheduleEnabled, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(config.scheduleEnabled, isTrue);
    expect(config.nightStartMinute, 15);
  });

  for (final size in const [
    Size(1920, 1080),
    Size(1080, 1920),
    Size(1280, 800),
    Size(390, 844),
    Size(844, 390),
  ]) {
    testWidgets('every section fits on $size', (tester) async {
      final config = MemoryConfig()
        ..showClock = true
        ..showPhotoInfo = true
        ..scheduleEnabled = true
        ..autoUpdateEnabled = true;
      await openSettings(tester, config, size: size);
      for (final section in [
        'Photo source',
        'Clock and photo info',
        'Night',
        'Device',
        'Slideshow',
      ]) {
        await tap(tester, find.text(section).first);
        if (section == 'Photo source') await tap(tester, find.text('Nextcloud'));
        // Build everything below the fold too; overflows fail the test
        await tester.drag(find.byType(ListView).last, const Offset(0, -3000));
        await tester.pumpAndSettle();
      }
    });
  }
}
