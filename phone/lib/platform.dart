import 'dart:io';

import 'package:flutter/services.dart';

/// A photo or video that another app shares with this one.
class SharedFile {
  const SharedFile({
    required this.uri,
    required this.name,
    required this.modified,
  });

  final String uri;
  final String name;

  /// Milliseconds since 1970, or null if the other app does not tell.
  final int? modified;
}

/// The parts that only Android can do. See `PhoneChannel.kt`.
class Platform {
  Platform([this._channel = const MethodChannel('send_to_frame')]);

  final MethodChannel _channel;

  /// Called when photos were shared, or a link was opened, while the app was
  /// already running.
  set onNewIntent(void Function() callback) =>
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'newIntent') callback();
      });

  Future<Directory> filesFolder() async =>
      Directory((await _channel.invokeMethod<String>('filesFolder'))!);

  /// What was shared since the last call. Null if nothing was.
  Future<List<SharedFile>?> takeSharedFiles() async {
    final files = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'takeSharedFiles',
    );
    return files
        ?.map(
          (file) => SharedFile(
            uri: file['uri']! as String,
            name: file['name']! as String,
            modified: file['modified'] as int?,
          ),
        )
        .toList();
  }

  /// The link of a frame that was opened since the last call.
  Future<Uri?> takeLink() async {
    final link = await _channel.invokeMethod<String>('takeLink');
    return link == null ? null : Uri.tryParse(link);
  }

  /// Copies a shared file, with the place where it was taken if this app may
  /// see that. Returns whether the copy has one.
  Future<bool> copy(SharedFile file, String path) async =>
      (await _channel.invokeMethod<bool>('copy', {'uri': file.uri, 'path': path}))!;

  /// A JPEG of a HEIC picture, or of the first frame of a video.
  Future<Uint8List> loadStill(String path, {required bool isVideo}) async =>
      (await _channel.invokeMethod<Uint8List>('loadStill', {
        'path': path,
        'isVideo': isVideo,
        'maxSize': 1200,
      }))!;

  /// Whether Android lets this app see where photos were taken.
  Future<bool> canSeeLocations() async =>
      (await _channel.invokeMethod<bool>('canSeeLocations'))!;

  /// Asks for that, and for showing notifications.
  Future<bool> askForPermissions() async =>
      (await _channel.invokeMethod<bool>('askForPermissions'))!;

  /// Sends the outbox in the background, now or as soon as possible.
  Future<void> startSending() => _channel.invokeMethod('startSending');

  /// Only for the background: ends the work that [startSending] has started.
  Future<void> finishSending({
    required bool isSomethingLeft,
    String? notification,
  }) => _channel.invokeMethod('finishSending', {
    'isSomethingLeft': isSomethingLeft,
    'notification': notification,
  });
}

const _videoExtensions = {'mp4', 'm4v', 'mov', '3gp', 'mkv', 'webm'};
const _heicExtensions = {'heic', 'heif'};

String _extension(String name) => name.split('.').last.toLowerCase();
bool isVideo(String name) => _videoExtensions.contains(_extension(name));
bool isHeic(String name) => _heicExtensions.contains(_extension(name));
