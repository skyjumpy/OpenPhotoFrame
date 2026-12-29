import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/infrastructure/services/home_network.dart';
import 'package:open_photo_frame/infrastructure/services/photo_upload_server.dart';

Uint8List jpeg(int size, {int seed = 1}) {
  final random = Random(seed);
  final bytes = Uint8List.fromList(
    List.generate(size, (_) => random.nextInt(256)),
  );
  return bytes..setAll(0, const [0xFF, 0xD8, 0xFF]);
}

void main() {
  late Directory folder;
  late PhotoUploadServer server;
  late HttpClient client;
  int? freeSpace;
  var finished = 0;
  var reviews = 0;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('upload_test');
    client = HttpClient();
    freeSpace = null;
    finished = 0;
    reviews = 0;
    server = PhotoUploadServer(
      folder: folder,
      page: '<html>page</html>',
      freeSpace: () async => freeSpace,
      onFinished: ({required review}) {
        finished++;
        reviews += review ? 1 : 0;
      },
      maxPhotoBytes: 1000000,
      maxVideoBytes: 2000000,
      stallTimeout: const Duration(milliseconds: 300),
    );
    await server.start(InternetAddress.loopbackIPv4);
  });

  tearDown(() async {
    client.close(force: true);
    server.dispose();
    await folder.delete(recursive: true);
  });

  Uri url(String route, [Map<String, String>? query]) => server.address!
      .replace(path: '${server.address!.path}$route', queryParameters: query);

  Future<(int, String)> request(
    String method,
    Uri url, [
    List<int> body = const [],
  ]) async {
    final request = await client.openUrl(method, url);
    request.contentLength = body.length;
    request.add(body);
    final response = await request.close();
    return (response.statusCode, await utf8.decodeStream(response));
  }

  Future<String> post(
    String route,
    String name,
    List<int> body, {
    int? size,
    DateTime? modified,
  }) async {
    final (_, answer) = await request(
      'POST',
      url(route, {
        'name': name,
        'size': '${size ?? body.length}',
        if (modified != null) 'modified': '${modified.millisecondsSinceEpoch}',
      }),
      body,
    );
    return (jsonDecode(answer) as Map)['result'] as String;
  }

  Future<String> check(String name, int size) =>
      post('/check', name, const [], size: size);
  Future<String> send(String name, List<int> body, {DateTime? modified}) =>
      post('/files', name, body, modified: modified);

  List<String> files() =>
      folder.listSync(recursive: true).whereType<File>().map((f) {
        return f.path.substring(folder.path.length + 1);
      }).toList()..sort();

  test('saves a photo with its name, content and date', () async {
    final photo = jpeg(300000);
    final date = DateTime(2020, 5, 17, 12);

    expect(await check('Oma & Opa.jpg', photo.length), 'ok');
    expect(await send('Oma & Opa.jpg', photo, modified: date), 'saved');

    expect(files(), ['Oma & Opa.jpg']);
    final file = File('${folder.path}/Oma & Opa.jpg');
    expect(await file.readAsBytes(), photo);
    expect(await file.lastModified(), date);
    expect(server.savedCount, 1);
    expect(server.isReceiving, isFalse);
  });

  test('serves nothing but the page, and only at the secret address', () async {
    await send('a.jpg', jpeg(100));
    final secret = server.address!;

    expect(await request('GET', secret), (200, '<html>page</html>'));
    for (final path in ['/', '/files', '/wrong', '/wrong/files']) {
      expect((await request('GET', secret.replace(path: path))).$1, 404);
      expect((await request('POST', secret.replace(path: path))).$1, 404);
    }
    expect((await request('GET', url('/a.jpg'))).$1, 404);
    expect((await request('GET', url('/files'))).$1, 404);
    expect((await request('DELETE', url('/files'))).$1, 404);
    expect((await request('PUT', url('/a.jpg'))).$1, 404);
    expect(files(), ['a.jpg']);
  });

  test('uses a new address each time', () async {
    final other = PhotoUploadServer(
      folder: folder,
      page: '',
      freeSpace: () async => null,
    );
    addTearDown(other.dispose);
    await other.start(InternetAddress.loopbackIPv4);

    expect(other.address!.path, hasLength(11));
    expect(other.address!.path, isNot(server.address!.path));
  });

  test('skips files the frame already has, also in subfolders', () async {
    final photo = jpeg(5000);
    await Directory('${folder.path}/2019').create();
    await File('${folder.path}/2019/old.jpg').writeAsBytes(photo);

    expect(await send('new.jpg', photo), 'duplicate');
    expect(await send('other.jpg', jpeg(5000, seed: 2)), 'saved');
    expect(await send('again.jpg', jpeg(5000, seed: 2)), 'duplicate');

    expect(files(), ['2019/old.jpg', 'other.jpg']);
    expect(server.savedCount, 1);
    expect(server.duplicateCount, 2);
  });

  test('adds a photo again after it was deleted', () async {
    await send('a.jpg', jpeg(5000));
    await File('${folder.path}/a.jpg').delete();

    expect(await send('a.jpg', jpeg(5000)), 'saved');
  });

  test('recognizes a photo whose location was blanked out', () async {
    final photo = jpeg(400000);
    final blanked = Uint8List.fromList(photo)..fillRange(1000, 1200, 0);
    final different = Uint8List.fromList(photo)..fillRange(300000, 300200, 0);
    await send('a.jpg', photo);

    expect(await send('b.jpg', blanked), 'duplicate');
    expect(await send('c.jpg', different), 'saved');
  });

  test('two phones sending the same photo add it once', () async {
    final photo = jpeg(200000);
    final results = await Future.wait([
      send('a.jpg', photo),
      send('b.jpg', photo),
    ]);

    expect(results, unorderedEquals(['saved', 'duplicate']));
    expect(files(), hasLength(1));
  });

  test('never replaces a file', () async {
    await send('a.jpg', jpeg(100, seed: 1));
    await send('a.jpg', jpeg(200, seed: 2));
    await send('a.jpg', jpeg(300, seed: 3));

    expect(files(), ['a (2).jpg', 'a (3).jpg', 'a.jpg']);
    expect(await File('${folder.path}/a.jpg').length(), 100);
  });

  test('never writes outside the folder', () async {
    final names = ['../x.jpg', '/etc/x.jpg', r'..\x.jpg', '.x.jpg'];
    for (final (index, name) in names.indexed) {
      expect(await send(name, jpeg(100 + index)), 'saved');
    }

    expect(files(), hasLength(4));
    expect(files().where((f) => f.contains('/') || f.startsWith('.')), isEmpty);
    expect(File('${folder.parent.path}/x.jpg').existsSync(), isFalse);
  });

  test('rejects other kinds of files', () async {
    expect(await check('virus.apk', 100), 'unsupported');
    expect(await check('animation.gif', 100), 'unsupported');
    expect(await check('noextension', 100), 'unsupported');
    expect(await check('', 100), 'unsupported');
    expect(await send('page.html', jpeg(100)), 'unsupported');
    expect(await send('fake.jpg', ascii.encode('<html></html>')), 'unsupported');
    expect(files(), isEmpty);
  });

  test('accepts everything the slideshow shows', () async {
    expect(await send('a.JPG', jpeg(100)), 'saved');
    expect(await send('b.png', [0x89, 0x50, 0x4E, 0x47, 1]), 'saved');
    expect(await send('c.webp', ascii.encode('RIFF1234WEBPVP8 ')), 'saved');
    expect(await send('d.heic', ascii.encode('1234ftypheic1234')), 'saved');
    expect(await send('e.mp4', ascii.encode('1234ftypisom')), 'saved');
  });

  test('limits the size, with more room for videos', () async {
    expect(await check('a.jpg', 1000001), 'tooLarge');
    expect(await check('a.mp4', 1000001), 'ok');
    expect(await check('a.mp4', 2000001), 'tooLarge');
    expect(await check('a.jpg', 0), 'failed');
    expect(files(), isEmpty);
  });

  test('keeps some storage free', () async {
    freeSpace = PhotoUploadServer.reservedBytes + 1000;
    expect(await check('a.jpg', 1000), 'ok');
    expect(await check('a.jpg', 1001), 'noSpace');
    expect(await send('a.jpg', jpeg(1000)), 'saved');
  });

  test('leaves nothing behind when a phone disappears', () async {
    final sockets = [
      for (var i = 0; i < 2; i++)
        await Socket.connect(server.address!.host, server.address!.port),
    ];
    for (final socket in sockets) {
      socket.listen((_) {}, onError: (_) {});
      socket.write(
        'POST ${server.address!.path}/files?name=a.jpg HTTP/1.1\r\n'
        'Host: frame\r\nContent-Length: 5000\r\n\r\n',
      );
      socket.add(jpeg(1000));
      await socket.flush();
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(server.isReceiving, isTrue);
    // Hidden from the slideshow and never sent by Syncthing
    expect(files(), everyElement(startsWith('.syncthing.')));

    sockets.first.destroy(); // The other one just stops sending
    await Future<void>.delayed(const Duration(milliseconds: 600));

    expect(server.isReceiving, isFalse);
    expect(files(), isEmpty);
    expect(server.savedCount, 0);
    sockets.last.destroy();
  });

  test('removes unfinished files of a crash, but not those of Syncthing', () async {
    await server.stop();
    final left = File('${folder.path}/.syncthing.openphotoframe-upload-0.tmp');
    final foreign = File('${folder.path}/.syncthing.a.jpg.tmp');
    await left.create();
    await foreign.create();

    await server.start(InternetAddress.loopbackIPv4);

    expect(files(), ['.syncthing.a.jpg.tmp']);
  });

  test('is unreachable after stopping, and returns at the same address', () async {
    final address = server.address!;
    await server.stop();
    expect(server.address, isNull);
    await expectLater(
      request('GET', address),
      throwsA(isA<SocketException>()),
    );

    await server.start(InternetAddress.loopbackIPv4);
    expect(server.address, address);
  });

  test('tells when the phone is done', () async {
    expect((await request('POST', url('/done'))).$1, 204);
    expect((finished, reviews), (1, 0));
    expect((await request('POST', url('/review'))).$1, 204);
    expect((finished, reviews), (2, 1));
  });

  test('cleans file names', () {
    const clean = PhotoUploadServer.cleanFileName;
    expect(clean('Grüße aus Wien.jpg'), 'Grüße aus Wien.jpg');
    expect(clean('a:b*c?.jpg'), 'a_b_c_.jpg');
    expect(clean('.jpg'), 'photo.jpg');
    expect(clean('trailing. .jpg'), 'trailing.jpg');
    expect(clean('con.jpg'), 'photocon.jpg');
    expect(clean('~syncthing~a.jpg'), 'syncthing~a.jpg');
    expect(clean('${'x' * 300}.jpg'), hasLength(84));
    expect(clean('${'😀' * 300}.jpg').runes, hasLength(84));
  });

  test('only uses addresses of a home network', () {
    bool isPrivate(String address) =>
        isPrivateAddress(InternetAddress(address));
    expect(isPrivate('192.168.1.5'), isTrue);
    expect(isPrivate('10.0.5.195'), isTrue);
    expect(isPrivate('172.20.0.1'), isTrue);
    expect(isPrivate('172.32.0.1'), isFalse);
    expect(isPrivate('100.64.0.1'), isFalse);
    expect(isPrivate('8.8.8.8'), isFalse);
  });
}
