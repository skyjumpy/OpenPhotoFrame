import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/storage_provider.dart';
import 'package:open_photo_frame/ui/screens/add_photos_screen.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'screen_test_harness.dart';

class _Storage extends Fake implements StorageProvider {
  _Storage(this.folder);

  final Directory folder;

  @override
  Future<Directory> getPhotoDirectory() async => folder;
}

void main() {
  late Directory folder;
  InternetAddress? wifi;
  Set<String>? result;

  setUp(() {
    setUpScreenTest();
    rootBundle.clear(); // Loads that belong to an earlier test never finish
    folder = Directory.systemTemp.createTempSync('add_photos_test');
    wifi = InternetAddress.loopbackIPv4;
  });
  tearDown(() => folder.deleteSync(recursive: true));

  /// Lets real files and sockets work, which the fake clock of tests blocks.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
  }

  Future<void> open(WidgetTester tester, {Size? size}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size ?? const Size(1920, 1080);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Provider<StorageProvider>.value(
        value: _Storage(folder),
        child: testApp(
          MemoryConfig(),
          FakePhotoService(Duration.zero),
          const Text('Slideshow'),
        ),
      ),
    );
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<Set<String>>(
              builder: (_) => AddPhotosScreen(findAddress: () async => wifi),
            ),
          )
          .then((value) => result = value),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
  }

  Uri? shownAddress(WidgetTester tester) {
    final text = tester
        .widgetList<Text>(find.byType(Text))
        .map((text) => text.data ?? '')
        .where((text) => text.startsWith('http'))
        .firstOrNull;
    return text == null ? null : Uri.parse(text);
  }

  Future<bool> isReachable(WidgetTester tester, Uri address) async =>
      (await tester.runAsync(() async {
        try {
          final socket = await Socket.connect(address.host, address.port);
          socket.destroy();
          return true;
        } on SocketException {
          return false;
        }
      }))!;

  /// Sends a request by hand, as tests replace the HTTP client. The server can
  /// only answer while the test clock moves.
  Future<void> post(
    WidgetTester tester,
    Uri address,
    String route,
    List<int> body,
  ) async {
    final socket = (await tester.runAsync(
      () => Socket.connect(address.host, address.port),
    ))!;
    socket.listen((_) {}, onError: (_) {});
    socket.write(
      'POST ${address.path}$route HTTP/1.1\r\nHost: frame\r\n'
      'Content-Length: ${body.length}\r\n\r\n',
    );
    socket.add(body);
    await settle(tester);
    socket.destroy();
  }

  for (final size in const [Size(1920, 1080), Size(1080, 1920), Size(1024, 600)]) {
    testWidgets('shows the code on a $size screen', (tester) async {
      await open(tester, size: size);

      expect(find.byType(QrImageView), findsOneWidget);
      expect(shownAddress(tester), isNotNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('counts received files and closes when the phone is done', (tester) async {
    await open(tester);
    final address = shownAddress(tester)!;

    await post(tester, address, '/files?name=a.png', testPng);
    expect(find.text('1 new file has arrived'), findsOneWidget);
    await post(tester, address, '/files?name=b.png', testPng);
    expect(find.text('1 new file has arrived\n1 was already here'), findsOneWidget);
    expect(File('${folder.path}/a.png').existsSync(), isTrue);

    await post(tester, address, '/done', const []);
    await tester.pumpAndSettle();
    await settle(tester);

    expect(find.byType(AddPhotosScreen), findsNothing);
    expect(await isReachable(tester, address), isFalse);
  });

  testWidgets('offers to look through the new photos', (tester) async {
    await open(tester);
    expect(find.text('Look through new photos'), findsNothing);
    await post(tester, shownAddress(tester)!, '/files?name=a.png', testPng);
    await tester.tap(find.text('Look through new photos'));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(find.byType(AddPhotosScreen), findsNothing);
    expect(result, {'${folder.path}/a.png'});
  });

  testWidgets('the phone can start the review of its photos', (tester) async {
    await open(tester);
    final address = shownAddress(tester)!;
    await post(tester, address, '/files?name=a.png', testPng);
    await post(tester, address, '/review', const []);
    await tester.pumpAndSettle();
    await settle(tester);
    expect(find.byType(AddPhotosScreen), findsNothing);
    expect(result, {'${folder.path}/a.png'});
  });

  testWidgets('closes by itself, and the page with it', (tester) async {
    await open(tester);
    final address = shownAddress(tester)!;
    expect(await isReachable(tester, address), isTrue);

    await tester.pump(addPhotosIdleTimeout);
    await tester.pumpAndSettle();
    await settle(tester);

    expect(find.byType(AddPhotosScreen), findsNothing);
    expect(await isReachable(tester, address), isFalse);
  });

  testWidgets('shows the code as soon as there is Wi-Fi', (tester) async {
    wifi = null;
    await open(tester);
    expect(find.byType(QrImageView), findsNothing);
    expect(find.textContaining('not connected to Wi-Fi'), findsOneWidget);

    wifi = InternetAddress.loopbackIPv4;
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(find.byType(QrImageView), findsOneWidget);
  });

  testWidgets('is not reachable while the app is in the background', (tester) async {
    await open(tester);
    final address = shownAddress(tester)!;

    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    expect(await isReachable(tester, address), isFalse);

    for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
    expect(shownAddress(tester), address);
    expect(await isReachable(tester, address), isTrue);
  });
}
