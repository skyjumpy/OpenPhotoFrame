import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Where a frame is on the network, and the key it accepts photos with.
class FrameAddress {
  const FrameAddress(this.host, this.port);

  final String host;
  final int port;
}

/// The frame did not answer, or not as expected. It may help to try later.
class FrameUnreachable implements Exception {
  const FrameUnreachable([this.reason]);

  final Object? reason;

  @override
  String toString() => 'FrameUnreachable: $reason';
}

/// What happened to a file. The names are those of `UploadResult` in the frame
/// app.
enum SendResult {
  saved,
  duplicate,
  unsupported,
  tooLarge,
  noSpace,
  failed;

  bool get hasArrived => this == saved || this == duplicate;
}

const _connectTimeout = Duration(seconds: 3);
const _scanTimeout = Duration(milliseconds: 900);
const _answerTimeout = Duration(seconds: 20);

/// The phone may have left the Wi-Fi in the middle of a file.
const _stallTimeout = Duration(seconds: 45);

/// The frame checks the received file before it answers.
const _uploadTimeout = Duration(minutes: 2);

/// Looks for the frame that knows [key]: first where it was [last], then at all
/// addresses of the home network, because routers may give it a new one.
///
/// The key itself is only sent to a frame that has proven to know it.
Future<FrameAddress?> findFrame(
  String key,
  FrameAddress last, {
  Future<List<String>> Function() neighbours = _listNeighbours,
}) async {
  if (await _knowsKey(last, key, _connectTimeout)) return last;
  final hosts = (await neighbours()).where((host) => host != last.host).toList();
  const atOnce = 64;
  for (var start = 0; start < hosts.length; start += atOnce) {
    final group = hosts
        .sublist(start, min(start + atOnce, hosts.length))
        .map((host) => FrameAddress(host, last.port))
        .toList();
    final answers = await Future.wait([
      for (final address in group) _knowsKey(address, key, _scanTimeout),
    ]);
    final index = answers.indexOf(true);
    if (index >= 0) return group[index];
  }
  return null;
}

/// All other addresses of the networks that this phone is connected to by Wi-Fi
/// or cable.
Future<List<String>> _listNeighbours() async {
  final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
  final hosts = <String>{};
  for (final interface in interfaces) {
    if (!RegExp('^(wl|eth|en)').hasMatch(interface.name)) continue;
    for (final address in interface.addresses) {
      final [a, b, c, own] = address.rawAddress;
      final isPrivate =
          a == 10 || (a == 172 && b >= 16 && b < 32) || (a == 192 && b == 168);
      if (!isPrivate) continue;
      for (var d = 1; d < 255; d++) {
        if (d != own) hosts.add('$a.$b.$c.$d');
      }
    }
  }
  return hosts.toList();
}

Future<bool> _knowsKey(FrameAddress address, String key, Duration timeout) async {
  final random = Random.secure();
  final question = [
    for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final answer = await () async {
      final request = await client.getUrl(
        Uri(
          scheme: 'http',
          host: address.host,
          port: address.port,
          path: 'hello',
          queryParameters: {'question': question},
        ),
      );
      request.followRedirects = false;
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) return '';
      // Something else may be there that never stops sending
      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length > 100) break;
      }
      return latin1.decode(bytes);
    }().timeout(timeout + timeout);
    return answer == '${Hmac(sha256, utf8.encode(key)).convert(utf8.encode(question))}';
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}

/// A photo that is on the frame already.
class RecentPhoto {
  RecentPhoto.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['name'] as String,
      comment = json['comment'] as String? ?? '',
      fit = json['fit'] as String?,
      position = (json['position'] as num?)?.toDouble() ?? 0,
      fitAlone = json['fitAlone'] as String?,
      positionAlone = (json['positionAlone'] as num?)?.toDouble() ?? 0;

  final String id;
  final String name;
  final String comment;
  final String? fit;
  final double position;
  final String? fitAlone;
  final double positionAlone;
}

/// Talks to a frame whose address is known. All methods throw
/// [FrameUnreachable] if the frame does not answer.
class FrameClient {
  FrameClient(this.address, this.key);

  final FrameAddress address;
  final String key;
  final _http = HttpClient()
    ..connectionTimeout = _connectTimeout
    ..idleTimeout = const Duration(seconds: 5);

  void close() => _http.close(force: true);

  Uri _uri(String route, [Map<String, String>? query]) => Uri(
    scheme: 'http',
    host: address.host,
    port: address.port,
    path: '$key/$route',
    queryParameters: query,
  );

  Future<(int, Uint8List)> _request(
    String method,
    Uri uri, {
    Future<void> Function(HttpClientRequest)? writeBody,
    Duration timeout = _answerTimeout,
  }) async {
    HttpClientRequest? request;
    try {
      request = await _http.openUrl(method, uri).timeout(_connectTimeout * 2);
      if (writeBody == null) {
        request.contentLength = 0;
      } else {
        await writeBody(request);
      }
      final response = await request.close().timeout(timeout);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(timeout)) {
        bytes.add(chunk);
      }
      return (response.statusCode, bytes.takeBytes());
    } on FileSystemException {
      request?.abort();
      rethrow; // About the file on the phone, not the frame
    } on Exception catch (e) {
      request?.abort();
      throw FrameUnreachable(e);
    }
  }

  Map<String, dynamic> _decode((int, Uint8List) answer) {
    try {
      return jsonDecode(utf8.decode(answer.$2)) as Map<String, dynamic>;
    } catch (_) {
      throw FrameUnreachable('Status ${answer.$1}');
    }
  }

  Future<Map<String, dynamic>> describe() async =>
      _decode(await _request('GET', _uri('info')));

  Future<List<RecentPhoto>> recentPhotos() async {
    final photos = _decode(await _request('GET', _uri('recent')))['photos'];
    if (photos is! List) throw const FrameUnreachable('No photos in the answer');
    return [
      for (final photo in photos)
        RecentPhoto.fromJson(photo as Map<String, dynamic>),
    ];
  }

  /// A small picture, or null if the frame can't make one.
  Future<Uint8List?> loadPreview(String id) async {
    final (status, bytes) = await _request('GET', _uri('recent/$id'));
    return status == HttpStatus.ok ? bytes : null;
  }

  /// Returns false if the photo is no longer on the frame.
  Future<bool> changePhoto(String id, Map<String, String> details) async {
    final (status, _) = await _request('POST', _uri('recent/$id', details));
    if (status == HttpStatus.noContent) return true;
    if (status == HttpStatus.notFound) return false;
    throw FrameUnreachable('Status $status');
  }

  /// Sends [file] and calls [onProgress] with the bytes sent so far.
  Future<SendResult> send(
    File file, {
    required String name,
    Map<String, String> details = const {},
    void Function(int bytes)? onProgress,
  }) async {
    final size = await file.length();
    final query = {...details, 'name': name, 'size': '$size'};
    // The frame can't answer while it receives, so ask before a large file
    final check = _decode(await _request('POST', _uri('check', query)))['result'];
    if (check != 'ok') return _resultOf(check);
    final answer = await _request(
      'POST',
      _uri('files', query),
      timeout: _uploadTimeout,
      writeBody: (request) async {
        request.contentLength = size;
        var sent = 0;
        final stalled = Completer<void>();
        Timer restartTimer() => Timer(
          _stallTimeout,
          () => stalled.completeError(TimeoutException('Sending stalled')),
        );
        var timer = restartTimer();
        try {
          // addStream waits until the network has taken each part
          final sending = request.addStream(
            file.openRead().map((chunk) {
              timer.cancel();
              timer = restartTimer();
              onProgress?.call(sent += chunk.length);
              return chunk;
            }),
          );
          await Future.any([sending, stalled.future]);
        } finally {
          timer.cancel();
        }
      },
    );
    return _resultOf(_decode(answer)['result']);
  }

  SendResult _resultOf(Object? name) =>
      SendResult.values.asNameMap()[name] ?? SendResult.failed;
}
