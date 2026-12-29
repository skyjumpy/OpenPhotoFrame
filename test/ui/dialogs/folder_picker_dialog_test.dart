import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/l10n/app_localizations.dart';
import 'package:open_photo_frame/ui/dialogs/folder_picker_dialog.dart';

void main() {
  late Directory temp;
  late String internal;
  late String card;
  String? picked;

  setUp(() {
    picked = null;
    temp = Directory.systemTemp.createTempSync('folder_picker');
    internal = '${temp.path}/internal';
    card = '${temp.path}/card';
    for (final path in [
      '$internal/DCIM/Camera',
      '$internal/DCIM/.stversions',
      '$internal/Family',
      card,
    ]) {
      Directory(path).createSync(recursive: true);
    }
    File('$internal/Family/a.jpg').createSync();
    File('$internal/Family/b.mp4').createSync();
    File('$internal/Family/notes.txt').createSync();
  });
  tearDown(() => temp.deleteSync(recursive: true));

  // Reading folders takes several steps of real time, which tests don't let pass by themselves
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await settle(tester);
  }

  Future<void> open(
    WidgetTester tester,
    String initialPath, {
    List<String>? roots,
    Size size = const Size(1920, 1080),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await pickFolder(
              context,
              roots: roots ?? [internal],
              initialPath: initialPath,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tap(tester, 'open');
  }

  testWidgets('a folder next to the current one can be picked', (tester) async {
    await open(tester, '$internal/DCIM');
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('.stversions'), findsNothing);

    await tap(tester, 'One level up');
    // The internal storage is the only one, so there is nothing above it
    expect(find.text('One level up'), findsNothing);
    await tap(tester, 'Family');
    expect(find.textContaining('2 photos directly'), findsOneWidget);
    await tap(tester, 'Use this folder');
    expect(picked, '$internal/Family');
  });

  testWidgets('cancelling picks nothing', (tester) async {
    await open(tester, '$internal/DCIM');
    await tap(tester, 'Cancel');
    expect(find.text('Camera'), findsNothing);
    expect(picked, isNull);
  });

  testWidgets('a missing folder opens the closest one above it', (
    tester,
  ) async {
    await open(tester, '$internal/DCIM/gone/deeper');
    expect(find.text('$internal/DCIM'), findsOneWidget);
  });

  testWidgets('an SD card can be reached', (tester) async {
    await open(tester, internal, roots: [internal, card]);
    await tap(tester, 'One level up');
    await tap(tester, card);
    await tap(tester, 'Use this folder');
    expect(picked, card);
  });

  testWidgets('an unreadable folder cannot be used', (tester) async {
    await open(tester, '${temp.path}/other', roots: ['${temp.path}/missing']);
    expect(find.text("This folder can't be read."), findsOneWidget);
    await tap(tester, 'Use this folder');
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('fits on small screens', (tester) async {
    await open(tester, '$internal/DCIM', size: const Size(844, 390));
    expect(find.text('Use this folder'), findsOneWidget);
  });
}
