import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';

import '../../domain/interfaces/config_provider.dart';
import '../../domain/interfaces/photo_repository.dart';
import '../../domain/interfaces/storage_provider.dart';
import '../../domain/models/photo_fit.dart';
import 'exif_metadata_provider.dart';
import 'native_media_service.dart';
import 'native_storage_service.dart';
import 'photo_review.dart';
import 'photo_upload_server.dart';

/// Lets the phone app (see the folder `phone`) send photos at any time.
///
/// Nothing listens on the network until a phone was connected with the QR code
/// of the upload page. From then on phones need the key they got there.
class PhoneAppReceiver extends ChangeNotifier implements PhoneAppApi {
  PhoneAppReceiver({
    required ConfigProvider config,
    required StorageProvider storage,
    required PhotoRepository repository,
    this.port = defaultPort,
    this.screenSize = _currentScreenSize,
    this.freeSpace = NativeStorageService.getFreeSpace,
    this.loadStill = NativeMediaService.loadStill,
  })  : _config = config,
        _storage = storage,
        _repository = repository;

  /// Always the same, so that phones find the frame when its address changes.
  static const defaultPort = 8973;

  static const _retryDelay = Duration(seconds: 30);
  static const maxCommentLength = 100;
  static const recentPhotoCount = 20;
  static const _previewSize = 1000;

  final ConfigProvider _config;
  final StorageProvider _storage;
  final PhotoRepository _repository;
  final int port;
  final Size Function() screenSize;
  final Future<int?> Function(String path) freeSpace;
  final Future<Uint8List> Function(File file, int maxSize) loadStill;
  final _log = Logger('PhoneAppReceiver');
  final _metadata = ExifMetadataProvider(
    maxBytes: ExifMetadataProvider.minExifBytes,
  );

  /// Paths of the photos that phones may see and change now.
  Map<String, String> _recent = {};

  PhotoUploadServer? _server;
  String? _setup; // Key and folder that _server was started with
  Future<void> _lastUpdate = Future.value();
  Timer? _retryTimer;
  bool _isDisposed = false;

  static Size _currentScreenSize() =>
      WidgetsBinding.instance.platformDispatcher.views.first.physicalSize;

  Future<void> start() {
    _config.addListener(_update);
    return _update();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _config.removeListener(_update);
    _retryTimer?.cancel();
    _server?.dispose();
    super.dispose();
  }

  /// Starts to listen for phones, if necessary. Returns the link that connects
  /// the app on a phone with this frame, or null if that does not work now.
  Future<Uri?> connect(InternetAddress? address) async {
    if (address == null) return null;
    if (_config.phoneAppKey == null) {
      // Long, because phones may use it for years
      _config.phoneAppKey = PhotoUploadServer.createKey(26);
      await _config.save();
    }
    await _update();
    if (_server == null) return null;
    return Uri(
      scheme: 'sendtoframe',
      host: 'connect',
      queryParameters: {
        'address': address.address,
        'port': '$port',
        'key': _config.phoneAppKey,
      },
    );
  }

  /// Starts, restarts or stops the server when the settings have changed.
  Future<void> _update() => _lastUpdate = _lastUpdate.then((_) async {
        if (_isDisposed) return;
        final key = _config.phoneAppKey;
        // Photos of a server are only copied, new ones would be deleted again
        final isLocalFolder = _config.activeSourceType.isEmpty;
        final folder = key != null && isLocalFolder
            ? await _storage.getPhotoDirectory()
            : null;
        final setup = folder == null ? null : '$key ${folder.path}';
        if (_isDisposed || setup == _setup) return;

        _retryTimer?.cancel();
        await _server?.stop();
        _server?.dispose();
        _server = null;
        _setup = null;
        if (folder == null || _isDisposed) return;
        final server = _createServer(folder, key!);
        try {
          // The server itself refuses senders outside of private networks
          await server.start(InternetAddress.anyIPv4);
          if (_isDisposed) return server.dispose();
          _server = server;
          _setup = setup;
        } on SocketException catch (e) {
          _log.warning('Cannot listen for the phone app, trying again later', e);
          server.dispose();
          _retryTimer = Timer(_retryDelay, _update);
        }
      });

  PhotoUploadServer _createServer(Directory folder, String key) =>
      PhotoUploadServer(
        folder: folder,
        key: key,
        port: port,
        isPortFixed: true,
        freeSpace: () => freeSpace(folder.path),
        app: this,
      );

  @override
  Map<String, Object?> describeFrame() {
    final size = screenSize();
    return {
      'width': size.width,
      'height': size.height,
      'fillLandscape': _config.fillLandscapePhotos,
      'pairPortrait': _config.pairPortraitPhotos,
      'blurBorders': _config.blurBorders,
    };
  }

  @override
  Future<List<Map<String, Object?>>> recentPhotos() async {
    final paths = [
      for (final photo in _repository.photos)
        if (!photo.unplayable) photo.file.path,
    ];
    final arrivals = await readArrivals(paths);
    final order = List.generate(paths.length, (index) => index)
      ..sort((a, b) => arrivals[b].compareTo(arrivals[a]));
    final recent = [for (final index in order.take(recentPhotoCount)) index];
    _recent = {for (final index in recent) _idOf(paths[index]): paths[index]};
    return [
      for (final index in recent)
        _describePhoto(paths[index], arrivals[index]),
    ];
  }

  static String _idOf(String path) =>
      '${sha256.convert(utf8.encode(path))}'.substring(0, 16);

  Map<String, Object?> _describePhoto(String path, DateTime arrival) => {
        'id': _idOf(path),
        'name': path.split('/').last,
        'arrival': arrival.millisecondsSinceEpoch,
        'comment': _config.getPhotoComment(path),
        'fit': _config.getPhotoFit(path)?.name,
        'position': _config.getPhotoPosition(path),
        // Separate choices, see ConfigProvider.getPhotoFit
        'fitAlone': _config.getPhotoFit(path, isPortraitAlone: true)?.name,
        'positionAlone': _config.getPhotoPosition(path, isPortraitAlone: true),
      };

  @override
  Future<Uint8List?> loadPreview(String id) async {
    final path = _recent[id];
    if (path == null || !await File(path).exists()) return null;
    return loadStill(File(path), _previewSize);
  }

  @override
  bool changePhoto(String id, Map<String, String> details) {
    final path = _recent[id];
    if (path == null || !File(path).existsSync()) return false;
    onStored(path, details);
    return true;
  }

  @override
  void onReplace(String oldPath, String newPath) =>
      _config.copyPhotoChoices(oldPath, newPath);

  /// Stores what was chosen for a photo on the phone, in the same way as if it
  /// was chosen on the frame. What is missing in [details] stays as it is.
  @override
  void onStored(String path, Map<String, String> details) {
    final isPortraitAlone = details['portraitAlone'] == 'true';
    final fit = PhotoFit.values.asNameMap()[details['fit']];
    final position = double.tryParse(details['position'] ?? '');
    final comment = details['comment'];
    // Follows the setting of the frame again
    final isAutomatic = details['fit'] == 'auto';
    if (fit != null || isAutomatic) {
      _config.setPhotoFit(path, fit, isPortraitAlone: isPortraitAlone);
    }
    if (position != null && position.isFinite) {
      _config.setPhotoPosition(
        path,
        position.clamp(-1.0, 1.0),
        isPortraitAlone: isPortraitAlone,
      );
    }
    if (comment != null) {
      final clean = _cleanComment(comment);
      _config.setPhotoComment(path, clean.isEmpty ? null : clean);
    }
    if (fit != null || isAutomatic || position != null || comment != null) {
      _config.save();
    }
  }

  String _cleanComment(String comment) {
    final clean = comment.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.characters.take(maxCommentLength).toString();
  }

  /// Browsers remove the location before they send a photo. If the app sends
  /// the same photo again, the complete one is kept.
  @override
  Future<bool> isImprovement(File arrived, File existing) async =>
      (await _metadata.getExifMetadata(arrived)).location != null &&
      (await _metadata.getExifMetadata(existing)).location == null;
}
