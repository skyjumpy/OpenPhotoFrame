import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import '../../domain/models/media_type.dart';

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

/// A small web page on the home network, with which a phone can send photos to
/// the frame without an app or an account.
///
/// It can only add files. There is no way to list, read, replace or delete
/// any. Its address contains a random key, and it only runs while the frame
/// shows that address.
///
/// Based on the upload page by David Isaac, GPL-3.0:
/// https://github.com/davytr/OpenPhotoFrame
class PhotoUploadServer extends ChangeNotifier {
  PhotoUploadServer({
    required this.folder,
    required this.page,
    required this.freeSpace,
    this.onFinished,
    this.maxPhotoBytes = 50 * _megabyte,
    this.maxVideoBytes = 500 * _megabyte,
    this.stallTimeout = const Duration(seconds: 60),
  });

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

  /// The HTML document to serve.
  final String page;

  /// Free bytes on the storage of [folder], or null if unknown.
  final Future<int?> Function() freeSpace;

  /// Called when someone taps "done" on the phone and nothing is being sent.
  /// With `review` they want to look through the new photos on the frame.
  final void Function({required bool review})? onFinished;

  final int maxPhotoBytes;
  final int maxVideoBytes;

  /// How long to wait for a phone that stopped sending in the middle of a file.
  final Duration stallTimeout;

  final _log = Logger('PhotoUploadServer');
  final String _key = _createKey();
  HttpServer? _server;
  int _port = 0;
  int _partCount = 0;
  bool _isDisposed = false;

  Future<Map<int, List<String>>>? _knownFiles; // Paths by file size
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

  static String _createKey() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 10; i++)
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
      final path = request.uri.pathSegments;
      if (path.isEmpty || path.first != _key) {
        return await _respond(request, HttpStatus.notFound);
      }
      final route = '${request.method} ${path.skip(1).join('/')}';
      switch (route) {
        case 'GET ':
          _changed(); // Someone is using the page
          await _sendPage(request);
        case 'POST check':
          final size = int.tryParse(request.uri.queryParameters['size'] ?? '');
          await _sendResult(request, await _check(_nameOf(request), size ?? -1));
        case 'POST files':
          await _sendResult(request, await _receive(request));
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
    response.write(page);
    return response.close();
  }

  Future<void> _sendResult(HttpRequest request, UploadResult result) {
    final response = request.response;
    response.statusCode = result.status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode({'result': result.name}));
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

      final result = await _store(part, name, size);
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
  Future<UploadResult> _store(File part, String name, int size) {
    final result = _lastStored.then((_) async {
      final known = await (_knownFiles ??= _listFiles());
      final sameSize = known.putIfAbsent(size, () => []);
      for (final path in sameSize) {
        if (await isSamePicture(File(path), part)) return UploadResult.duplicate;
      }
      // Not interrupted in between, so the name can't be taken by then
      final path = _freePath(name);
      part.renameSync(path);
      sameSize.add(path);
      _savedPaths.add(path);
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
      _log.warning('Could not delete an unfinished upload', e);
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
