import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../domain/interfaces/storage_provider.dart';
import '../../infrastructure/services/home_network.dart';
import '../../infrastructure/services/native_storage_service.dart';
import '../../infrastructure/services/phone_app_receiver.dart';
import '../../infrastructure/services/photo_upload_server.dart';
import '../../infrastructure/services/shared_photo_folders.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/settings_controls.dart';

/// Closes the screen when nobody sends anything anymore, so that the upload
/// page never stays open and the slideshow continues.
const addPhotosIdleTimeout = Duration(minutes: 5);

/// Shows a QR code with which phones on the same Wi-Fi can send photos. The
/// upload page is only available while this screen is open.
///
/// Returns the paths of the photos that have arrived if the user wants to look
/// through them.
class AddPhotosScreen extends StatefulWidget {
  const AddPhotosScreen({super.key, this.findAddress = findHomeAddress});

  final Future<InternetAddress?> Function() findAddress;

  @override
  State<AddPhotosScreen> createState() => _AddPhotosScreenState();
}

class _AddPhotosScreenState extends State<AddPhotosScreen>
    with WidgetsBindingObserver {
  static const _addressCheckInterval = Duration(seconds: 10);
  static final _log = Logger('AddPhotosScreen');

  PhotoUploadServer? _server;
  Timer? _idleTimer;
  Timer? _addressTimer;
  bool _isConnecting = false;
  bool _isPaused = false;
  bool _isLoading = true;
  bool _canWrite = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restartIdleTimer();
    _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idleTimer?.cancel();
    _addressTimer?.cancel();
    _server?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _isPaused = true;
      _server?.stop();
    } else if (state == AppLifecycleState.resumed) {
      _isPaused = false;
      _connect();
    }
  }

  Future<void> _open() async {
    final folder = await context.read<StorageProvider>().getPhotoDirectory();
    final page = await rootBundle.loadString('assets/upload.html');
    final canWrite = await _ensureWritable(folder);
    if (!mounted) return;
    if (!canWrite) {
      setState(() {
        _isLoading = false;
        _canWrite = false;
      });
      return;
    }

    final phoneApp = context.read<PhoneAppReceiver?>();
    _server = PhotoUploadServer(
      folder: folder,
      page: page,
      freeSpace: () => NativeStorageService.getFreeSpace(folder.path),
      onConnect: phoneApp == null
          ? null
          : () async => phoneApp.connect(await widget.findAddress()),
      onFinished: ({required review}) {
        final paths = _server?.savedPaths ?? const {};
        _close(review: review && paths.isNotEmpty ? paths : null);
      },
    )..addListener(_onServerChanged);
    _addressTimer = Timer.periodic(_addressCheckInterval, (_) => _connect());
    await _connect();
    if (mounted) setState(() => _isLoading = false);
  }

  /// Shared folders need a permission.
  Future<bool> _ensureWritable(Directory folder) async {
    if (await _isWritable(folder)) return true;
    if (!Platform.isAndroid) return false;
    try {
      return await requestFileAccess() && await _isWritable(folder);
    } on PlatformException catch (e) {
      _log.warning('Cannot ask for access to files', e);
      return false;
    }
  }

  Future<bool> _isWritable(Directory folder) async {
    // Named like an unfinished file of Syncthing, which it does not send
    final test = File('${folder.path}/.syncthing.openphotoframe-test.tmp');
    try {
      await folder.create(recursive: true);
      await test.create();
      await test.delete();
      return true;
    } on FileSystemException catch (e) {
      _log.warning('Cannot write to ${folder.path}', e);
      return false;
    }
  }

  /// Follows the Wi-Fi: opens the page, moves it to a new address, or closes it
  /// when the connection is gone.
  Future<void> _connect() async {
    final server = _server;
    if (server == null || _isConnecting || _isPaused) return;
    _isConnecting = true;
    try {
      final address = await widget.findAddress();
      if (!mounted || _isPaused) return;
      if (address?.address == server.address?.host) return;
      address == null ? await server.stop() : await server.start(address);
      // Left the app while the page was opening
      if (_isPaused) await server.stop();
    } on SocketException catch (e) {
      _log.warning('Could not open the upload page', e);
    } finally {
      _isConnecting = false;
    }
  }

  void _onServerChanged() {
    _restartIdleTimer();
    if (mounted) setState(() {});
  }

  void _restartIdleTimer() {
    _idleTimer?.cancel();
    // A large video may take a while. The server gives up if it stalls.
    if (_server?.isReceiving ?? false) return;
    _idleTimer = Timer(addPhotosIdleTimeout, _close);
  }

  void _close({Set<String>? review}) {
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop(review);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final s = SettingsScale.factorFor(screen);
    final isWide = screen.width > screen.height;
    final code = _buildCode(isWide ? 560 * s : 480 * s, s);
    final steps = _buildSteps(s);

    return Theme(
      data: settingsTheme(),
      child: SettingsScale(
        scale: s,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(64 * s),
                child: isWide
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          code,
                          SizedBox(width: 96 * s),
                          Flexible(child: steps),
                        ],
                      )
                    : Column(
                        children: [code, SizedBox(height: 64 * s), steps],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCode(double size, double s) {
    final l10n = AppLocalizations.of(context)!;
    final address = _server?.address;
    final Widget content;
    if (address != null) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(24 * s),
            child: QrImageView(
              data: '$address',
              size: size,
              padding: EdgeInsets.all(36 * s),
              backgroundColor: Colors.white,
            ),
          ),
          SizedBox(height: 20 * s),
          FittedBox(fit: BoxFit.scaleDown, child: SettingsHint('$address')),
        ],
      );
    } else if (_isLoading) {
      content = const Center(child: CircularProgressIndicator());
    } else {
      content = Center(
        child: SettingsHint(
          _canWrite ? l10n.addPhotosNoWifi : l10n.addPhotosNotWritable,
        ),
      );
    }
    return SizedBox(
      width: size,
      height: address == null ? size : null,
      child: content,
    );
  }

  Widget _buildSteps(double s) {
    final l10n = AppLocalizations.of(context)!;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 860 * s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.addPhotosTitle,
            style: TextStyle(
              fontSize: 48 * s,
              height: 1.2,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 32 * s),
          for (final (index, text) in [
            l10n.addPhotosStepWifi,
            l10n.addPhotosStepScan,
            l10n.addPhotosStepChoose,
          ].indexed)
            _buildStep(index + 1, text, s),
          SettingsHint(l10n.addPhotosAppHint),
          SizedBox(height: 16 * s),
          // Keeps its height, so that nothing jumps when photos arrive
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: 100 * s),
            child: _buildProgress(s),
          ),
          SizedBox(height: 16 * s),
          Wrap(
            spacing: 24 * s,
            runSpacing: 16 * s,
            children: [
              if (_server case final server?
                  when server.savedCount > 0 && !server.isReceiving)
                SettingsButton(
                  label: l10n.reviewNewPhotos,
                  selected: true,
                  onPressed: () => _close(review: server.savedPaths),
                ),
              SettingsButton(label: l10n.backToSlideshow, onPressed: _close),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStep(int number, String text, double s) {
    return Padding(
      padding: EdgeInsets.only(bottom: 24 * s),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28 * s,
            backgroundColor: SettingsColors.control,
            child: Text(
              '$number',
              style: TextStyle(fontSize: 28 * s, color: SettingsColors.accent),
            ),
          ),
          SizedBox(width: 24 * s),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 30 * s, height: 1.3)),
          ),
        ],
      ),
    );
  }

  Widget _buildProgress(double s) {
    final l10n = AppLocalizations.of(context)!;
    final server = _server;
    if (server == null) return const SizedBox.shrink();
    final lines = [
      if (server.savedCount > 0) l10n.addPhotosSaved(server.savedCount),
      if (server.duplicateCount > 0)
        l10n.addPhotosDuplicates(server.duplicateCount),
    ];
    if (lines.isEmpty && !server.isReceiving) return const SizedBox.shrink();
    return Row(
      children: [
        SizedBox.square(
          dimension: 48 * s,
          child: server.isReceiving
              ? CircularProgressIndicator(strokeWidth: 5 * s)
              : Icon(
                  Icons.check_circle,
                  size: 48 * s,
                  color: SettingsColors.accent,
                ),
        ),
        SizedBox(width: 24 * s),
        Expanded(
          child: Text(
            lines.isEmpty ? l10n.addPhotosReceiving : lines.join('\n'),
            style: TextStyle(fontSize: 30 * s, height: 1.3),
          ),
        ),
      ],
    );
  }
}
