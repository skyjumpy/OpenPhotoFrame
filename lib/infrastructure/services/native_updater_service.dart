import 'dart:io';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

/// What Android says about a downloaded APK.
class ApkDetails {
  const ApkDetails({
    required this.isThisApp,
    required this.isSignedLikeThisApp,
    required this.versionName,
  });

  final bool isThisApp;
  final bool isSignedLikeThisApp;
  final String versionName;
}

enum InstallOutcome { installed, cancelled, failed }

class InstallResult {
  const InstallResult(this.outcome, [this.message]);

  final InstallOutcome outcome;

  /// Android's own words about a failure.
  final String? message;

  /// Some photo frames, such as those by Pexar, refuse every app that the
  /// manufacturer did not install: "is not allow to install".
  bool get isRefusedByManufacturer =>
      outcome == InstallOutcome.failed &&
      RegExp('not allow(ed)? to install', caseSensitive: false)
          .hasMatch(message ?? '');
}

/// Thin wrapper around the native updater channel.
class NativeUpdaterService {
  const NativeUpdaterService();

  static const _channel = MethodChannel('io.github.micw.openphotoframe/updater');
  static final _log = Logger('NativeUpdaterService');

  bool get isSupported => Platform.isAndroid;

  /// Whether this app is the Device Owner (enables silent install).
  Future<bool> isDeviceOwner() => _ask('isDeviceOwner');

  /// Whether the device seems to be rooted. Does not ask for root access yet.
  Future<bool> hasRoot() => _ask('hasRoot');

  Future<bool> _ask(String method) async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } catch (e) {
      _log.warning('$method failed', e);
      return false;
    }
  }

  /// The device's supported ABIs, most preferred first (e.g. arm64-v8a).
  Future<List<String>> getSupportedAbis() async {
    if (!isSupported) return const [];
    try {
      final result = await _channel.invokeMethod<List<dynamic>>('getSupportedAbis');
      return result?.map((e) => '$e').toList() ?? const [];
    } catch (e) {
      _log.warning('getSupportedAbis failed', e);
      return const [];
    }
  }

  /// Reads the APK at [path], or returns null if Android can't read it.
  Future<ApkDetails?> inspectApk(String path) async {
    try {
      final details = await _channel.invokeMapMethod<String, dynamic>(
        'inspectApk',
        {'path': path},
      );
      if (details == null) return null;
      return ApkDetails(
        isThisApp: details['isThisApp'] == true,
        isSignedLikeThisApp: details['isSignedLikeThisApp'] == true,
        versionName: '${details['versionName']}',
      );
    } catch (e) {
      _log.warning('inspectApk failed', e);
      return null;
    }
  }

  /// Installs the APK at [path] with Android's installer, which asks the user
  /// unless this app is Device Owner. After a successful update Android ends
  /// the app, so this usually only returns if nothing was installed.
  Future<InstallResult> installApk(String path) => _install('installApk', path);

  /// Installs the APK at [path] as root, without Android's own question.
  Future<InstallResult> installApkAsRoot(String path) =>
      _install('installApkAsRoot', path);

  Future<InstallResult> _install(String method, String path) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        method,
        {'path': path},
      );
      return InstallResult(
        InstallOutcome.values.asNameMap()[result?['outcome']] ??
            InstallOutcome.failed,
        result?['message'] as String?,
      );
    } catch (e) {
      _log.warning('$method failed', e);
      return InstallResult(InstallOutcome.failed, '$e');
    }
  }

  /// Gives up on an installation that waits for the user.
  Future<void> cancelInstall() async {
    try {
      await _channel.invokeMethod<void>('cancelInstall');
    } catch (e) {
      _log.warning('cancelInstall failed', e);
    }
  }
}
