import 'dart:async';
import 'dart:io';

import 'frame_client.dart';
import 'storage.dart';

/// A photo or video that is, or was, on its way to a frame.
class OutboxItem {
  OutboxItem._(this._folder, this._json);

  final Directory _folder;
  final Map<String, dynamic> _json;

  String get id => _folder.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
  String get frameId => _json['frame'] as String;
  String get name => _json['name'] as String;
  int get size => _json['size'] as int;
  int get _failures => _json['failures'] as int? ?? 0;
  Map<String, String> get _details => Map<String, String>.from(_json['details'] as Map);

  /// Null while it is waiting.
  SendResult? get result => SendResult.values.asNameMap()[_json['result']];

  File get _file => File('${_folder.path}/data');

  void _update(Map<String, Object?> changes) {
    // The user may have thrown it away
    if (!_folder.existsSync()) return;
    try {
      writeJson(File('${_folder.path}/item.json'), {..._json, ...changes});
    } on FileSystemException {
      if (_folder.existsSync()) rethrow;
    }
  }
}

/// What the sender is doing.
class SenderState {
  SenderState._(Map<String, dynamic>? json)
    : itemId = json?['item'] as String?,
      sentBytes = json?['bytes'] as int? ?? 0,
      hasNotFound = json?['notFound'] as bool? ?? false;

  /// The item being sent now.
  final String? itemId;
  final int sentBytes;

  /// True if a frame could not be reached at the last try.
  final bool hasNotFound;
}

/// Photos on their way to a frame. They are kept in files, because they are
/// sent independently of the screens of the app, and may have to wait until the
/// phone is at home again.
class Outbox {
  Outbox(Directory folder) : _folder = Directory('${folder.path}/outbox');

  final Directory _folder;

  /// A frame may be unable to save a file for a moment. After so many tries it
  /// is given up.
  static const _maxFailures = 5;

  File get _stateFile => File('${_folder.path}/state.json');

  SenderState get state => SenderState._(readJson(_stateFile));

  void _setState({String? item, int bytes = 0, bool notFound = false}) =>
      writeJson(_stateFile, {'item': item, 'bytes': bytes, 'notFound': notFound});

  /// All items, the oldest first.
  List<OutboxItem> load() {
    if (!_folder.existsSync()) return [];
    final folders =
        _folder.listSync().whereType<Directory>().where((folder) => !_isNew(folder)).toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    return [
      for (final folder in folders)
        if (readJson(File('${folder.path}/item.json')) case final json?)
          OutboxItem._(folder, json),
    ];
  }

  static const _newSuffix = '.new';
  bool _isNew(Directory folder) => folder.path.endsWith(_newSuffix);

  /// Takes over [file], which is moved.
  void add(
    File file, {
    required String frameId,
    required String name,
    required Map<String, String> details,
  }) {
    final time = DateTime.now().microsecondsSinceEpoch.toString().padLeft(17, '0');
    final path = '${_folder.path}/$time-${randomId()}';
    final folder = Directory('$path$_newSuffix')..createSync(recursive: true);
    final size = file.lengthSync();
    file.renameSync('${folder.path}/data');
    writeJson(File('${folder.path}/item.json'), {
      'frame': frameId,
      'name': name,
      'size': size,
      'details': details,
    });
    folder.renameSync(path); // Now it is complete
  }

  void remove(OutboxItem item) {
    if (item._folder.existsSync()) item._folder.deleteSync(recursive: true);
  }

  /// Forgets everything that is not waiting anymore.
  void removeFinished() => load().where((item) => item.result != null).forEach(remove);

  /// Tries again to send what the frame did not take.
  void retry(OutboxItem item) => item._update({'result': null, 'failures': 0});

  /// Sends everything that is waiting. Returns how many arrived, and whether
  /// something is left that has to be sent later.
  Future<({int arrived, bool isSomethingLeft})> sendAll(FrameStore store) async {
    var arrived = 0;
    final clients = <String, FrameClient>{};
    final notFound = <String>{};
    try {
      while (true) {
        final waiting = load().where((item) => item.result == null);
        final frames = {for (final frame in store.load()) frame.id: frame};
        // Items are thrown away together with their frame
        waiting.where((item) => !frames.containsKey(item.frameId)).forEach(remove);
        final item = waiting
            .where((item) => frames.containsKey(item.frameId))
            .where((item) => !notFound.contains(item.frameId))
            .firstOrNull;
        if (item == null) break;
        _setState(item: item.id, notFound: notFound.isNotEmpty);
        try {
          final client = clients[item.frameId] ??= await store.connect(
            frames[item.frameId]!,
          );
          if (await _send(item, client)) arrived++;
        } on FrameUnreachable {
          clients.remove(item.frameId)?.close();
          notFound.add(item.frameId);
        }
      }
    } finally {
      for (final client in clients.values) {
        client.close();
      }
      _setState(notFound: notFound.isNotEmpty);
    }
    return (arrived: arrived, isSomethingLeft: notFound.isNotEmpty);
  }

  Future<bool> _send(OutboxItem item, FrameClient client) async {
    final sinceUpdate = Stopwatch()..start();
    SendResult result;
    try {
      result = await client.send(
        item._file,
        name: item.name,
        details: item._details,
        onProgress: (bytes) {
          if (sinceUpdate.elapsedMilliseconds < 300) return;
          sinceUpdate.reset();
          _setState(item: item.id, bytes: bytes);
        },
      );
    } on FileSystemException {
      if (!item._folder.existsSync()) return false; // Thrown away meanwhile
      result = SendResult.failed;
    }
    if (result == SendResult.failed && item._failures + 1 < _maxFailures) {
      item._update({'failures': item._failures + 1});
      await Future<void>.delayed(const Duration(seconds: 1));
      return false;
    }
    item._update({'result': result.name});
    if (result.hasArrived && item._file.existsSync()) item._file.deleteSync();
    return result.hasArrived;
  }
}
