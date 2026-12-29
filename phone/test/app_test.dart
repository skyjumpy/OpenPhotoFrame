import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:send_to_frame/frame_client.dart';
import 'package:send_to_frame/main.dart';
import 'package:send_to_frame/photo_layout.dart';
import 'package:send_to_frame/platform.dart' show Platform;
import 'package:send_to_frame/storage.dart';
import 'package:send_to_frame/widgets.dart';

void main() {
  late Directory folder;
  late Services services;
  late List<String> calls;
  List<Map<String, Object?>>? shared;
  String? link;
  var canSeeLocations = true;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('send_to_frame_test');
    calls = [];
    shared = null;
    link = null;
    canSeeLocations = true;
    const channel = MethodChannel('send_to_frame');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'takeSharedFiles':
              final files = shared;
              shared = null;
              return files;
            case 'takeLink':
              final uri = link;
              link = null;
              return uri;
            case 'copy':
              final uri = call.arguments['uri'] as String;
              if (uri == 'gone') throw PlatformException(code: 'FAILED');
              File(uri).copySync(call.arguments['path'] as String);
              return canSeeLocations;
            case 'canSeeLocations':
              return canSeeLocations;
            case 'askForPermissions':
              return canSeeLocations = true;
          }
          return null;
        });
    services = Services(Platform(), folder);
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SendToFrameApp(services: services));
    await settle(tester);
  }

  /// A picture whose upper half is red and whose lower half is blue.
  Future<Map<String, Object?>> picture(
    WidgetTester tester,
    String name,
    int width,
    int height,
  ) async {
    final file = File('${folder.path}/source-$name');
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
        ..drawColor(Colors.blue, BlendMode.src)
        ..drawRect(
          Rect.fromLTWH(0, 0, width.toDouble(), height / 2),
          Paint()..color = Colors.red,
        );
      final image = await recorder.endRecording().toImage(width, height);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      file.writeAsBytesSync(data!.buffer.asUint8List());
    });
    return {'uri': file.path, 'name': name, 'modified': 1000};
  }

  void connect(String name, {Map<String, dynamic> screen = const {}}) {
    final frame = Frame(id: name, name: name, key: 'key');
    services.frames
      ..put(frame)
      ..remember(
        frame,
        address: const FrameAddress('240.0.0.1', 1), // Can't exist
        description: screen,
      );
  }

  Map<String, dynamic> sentDetails(int index) {
    final item = services.outbox.load()[index];
    return readJson(File('${folder.path}/outbox/${item.id}/item.json'))!;
  }

  testWidgets('explains how to connect first', (tester) async {
    shared = [await picture(tester, 'a.png', 40, 30)];
    await open(tester);
    expect(find.textContaining('Connect the app'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await settle(tester);
    expect(find.text('Connect with the photo frame'), findsOneWidget);
  });

  testWidgets('sends photos right away', (tester) async {
    connect('Living room');
    shared = [
      await picture(tester, 'a.png', 40, 30),
      await picture(tester, 'b.png', 40, 30),
      {'uri': 'gone', 'name': 'c.jpg', 'modified': null},
    ];
    await open(tester);
    expect(find.text('1 of 3'), findsOneWidget);
    await tester.tap(find.text('Send all 2')); // One can't be read
    await settle(tester);

    expect(calls, contains('startSending'));
    expect(services.outbox.load(), hasLength(2));
    final item = sentDetails(0);
    expect((item['frame'], item['name']), ('Living room', 'a.png'));
    expect(item['details'], {'modified': '1000'});
    expect(find.text('Sending 1 of 2'), findsOneWidget);
    expect(services.drafts.listSync(), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sends the chosen crop and comment', (tester) async {
    connect('Kitchen');
    connect('Living room', screen: {'width': 1280, 'height': 800});
    shared = [await picture(tester, 'a.png', 400, 400)];
    await open(tester);
    await tester.tap(find.text('Living room'));
    await tester.pump();
    await tester.tap(find.text('Fill the screen'));
    await tester.pump();
    // 380 wide and 237.5 high, so 142.5 are hidden. The first 18 pixels only
    // start the gesture.
    await tester.timedDrag(
      find.byType(PhotoPreview),
      const Offset(0, -53.6),
      const Duration(milliseconds: 500),
      warnIfMissed: false,
    );
    await tester.enterText(find.byType(TextField), 'By the lake');
    await tester.pump();
    await tester.tap(find.text('Send'));
    await settle(tester);

    final item = sentDetails(0);
    expect(item['frame'], 'Living room');
    final details = item['details'] as Map;
    expect(details['fit'], 'fill');
    expect(double.parse(details['position'] as String), closeTo(0.5, 0.05));
    expect(details['comment'], 'By the lake');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('offers to send the location', (tester) async {
    connect('Living room');
    canSeeLocations = false;
    shared = [await picture(tester, 'a.png', 40, 30)];
    await open(tester);
    expect(find.text('With location'), findsNothing);
    await tester.tap(find.text('Allow'));
    await settle(tester);
    expect(find.text('With location'), findsOneWidget);
    expect(find.text('Allow'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('ignores links that are not from a frame', (tester) async {
    for (final bad in [
      'sendtoframe://other?address=10.0.0.1&port=1&key=k',
      'sendtoframe://connect?address=example.com&port=1&key=k',
      'sendtoframe://connect',
    ]) {
      link = bad;
      await open(tester);
      expect(services.frames.load(), isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('shows photos that wait or have problems', (tester) async {
    connect('Living room');
    for (final name in ['a.jpg', 'b.gif']) {
      services.outbox.add(
        File('${folder.path}/shared')..writeAsBytesSync([1]),
        frameId: 'Living room',
        name: name,
        details: const {},
      );
    }
    final file = File(
      '${folder.path}/outbox/${services.outbox.load().last.id}/item.json',
    );
    writeJson(file, {...readJson(file)!, 'result': 'unsupported'});
    writeJson(File('${folder.path}/outbox/state.json'), {'notFound': true});

    await open(tester);
    expect(calls, contains('startSending')); // Tries again when opened
    await tester.tap(find.text('View'));
    await settle(tester);
    expect(find.textContaining('can\'t be reached'), findsOneWidget);
    expect(find.textContaining('can\'t show this kind'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(services.outbox.load().last.result, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('a photo that is moved is cropped', () {
    final layout = PhotoLayout(
      const FrameScreen(size: Size(1600, 900), fillLandscape: true),
      aspectRatio: 4 / 3,
      isVideo: false,
    );
    expect(layout.automaticFit, PhotoFit.fill);
    expect(layout.hiddenHeight(PhotoFit.fill), closeTo(1 / 3, 0.001));
    expect(layout.hiddenHeight(PhotoFit.whole), 0);
  });
}
