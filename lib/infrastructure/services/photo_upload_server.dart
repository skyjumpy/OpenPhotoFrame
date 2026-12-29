import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import '../../domain/models/media_type.dart';
import 'home_network.dart';

/// What happened to a file that a phone wants to send. The names are part of
/// the protocol between the upload page and [PhotoUploadServer].
enum UploadResult {
  ok(HttpStatus.ok),
  saved(HttpStatus.ok),
  duplicate(HttpStatus.ok),
  unsupported(HttpStatus.unsupportedMediaType),
  tooLarge(HttpStatus.requestEntityTooLarge),
  noSpace(HttpStatus.insufficientStorage),
  failed(HttpStatus.internalServerError);

  const UploadResult(this.status);

  final int status;
}

/// What the phone app (see the folder `phone`) can do in addition to sending
/// files. Such details are strings, as they are sent as a part of the address.
abstract interface class PhoneAppApi {
  /// What the app needs to know to show how a photo will look on the frame.
  Map<String, Object?> describeFrame();

  /// The photos that arrived last, the latest first.
  Future<List<Map<String, Object?>>> recentPhotos();

  /// A small JPEG of one of [recentPhotos], or null if it is gone.
  Future<Uint8List?> loadPreview(String id);

  /// Changes how one of [recentPhotos] is shown. Returns false if it is gone.
  bool changePhoto(String id, Map<String, String> details);

  /// Called for each file that has arrived, or that was here already.
  void onStored(String path, Map<String, String> details);

  /// Whether a file that just arrived should take the place of the same picture
  /// that is here already.
  Future<bool> isImprovement(File arrived, File existing);

  /// Called right before the file at [oldPath] is deleted for that reason.
  void onReplace(String oldPath, String newPath);
}

/// A small web page on the home network, with which a phone can send photos to
/// the frame without an app or an account.
///
/// It can only add files. There is no way to list, read or delete any. Its
/// address contains a random key, and it only runs while the frame shows that
/// address.
///
/// With [app] and without a [page] it serves the phone app instead. Then it may
/// run all the time, with a key that stays the same. The app can also see and
/// adjust the few photos that arrived last, but not delete any.
///
/// Based on the upload page by David Isaac, GPL-3.0:
/// https://github.com/davytr/OpenPhotoFrame
class PhotoUploadServer extends ChangeNotifier {
  PhotoUploadServer({
    required this.folder,
    this.page,
    String? key,
    int port = 0,
    this.isPortFixed = false,
    required this.freeSpace,
    this.onFinished,
    this.onConnect,
    this.app,
    this.maxPhotoBytes = 50 * _megabyte,
    this.maxVideoBytes = 500 * _megabyte,
    this.stallTimeout = const Duration(seconds: 60),
  })  : _key = key ?? createKey(10),
        _port = port;

  static const _megabyte = 1024 * 1024;

  /// Never filled up. Android gets into trouble without free storage.
  static const reservedBytes = 500 * _megabyte;

  /// Syncthing never sends files with this prefix to other devices, and the
  /// slideshow skips them because they are hidden.
  static const _partPrefix = '.syncthing.openphotoframe-upload-';

  // Without characters that are easily confused, as people may have to type it
  static const _keyCharacters = 'abcdefghjkmnpqrstuvwxyz23456789';

  /// Where received files go.
  final Directory folder;

  /// The HTML document to serve, or null to serve only the phone app.
  final String? page;

  /// Free bytes on the storage of [folder], or null if unknown.
  final Future<int?> Function() freeSpace;

  /// Called when someone taps "done" on the phone and nothing is being sent.
  /// With `review` they want to look through the new photos on the frame.
  final void Function({required bool review})? onFinished;

  /// Called when someone wants to use the phone app with this frame. Returns the
  /// link that tells the app how to reach it.
  final Future<Uri?> Function()? onConnect;

  /// What the phone app can do, or null if this is only for the upload page.
  final PhoneAppApi? app;

  /// Whether [start] fails if the port is taken, instead of using another one.
  final bool isPortFixed;

  final int maxPhotoBytes;
  final int maxVideoBytes;

  /// How long to wait for a phone that stopped sending in the middle of a file.
  final Duration stallTimeout;

  final _log = Logger('PhotoUploadServer');
  final String _key;
  HttpServer? _server;
  int _port;
  int _partCount = 0;
  bool _isDisposed = false;

  // Paths by file size. Other programs also add and remove files, so what was
  // found is not used for long.
  Future<Map<int, List<String>>>? _knownFiles;
  final _knownFilesAge = Stopwatch();
  static const _maxKnownFilesAge = Duration(minutes: 5);
  Future<void> _lastStored = Future.value();

  /// Files added since the server was created.
  int get savedCount => _savedPaths.length;

  /// Where these files are.
  Set<String> get savedPaths => Set.unmodifiable(_savedPaths);
  final Set<String> _savedPaths = {};

  /// Files that were already on the frame.
  int get duplicateCount => _duplicateCount;
  int _duplicateCount = 0;

  /// True while at least one phone is sending a file.
  bool get isReceiving => _receiving > 0;
  int _receiving = 0;

  /// The address of the upload page, or null while the server is stopped.
  Uri? get address {
    final server = _server;
    if (server == null) return null;
    return Uri(
      scheme: 'http',
      host: server.address.address,
      port: server.port,
      path: _key,
    );
  }

  static String createKey(int length) {
    final random = Random.secure();
    return [
      for (var i = 0; i < length; i++)
        _keyCharacters[random.nextInt(_keyCharacters.length)],
    ].join();
  }

  Future<void> start(InternetAddress address) async {
    await stop();
    await _deleteLeftovers();
    HttpServer server;
    try {
      // Pages that are already open on a phone keep working after a restart
      server = await HttpServer.bind(address, _port);
    } on SocketException {
      if (isPortFixed) rethrow;
      server = await HttpServer.bind(address, 0);
    }
    if (_isDisposed) {
      await server.close(force: true);
      return;
    }
    _port = server.port;
    _server = server;
    server.listen(
      _handle,
      onError: (Object e) => _log.warning('Upload server error', e),
    );
    _log.info('Upload page opened');
    notifyListeners();
  }

  /// Closes the page at once, also if a phone is still sending.
  Future<void> stop() async {
    final server = _server;
    if (server == null) return;
    _server = null;
    if (!_isDisposed) notifyListeners();
    await server.close(force: true);
    _log.info('Upload page closed');
  }

  @override
  void dispose() {
    _isDisposed = true;
    stop();
    super.dispose();
  }

  void _changed() {
    if (!_isDisposed) notifyListeners();
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final sender = request.connectionInfo?.remoteAddress;
      if (sender == null || !(sender.isLoopback || isPrivateAddress(sender))) {
        return await _respond(request, HttpStatus.forbidden);
      }
      final path = request.uri.pathSegments;
      final app = this.app;
      if (app != null && request.method == 'GET' && request.uri.path == '/hello') {
        return await _sayHello(request);
      }
      if (path.isEmpty || path.first != _key) {
        return await _respond(request, HttpStatus.notFound);
      }
      if (app != null && await _handleApp(app, request, path)) return;
      final route = '${request.method} ${path.skip(1).join('/')}';
      switch (route) {
        case 'GET ' when page != null:
          _changed(); // Someone is using the page
          await _sendPage(request);
        case 'POST check':
          final size = int.tryParse(request.uri.queryParameters['size'] ?? '');
          await _sendResult(request, await _check(_nameOf(request), size ?? -1));
        case 'POST files':
          await _sendResult(request, await _receive(request));
        case 'POST connect' when onConnect != null:
          await _sendJson(request, {'link': (await onConnect!())?.toString()});
        case 'POST done' || 'POST review':
          await _respond(request, HttpStatus.noContent);
          if (!isReceiving) onFinished?.call(review: path.last == 'review');
        default:
          await _respond(request, HttpStatus.notFound);
      }
    } catch (e) {
      // Usually the phone is gone, so there is nobody to answer
      _log.warning('Upload request failed', e);
      try {
        await _respond(request, HttpStatus.internalServerError);
      } catch (_) {}
    }
  }

  Future<void> _respond(HttpRequest request, int status) {
    request.response.statusCode = status;
    return request.response.close();
  }

  /// Returns false if this is not a request that only the phone app makes.
  Future<bool> _handleApp(
    PhoneAppApi app,
    HttpRequest request,
    List<String> path,
  ) async {
    switch ([request.method, ...path.skip(1)]) {
      case ['GET', 'info']:
        await _sendJson(request, app.describeFrame());
      case ['GET', 'recent']:
        await _sendJson(request, {'photos': await app.recentPhotos()});
      case ['GET', 'recent', final id]:
        final preview = await app.loadPreview(id);
        if (preview == null) {
          await _respond(request, HttpStatus.notFound);
        } else {
          request.response.headers.contentType = ContentType('image', 'jpeg');
          request.response.add(preview);
          await request.response.close();
        }
      case ['POST', 'recent', final id]:
        final isThere = app.changePhoto(id, request.uri.queryParameters);
        await _respond(
          request,
          isThere ? HttpStatus.noContent : HttpStatus.notFound,
        );
      default:
        return false;
    }
    return true;
  }

  /// Proves to the phone app that this is the frame it knows, without giving
  /// the key away. So the app can look for a frame that has a new address.
  Future<void> _sayHello(HttpRequest request) async {
    final question = request.uri.queryParameters['question'] ?? '';
    if (question.length < 16 || question.length > 64) {
      return _respond(request, HttpStatus.badRequest);
    }
    final answer = Hmac(sha256, utf8.encode(_key)).convert(utf8.encode(question));
    request.response.write('$answer');
    await request.response.close();
  }

  Future<void> _sendPage(HttpRequest request) {
    final response = request.response;
    response.headers
      ..contentType = ContentType.html
      ..set('Cache-Control', 'no-store')
      ..set('Referrer-Policy', 'no-referrer')
      ..set(
        'Content-Security-Policy',
        "default-src 'none'; style-src 'unsafe-inline'; "
            "script-src 'unsafe-inline'; connect-src 'self'",
      );
    response.write(page!);
    return response.close();
  }

  Future<void> _sendResult(HttpRequest request, UploadResult result) =>
      _sendJson(request, {'result': result.name}, status: result.status);

  Future<void> _sendJson(
    HttpRequest request,
    Map<String, Object?> content, {
    int status = HttpStatus.ok,
  }) {
    final response = request.response;
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(content));
    return response.close();
  }

  String _nameOf(HttpRequest request) =>
      cleanFileName(request.uri.queryParameters['name'] ?? '');

  /// Whether a file with this name and size would be accepted. The page asks
  /// this first, because a browser can't read an answer that comes while it is
  /// still sending.
  Future<UploadResult> _check(String name, int size) async {
    if (!isSlideshowFile(name)) return UploadResult.unsupported;
    if (size <= 0) return UploadResult.failed;
    if (size > (isVideoFile(name) ? maxVideoBytes : maxPhotoBytes)) {
      return UploadResult.tooLarge;
    }
    final free = await freeSpace();
    if (free != null && free - size < reservedBytes) return UploadResult.noSpace;
    return UploadResult.ok;
  }

  Future<UploadResult> _receive(HttpRequest request) async {
    final name = _nameOf(request);
    final size = request.contentLength;
    final part = File('${folder.path}/$_partPrefix${_partCount++}.tmp');

    _receiving++;
    _changed();
    try {
      final check = await _check(name, size);
      if (check != UploadResult.ok) return check;
      if (!await _writeTo(part, request)) return UploadResult.failed;
      if (!await _looksLikeMedia(part, name)) return UploadResult.unsupported;

      final modified = int.tryParse(
        request.uri.queryParameters['modified'] ?? '',
      );
      if (modified != null) await _setDate(part, modified);

      final result =
          await _store(part, name, size, request.uri.queryParameters);
      if (result == UploadResult.duplicate) _duplicateCount++;
      return result;
    } on FileSystemException catch (e) {
      _log.warning('Could not save an uploaded file', e);
      const noSpaceLeft = 28; // ENOSPC
      return e.osError?.errorCode == noSpaceLeft
          ? UploadResult.noSpace
          : UploadResult.failed;
    } finally {
      await _deleteIfThere(part);
      _receiving--;
      _changed();
    }
  }

  /// Returns false if the phone did not send the whole file.
  Future<bool> _writeTo(File part, HttpRequest request) async {
    final file = await part.open(mode: FileMode.write);
    try {
      var received = 0;
      // Waits for each write, so that a fast phone can't fill the memory
      await for (final chunk in request.timeout(stallTimeout)) {
        await file.writeFrom(chunk);
        received += chunk.length;
      }
      return received == request.contentLength;
    } on FileSystemException {
      rethrow;
    } catch (e) {
      _log.info('Upload was interrupted: $e');
      return false;
    } finally {
      await file.close();
    }
  }

  /// Rejects files that only have the name of a picture. Videos come in too
  /// many variants to tell.
  Future<bool> _looksLikeMedia(File file, String name) async {
    if (isVideoFile(name)) return true;
    final reader = await file.open();
    try {
      final start = await reader.read(12);
      bool has(int offset, List<int> bytes) =>
          start.length >= offset + bytes.length &&
          listEquals(start.sublist(offset, offset + bytes.length), bytes);
      return has(0, const [0xFF, 0xD8, 0xFF]) || // JPEG
          has(0, const [0x89, 0x50, 0x4E, 0x47]) || // PNG
          has(8, ascii.encode('WEBP')) ||
          has(4, ascii.encode('ftyp')); // HEIC
    } finally {
      await reader.close();
    }
  }

  Future<void> _setDate(File file, int millisecondsSinceEpoch) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (millisecondsSinceEpoch <= 0 || millisecondsSinceEpoch > now) return;
    try {
      await file.setLastModified(
        DateTime.fromMillisecondsSinceEpoch(millisecondsSinceEpoch),
      );
    } on FileSystemException catch (e) {
      // Some Android versions don't allow it on shared storage
      _log.fine('Could not set the file date', e);
    }
  }

  /// Gives a received file its final name, unless the frame already has it.
  /// Runs for one file at a time, or else two phones could add the same one.
  Future<UploadResult> _store(
    File part,
    String name,
    int size,
    Map<String, String> details,
  ) {
    final result = _lastStored.then((_) async {
      if (_knownFiles == null || _knownFilesAge.elapsed > _maxKnownFilesAge) {
        _knownFiles = _listFiles();
        _knownFilesAge
          ..reset()
          ..start();
      }
      final known = await _knownFiles!;
      final sameSize = known.putIfAbsent(size, () => []);
      String? toReplace;
      for (final path in sameSize) {
        if (!await isSamePicture(File(path), part)) continue;
        if (await app?.isImprovement(part, File(path)) ?? false) {
          toReplace = path;
          break;
        }
        app?.onStored(path, details);
        return UploadResult.duplicate;
      }
      // Not interrupted in between, so the name can't be taken by then
      final path = _freePath(name);
      part.renameSync(path);
      sameSize.add(path);
      _savedPaths.add(path);
      if (toReplace != null) {
        app?.onReplace(toReplace, path);
        sameSize.remove(toReplace);
        await _deleteIfThere(File(toReplace));
      }
      app?.onStored(path, details);
      return UploadResult.saved;
    });
    _lastStored = result.then((_) {}, onError: (_) {});
    return result;
  }

  String _freePath(String name) {
    final dot = name.lastIndexOf('.');
    final stem = name.substring(0, dot);
    final extension = name.substring(dot);
    var path = '${folder.path}/$name';
    for (var i = 2; FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound; i++) {
      path = '${folder.path}/$stem ($i)$extension';
    }
    return path;
  }

  Future<Map<int, List<String>>> _listFiles() async {
    final files = <int, List<String>>{};
    final pending = [folder];
    while (pending.isNotEmpty) {
      try {
        await for (final entity in pending.removeLast().list(followLinks: false)) {
          final name = entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
          if (name.startsWith('.')) continue;
          if (entity is Directory) {
            pending.add(entity);
          } else if (entity is File && isSlideshowFile(name)) {
            files.putIfAbsent((await entity.stat()).size, () => []).add(entity.path);
          }
        }
      } on FileSystemException catch (e) {
        _log.warning('Skipping a folder that cannot be read', e);
      }
    }
    return files;
  }

  /// Removes what is left of uploads that were cut off by a crash.
  Future<void> _deleteLeftovers() async {
    if (_receiving > 0) return;
    try {
      await for (final entity in folder.list(followLinks: false)) {
        final name = entity.uri.pathSegments.last;
        if (entity is File && name.startsWith(_partPrefix)) {
          await _deleteIfThere(entity);
        }
      }
    } on FileSystemException catch (e) {
      _log.warning('Could not look for unfinished uploads', e);
    }
  }

  Future<void> _deleteIfThere(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (e) {
      _log.warning('Could not delete ${file.path}', e);
    }
  }

  /// Turns the name a phone sends into one that is safe here and also valid on
  /// Windows, where the folder may be synchronized to.
  @visibleForTesting
  static String cleanFileName(String name) {
    var clean = name
        .replaceAll(RegExp(r'[\x00-\x1F\x7F<>:"/\\|?*]'), '_')
        .replaceFirst(RegExp(r'^[.~\s]+'), '')
        .trimRight();
    final dot = clean.lastIndexOf('.');
    // Only the extension was left, or there never was one
    if (dot < 0) return clean.isEmpty ? '' : 'photo.$clean';
    final extension = clean.substring(dot);
    var stem = clean.substring(0, dot).replaceFirst(RegExp(r'[.\s]+$'), '');
    if (stem.length > 80) stem = String.fromCharCodes(stem.runes.take(80));
    const reserved = r'^(con|prn|aux|nul|com\d|lpt\d)$';
    if (stem.isEmpty || RegExp(reserved, caseSensitive: false).hasMatch(stem)) {
      stem = 'photo$stem';
    }
    return '$stem$extension';
  }

  /// Compares two files of the same size.
  ///
  /// Phones may blank out where a picture was taken before they send it, so the
  /// beginning of a JPEG, which holds such details, does not count.
  @visibleForTesting
  static Future<bool> isSamePicture(File a, File b) async {
    const details = 128 * 1024;
    const block = 64 * 1024;
    RandomAccessFile? readerA, readerB;
    try {
      readerA = await a.open();
      readerB = await b.open();
      final size = await readerA.length();
      if (size != await readerB.length()) return false;
      final isJpeg = RegExp(r'\.jpe?g$', caseSensitive: false).hasMatch(a.path);
      if (isJpeg && size > 2 * details) {
        await readerA.setPosition(details);
        await readerB.setPosition(details);
      }
      while (true) {
        final blockA = await readerA.read(block);
        final blockB = await readerB.read(block);
        if (!listEquals(blockA, blockB)) return false;
        if (blockA.isEmpty) return true;
      }
    } on FileSystemException {
      return false; // Deleted in the meantime
    } finally {
      await readerA?.close();
      await readerB?.close();
    }
  }
}
