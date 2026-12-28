import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';

/// A small JSON file in the app's own folder for data the app can do without.
/// Problems are logged, never thrown.
class AppStateFile {
  AppStateFile(
    this.name, {
    Future<Directory> Function()? directory,
  }) : _directory = directory ?? getApplicationSupportDirectory;

  final String name;
  final Future<Directory> Function() _directory;
  final _log = Logger('AppStateFile');
  Future<void> _lastWrite = Future.value();

  Future<Map<String, dynamic>?> load() async {
    try {
      final file = File('${(await _directory()).path}/$name');
      if (!await file.exists()) return null;
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (e) {
      _log.warning('Could not read $name', e);
      return null;
    }
  }

  /// Replaces the content. Writes one after the other, so that a power cut or a
  /// second call never leaves a half written file.
  Future<void> save(Map<String, dynamic> content) =>
      _lastWrite = _lastWrite.then((_) async {
        try {
          final directory = await _directory();
          final temporary = File('${directory.path}/$name.tmp');
          await temporary.writeAsString(jsonEncode(content), flush: true);
          await temporary.rename('${directory.path}/$name');
        } catch (e) {
          _log.warning('Could not write $name', e);
        }
      });
}
