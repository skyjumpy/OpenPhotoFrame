import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'frame_client.dart';

String randomId() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 8; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// Null if there is no such file, or if it is damaged.
Map<String, dynamic>? readJson(File file) {
  try {
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

/// Never leaves a half written file, also if two writers are at it.
void writeJson(File file, Map<String, Object?> content) {
  file.parent.createSync(recursive: true);
  final part = File('${file.path}.${randomId()}.tmp');
  part.writeAsStringSync(jsonEncode(content), flush: true);
  part.renameSync(file.path);
}

/// A frame that this phone was connected with.
class Frame {
  const Frame({required this.id, required this.name, required this.key});

  final String id;
  final String name;
  final String key;
}

/// Remembers the frames. What is learned while sending is in files of its own,
/// because photos are sent independently of the screens of the app.
class FrameStore {
  FrameStore(this.folder);

  final Directory folder;

  File get _list => File('${folder.path}/frames.json');
  File _state(String id) => File('${folder.path}/frame-$id.json');

  List<Frame> load() => [
    for (final frame in readJson(_list)?['frames'] as List? ?? [])
      Frame(
        id: frame['id'] as String,
        name: frame['name'] as String,
        key: frame['key'] as String,
      ),
  ];

  void _save(List<Frame> frames) => writeJson(_list, {
    'frames': [
      for (final frame in frames)
        {'id': frame.id, 'name': frame.name, 'key': frame.key},
    ],
  });

  /// Adds a frame, or puts it in the place of the one with the same id.
  void put(Frame frame) {
    final frames = load();
    final index = frames.indexWhere((other) => other.id == frame.id);
    index < 0 ? frames.add(frame) : frames[index] = frame;
    _save(frames);
  }

  void remove(Frame frame) {
    _save(load()..removeWhere((other) => other.id == frame.id));
    final state = _state(frame.id);
    if (state.existsSync()) state.deleteSync();
  }

  /// The frame that photos were sent to last.
  String? get lastUsed => readJson(File('${folder.path}/last.json'))?['id'] as String?;
  set lastUsed(String? id) => writeJson(File('${folder.path}/last.json'), {'id': id});

  FrameAddress? addressOf(Frame frame) {
    final state = readJson(_state(frame.id));
    final host = state?['host'];
    final port = state?['port'];
    return host is String && port is int ? FrameAddress(host, port) : null;
  }

  /// What the frame told about its screen, see FrameScreen.
  Map<String, dynamic> descriptionOf(Frame frame) =>
      readJson(_state(frame.id))?['description'] as Map<String, dynamic>? ?? {};

  void remember(
    Frame frame, {
    FrameAddress? address,
    Map<String, dynamic>? description,
  }) {
    final known = address ?? addressOf(frame);
    writeJson(_state(frame.id), {
      'host': known?.host,
      'port': known?.port,
      'description': description ?? descriptionOf(frame),
    });
  }

  /// Finds the frame on the network. Throws [FrameUnreachable] otherwise. The
  /// client must be closed.
  Future<FrameClient> connect(Frame frame) async {
    final last = addressOf(frame);
    if (last == null) throw const FrameUnreachable('No address');
    final address = await findFrame(frame.key, last);
    if (address == null) throw const FrameUnreachable('Not found');
    final client = FrameClient(address, frame.key);
    if (address.host != last.host) remember(frame, address: address);
    try {
      remember(frame, description: await client.describe());
    } on FrameUnreachable {
      client.close();
      rethrow;
    }
    return client;
  }
}
