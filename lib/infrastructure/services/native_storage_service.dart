import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

class NativeStorageService {
  static const _channel = MethodChannel('io.github.micw.openphotoframe/storage');
  static final _log = Logger('NativeStorageService');

  /// Free bytes on the storage that holds [path], or null if unknown.
  static Future<int?> getFreeSpace(String path) async {
    try {
      return await _channel.invokeMethod<int>('getFreeSpace', {'path': path});
    } on MissingPluginException {
      return null; // Not on Android
    } on PlatformException catch (e) {
      _log.warning('Could not read the free storage', e);
      return null;
    }
  }
}
