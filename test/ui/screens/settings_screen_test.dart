import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/photo_info_font.dart';
import 'package:open_photo_frame/domain/models/photo_order.dart';
import 'package:open_photo_frame/ui/screens/settings_screen.dart';
import 'package:open_photo_frame/ui/widgets/photo_info_overlay.dart';
import 'package:permission_handler/permission_handler.dart';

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
    await tester.pump();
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

  testWidgets('the QR code for phones is offered with a folder only',
      (tester) async {
    await openSettings(tester, MemoryConfig()..customPhotoPath = '/photos');
    await tap(tester, find.text('Photo source'));
    expect(find.text('Show QR code'), findsOneWidget);

    await tap(tester, find.text('Select').last); // Nextcloud
    expect(find.text('Show QR code'), findsNothing);
  });

  testWidgets('filling the screen with landscape photos is off until chosen',
      (tester) async {
    final config = MemoryConfig();
    await openSettings(tester, config);

    expect(config.fillLandscapePhotos, isFalse);
    await tap(tester, find.text('Fill the screen with landscape photos'));
    expect(config.fillLandscapePhotos, isTrue);
  });

  testWidgets('the font of the photo info is saved and previewed',
      (tester) async {
    final config = MemoryConfig()..showPhotoInfo = true;
    await openSettings(tester, config);
    await tap(tester, find.text('Clock and photo info'));

    await tap(tester, find.text('Playwrite Österreich'));
    expect(config.photoInfoFont, PhotoInfoFont.playwriteAustria);
    final preview = tester.widget<PhotoInfoOverlay>(
      find.byType(PhotoInfoOverlay),
    );
    expect(preview.font, PhotoInfoFont.playwriteAustria);
  });

  testWidgets('pairs of portrait photos are off until chosen', (tester) async {
    final config = MemoryConfig();
    await openSettings(tester, config);

    expect(config.pairPortraitPhotos, isFalse);
    await tap(tester, find.text('Portrait photos in pairs'));
    expect(config.pairPortraitPhotos, isTrue);
  });

  testWidgets('the photo order and its direction are saved', (tester) async {
    final config = MemoryConfig();
    await openSettings(tester, config);

    expect(config.photoOrder, PhotoOrder.shuffle);
    expect(find.text('Start with'), findsNothing);

    await tap(tester, find.text('Date taken'));
    await tap(tester, find.text('Newest'));
    expect(config.photoOrder, PhotoOrder.date);
    expect(config.photoOrderReversed, isTrue);

    await tap(tester, find.text('File name'));
    expect(config.photoOrder, PhotoOrder.name);
    expect(config.photoOrderReversed, isFalse);
    expect(find.text('Z to A'), findsOneWidget);

    await tap(tester, find.text('Place'));
    expect(config.photoOrder, PhotoOrder.place);
    expect(find.text('Start with'), findsNothing);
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

  // Answers the Android photo permission dialog
  void answerPhotoPermission(WidgetTester tester, PermissionStatus answer) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => call.method == 'requestPermissions'
          ? {for (final id in call.arguments as List) id: answer.index}
          : PermissionStatus.restricted.index, // As before Android 11
    );
  }

  testWidgets('the local folder on Android starts with DCIM and is kept', (
    tester,
  ) async {
    answerPhotoPermission(tester, PermissionStatus.granted);
    final config = MemoryConfig();
    await openSettings(tester, config);
    await tap(tester, find.text('Photo source'));
    await tap(tester, find.text('Local folder').at(1));
    expect(find.text('/storage/emulated/0/DCIM'), findsOneWidget);
    await tap(tester, find.text('Back to slideshow'));
    expect(config.activeSourceType, '');
    expect(config.customPhotoPath, '/storage/emulated/0/DCIM');

    // Opening the settings again and leaving them must not lose the folder
    await tap(tester, find.text('open'));
    await tap(tester, find.text('Back to slideshow'));
    expect(config.customPhotoPath, '/storage/emulated/0/DCIM');
  });

  testWidgets('changing the local folder on Android opens the folder picker', (
    tester,
  ) async {
    answerPhotoPermission(tester, PermissionStatus.granted);
    await openSettings(tester, MemoryConfig());
    await tap(tester, find.text('Photo source'));
    await tap(tester, find.text('Local folder').at(1));
    await tester.tap(find.text('Change'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Select Photo Folder'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(find.text('/storage/emulated/0/DCIM'), findsOneWidget);
  });

  testWidgets('only the local folder and Nextcloud are offered', (
    tester,
  ) async {
    await openSettings(tester, MemoryConfig()..customPhotoPath = '/photos');
    await tap(tester, find.text('Photo source'));
    expect(find.text('Selected'), findsOneWidget);
    expect(find.text('Select'), findsOneWidget);
  });

  testWidgets('without photo permission the local folder is not selected', (
    tester,
  ) async {
    answerPhotoPermission(tester, PermissionStatus.denied);
    final config = MemoryConfig();
    await openSettings(tester, config);
    await tap(tester, find.text('Photo source'));
    await tap(tester, find.text('Local folder').at(1));
    expect(find.text('Photo permission denied'), findsOneWidget);
    await tap(tester, find.text('Back to slideshow'));
    expect(config.customPhotoPath, isNull);
  });

  testWidgets('permissions that newer Android versions need are offered', (
    tester,
  ) async {
    const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
    const screenControl = MethodChannel(
      'io.github.micw.openphotoframe/screen_control',
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() {
      messenger.setMockMethodCallHandler(permissions, null);
      messenger.setMockMethodCallHandler(screenControl, null);
    });
    final granted = <int>{};
    var hasSettingsPage = false;
    final temp = Directory.systemTemp.createTempSync('settings_test');
    addTearDown(() => temp.deleteSync(recursive: true));
    // Leads to a folder that nobody can write to, until access is granted
    final folder = Link('${temp.path}/photos')..createSync('/proc');
    messenger.setMockMethodCallHandler(permissions, (call) async {
      if (call.method == 'checkPermissionStatus') {
        return granted.contains(call.arguments) ? 1 : 0;
      }
      if (!hasSettingsPage) throw PlatformException(code: 'error');
      granted.addAll((call.arguments as List).cast<int>());
      return {for (final id in call.arguments as List) id: 1};
    });
    messenger.setMockMethodCallHandler(
      screenControl,
      (call) async => call.method == 'canOpenByItself'
          ? granted.contains(Permission.systemAlertWindow.value)
          : null,
    );
    await openSettings(tester, MemoryConfig()..customPhotoPath = folder.path);

    await tap(tester, find.text('Photo source'));
    await tap(tester, find.text('Allow'));
    expect(find.textContaining('with ADB'), findsOneWidget);
    expect(find.text('Receive and delete photos'), findsOneWidget);

    hasSettingsPage = true;
    await tap(tester, find.text('Allow'));
    expect(granted, contains(Permission.manageExternalStorage.value));
    // Some frames refuse the access nevertheless
    expect(find.textContaining('Restart the frame'), findsOneWidget);
    expect(find.text('Receive and delete photos'), findsOneWidget);

    folder.updateSync((Directory('${temp.path}/writable')..createSync()).path);
    await tap(tester, find.text('Allow'));
    expect(find.text('Receive and delete photos'), findsNothing);

    await tap(tester, find.text('Device'));
    expect(find.text('Open by itself'), findsOneWidget);
    await tap(tester, find.text('Allow'));
    expect(find.text('Open by itself'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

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
