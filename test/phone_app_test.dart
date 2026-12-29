import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/photo_repository.dart';
import 'package:open_photo_frame/domain/interfaces/storage_provider.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/domain/models/photo_fit.dart' as frame;
import 'package:open_photo_frame/domain/models/photo_pair.dart';
import 'package:open_photo_frame/infrastructure/services/json_config_service.dart';
import 'package:open_photo_frame/infrastructure/services/phone_app_receiver.dart';

// The phone app is a package of its own. Its parts without plugins can be used
// here, so that both sides are tested together.
import '../phone/lib/frame_client.dart';
import '../phone/lib/outbox.dart';
import '../phone/lib/photo_layout.dart' as phone;
import '../phone/lib/storage.dart';

class _Config extends JsonConfigService {
  int saves = 0;

  @override
  Future<void> save() async {
    saves++;
    notifyListeners();
  }
}

class _Storage extends Fake implements StorageProvider {
  _Storage(this.folder);

  Directory folder;

  @override
  Future<Directory> getPhotoDirectory() async => folder;
}

class _Repository extends Fake implements PhotoRepository {
  _Repository(this.storage);

  final _Storage storage;

  @override
  List<PhotoEntry> get photos => [
    for (final file in storage.folder.listSync().whereType<File>())
      PhotoEntry(file: file, date: DateTime(2026), sizeBytes: 1),
  ];
}

/// The start of a JPEG file, with a location in its EXIF data if wanted.
Uint8List jpeg({bool hasLocation = false, int size = 300000}) {
  final exif = BytesBuilder();
  void short(int value) => exif.add([value >> 8, value & 0xFF]);
  void long(int value) => exif.add([0, 0, value >> 8, value & 0xFF]);
  void entry(int tag, int type, int count, List<int> value) {
    short(tag);
    short(type);
    long(count);
    exif.add(value);
  }

  exif.add(ascii.encode('MM'));
  short(42);
  long(8);
  short(1);
  entry(0x8825, 4, 1, [0, 0, 0, 26]); // GPS directory
  long(0);
  short(4);
  entry(1, 2, 2, [0x4E, 0, 0, 0]); // N
  entry(2, 5, 3, [0, 0, 0, 80]);
  entry(3, 2, 2, [0x45, 0, 0, 0]); // E
  entry(4, 5, 3, [0, 0, 0, 104]);
  long(0);
  for (final value in [48, 12, 30, 16, 22, 15]) {
    long(value);
    long(1);
  }
  final data = exif.takeBytes();
  if (!hasLocation) data.fillRange(26, data.length, 0); // As Android does it
  final bytes = Uint8List(size)..fillRange(200, size, 7);
  bytes.setAll(0, [0xFF, 0xD8, 0xFF, 0xE1, 0, data.length + 8]);
  bytes.setAll(6, [...ascii.encode('Exif'), 0, 0, ...data]);
  bytes.setAll(12 + data.length, [0xFF, 0xDA]);
  return bytes;
}

void main() {
  late Directory temp, folder;
  late _Config config;
  late _Storage storage;
  late PhoneAppReceiver receiver;
  late FrameStore store;
  late Outbox outbox;
  late Uri link;
  late Frame target;
  late int port;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('phone_app_test');
    folder = await Directory('${temp.path}/photos').create();
    config = _Config()..customPhotoPath = folder.path;
    storage = _Storage(folder);
    final socket = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    port = socket.port;
    await socket.close();
    receiver = PhoneAppReceiver(
      config: config,
      storage: storage,
      repository: _Repository(storage),
      port: port,
      screenSize: () => const Size(1280, 800),
      freeSpace: (_) async => null,
      loadStill: (file, _) async => utf8.encode('still of ${file.path}'),
    );
    await receiver.start();
    expect(await _isOpen(port), isFalse, reason: 'closed until connected');

    link = (await receiver.connect(InternetAddress.loopbackIPv4))!;
    store = FrameStore(Directory('${temp.path}/phone'));
    outbox = Outbox(store.folder);
    target = Frame(id: 'a', name: 'Test', key: link.queryParameters['key']!);
    store
      ..put(target)
      ..remember(target, address: FrameAddress('127.0.0.1', port));
  });

  tearDown(() async {
    receiver.dispose();
    await temp.delete(recursive: true);
  });

  void add(String name, List<int> bytes, [Map<String, String> details = const {}]) {
    final file = File('${temp.path}/shared')..writeAsBytesSync(bytes);
    outbox.add(file, frameId: 'a', name: name, details: details);
  }

  List<String> photos() =>
      [for (final file in folder.listSync()) file.path.split('/').last]..sort();

  test('sends photos with their crop and comment', () async {
    add('first.jpg', jpeg(), {
      'fit': 'fill',
      'position': '-0.5',
      'comment': '  Am\n See ${'x' * 200}',
      'modified': '${DateTime(2020).millisecondsSinceEpoch}',
    });
    add('second.jpg', jpeg(size: 300001), {
      'fit': 'fill',
      'position': '1',
      'portraitAlone': 'true',
    });
    add('note.txt', [1, 2, 3]);

    final result = await outbox.sendAll(store);

    expect(result, (arrived: 2, isSomethingLeft: false));
    expect(photos(), ['first.jpg', 'second.jpg']);
    final first = '${folder.path}/first.jpg';
    expect(File(first).lastModifiedSync(), DateTime(2020));
    expect(config.getPhotoFit(first), frame.PhotoFit.fill);
    expect(config.getPhotoPosition(first), -0.5);
    expect(config.getPhotoComment(first), startsWith('Am See xxx'));
    expect(config.getPhotoComment(first), hasLength(100));
    final second = '${folder.path}/second.jpg';
    expect(config.getPhotoFit(second), isNull);
    expect(config.getPhotoPosition(second, isPortraitAlone: true), 1);
    expect([for (final item in outbox.load()) item.result], [
      SendResult.saved,
      SendResult.saved,
      SendResult.unsupported,
    ]);
    outbox.removeFinished();
    expect(outbox.load(), isEmpty);
  });

  test('keeps the location of a photo that came without it before', () async {
    add('old.jpg', jpeg());
    await outbox.sendAll(store);
    config.setPhotoPosition('${folder.path}/old.jpg', 0.25);

    add('new.jpg', jpeg(hasLocation: true));
    await outbox.sendAll(store);
    expect(photos(), ['new.jpg']);
    expect(config.getPhotoPosition('${folder.path}/new.jpg'), 0.25);

    // And never the other way round. The choice still counts.
    add('again.jpg', jpeg(), {'comment': 'Hallo'});
    await outbox.sendAll(store);
    expect(photos(), ['new.jpg']);
    expect(outbox.load().last.result, SendResult.duplicate);
    expect(config.getPhotoComment('${folder.path}/new.jpg'), 'Hallo');
  });

  test('waits while the frame is off, and finds it at a new address', () async {
    config.phoneAppKey = null;
    await config.save();
    await receiver.connect(null);
    await pumpEventQueue();
    add('photo.jpg', jpeg());
    expect(await outbox.sendAll(store), (arrived: 0, isSomethingLeft: true));
    expect(outbox.load().single.result, isNull);
    expect(outbox.state.hasNotFound, isTrue);

    config.phoneAppKey = target.key;
    await receiver.connect(InternetAddress.loopbackIPv4);
    final found = await findFrame(
      target.key,
      FrameAddress('127.0.0.77', port + 1),
      neighbours: () async => ['127.0.0.1'],
    );
    expect(found, isNull, reason: 'the port stays the same');
    expect(
      (await findFrame(
        target.key,
        FrameAddress('240.0.0.1', port), // Can't exist
        neighbours: () async => ['240.0.0.2', '127.0.0.1'],
      ))?.host,
      '127.0.0.1',
    );
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((request) => request.response..write('nonsense')..close());
    expect(
      await findFrame(
        target.key,
        FrameAddress('127.0.0.1', server.port),
        neighbours: () async => [],
      ),
      isNull,
      reason: 'something else is there',
    );
    await server.close(force: true);
    expect(await outbox.sendAll(store), (arrived: 1, isSomethingLeft: false));
  });

  test('refuses phones without the key', () async {
    final client = FrameClient(FrameAddress('127.0.0.1', port), 'wrong');
    expect(client.describe(), throwsA(isA<FrameUnreachable>()));
    expect(client.recentPhotos(), throwsA(isA<FrameUnreachable>()));
    await expectLater(
      client.send(File('${temp.path}/x')..writeAsBytesSync(jpeg()), name: 'x.jpg'),
      throwsA(isA<FrameUnreachable>()),
    );
    client.close();
    expect(photos(), isEmpty);
    expect(target.key.length, 26);
  });

  test('shows and changes only the photos that arrived last', () async {
    for (var i = 0; i < 22; i++) {
      File('${folder.path}/$i.jpg').writeAsBytesSync([i]);
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final client = await store.connect(target);
    final recent = await client.recentPhotos();
    expect(
      [for (final photo in recent) photo.name],
      [for (var i = 21; i > 1; i--) '$i.jpg'],
    );
    final path = '${folder.path}/21.jpg';
    expect(
      utf8.decode((await client.loadPreview(recent.first.id))!),
      'still of $path',
    );
    expect(await client.loadPreview('unknown'), isNull);

    expect(
      await client.changePhoto(recent.first.id, {
        'fit': 'fill',
        'position': '0.5',
        'comment': 'Schön',
      }),
      isTrue,
    );
    final changed = (await client.recentPhotos()).first;
    expect((changed.name, changed.fit, changed.position, changed.comment), (
      '21.jpg',
      'fill',
      0.5,
      'Schön',
    ));
    await client.changePhoto(changed.id, {'fit': 'auto', 'comment': ''});
    expect(config.getPhotoFit(path), isNull);
    expect(config.getPhotoPosition(path), 0.5);
    expect(config.getPhotoComment(path), isNull);

    File(path).deleteSync();
    expect(await client.changePhoto(changed.id, {'fit': 'fill'}), isFalse);
    client.close();
  });

  test('stops when all phones are disconnected, or with another source', () async {
    expect(await _isOpen(port), isTrue);
    config.activeSourceType = 'nextcloud_link';
    await config.save();
    await _waitUntil(() async => !await _isOpen(port));
    config.activeSourceType = '';
    await config.save();
    await _waitUntil(() => _isOpen(port));
    config.phoneAppKey = null;
    await config.save();
    await _waitUntil(() async => !await _isOpen(port));
  });

  test('tells the phone how it shows photos', () async {
    config
      ..fillLandscapePhotos = true
      ..pairPortraitPhotos = true;
    (await store.connect(target)).close();
    final screen = phone.FrameScreen.fromJson(store.descriptionOf(target));
    expect(screen.size, const Size(1280, 800));
    expect(screen.fillLandscape, isTrue);
    expect(screen.pairPortrait, isTrue);
  });

  test('the phone places photos by the same rules as the frame', () {
    for (final size in const [Size(1280, 800), Size(800, 1280), Size(1920, 1080)]) {
      for (final fills in [true, false]) {
        for (final pairs in [true, false]) {
          for (var ratio = 0.3; ratio < 3; ratio += 0.01) {
            final layout = phone.PhotoLayout(
              phone.FrameScreen(
                size: size,
                fillLandscape: fills,
                pairPortrait: pairs,
              ),
              aspectRatio: ratio,
              isVideo: false,
            );
            final isInPair =
                pairs && canPairOnScreen(size) && frame.isPortraitPhoto(ratio);
            final cell = isInPair ? photoPairCellSize(size) : size;
            final fit = isInPair
                ? automaticPairFit(aspectRatio: ratio, cellSize: cell)
                : frame.automaticPhotoFit(
                    aspectRatio: ratio,
                    screenSize: size,
                    fillLandscape: fills,
                  );
            expect(layout.isInPair, isInPair);
            expect(
              layout.isPortraitAlone,
              !isInPair && frame.isPortraitPhoto(ratio),
            );
            expect(layout.cell, cell);
            expect(layout.automaticFit.name, fit.name);
            expect(
              layout.hiddenHeight(phone.PhotoFit.fill) * cell.height,
              closeTo(
                frame.hiddenPhotoHeight(
                  aspectRatio: ratio,
                  area: cell,
                  fit: frame.PhotoFit.fill,
                ),
                0.001,
              ),
            );
          }
        }
      }
    }
  });
}

Future<bool> _isOpen(int port) async {
  try {
    (await Socket.connect('127.0.0.1', port)).destroy();
    return true;
  } on SocketException {
    return false;
  }
}

Future<void> _waitUntil(Future<bool> Function() condition) async {
  for (var i = 0; i < 100; i++) {
    if (await condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail('Did not happen in time');
}
