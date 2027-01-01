import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/interfaces/config_provider.dart';
import '../../domain/models/app_version.dart';
import 'native_updater_service.dart';

/// A version that can be downloaded from GitHub.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.downloadUrl,
    this.sha256,
    this.testTitle,
  });

  final AppVersion version;
  final String downloadUrl;

  /// Checksum of the download, if GitHub knows it.
  final String? sha256;

  /// What this version tries out, or null if it is not a test version.
  final String? testTitle;

  bool get isTest => testTitle != null;
}

/// Newer versions on GitHub.
class AvailableUpdates {
  const AvailableUpdates({this.update, this.tests = const []});

  final UpdateInfo? update;

  /// Builds of changes that are not part of the app yet, newest first.
  final List<UpdateInfo> tests;
}

enum UpdatePhase { idle, downloading, checking, waitingForAndroid, installing }

enum UpdateProblem {
  download,
  damaged,
  wrongApp,
  wrongSignature,
  notNewer,
  cancelled,
  install,

  /// The manufacturer allows no installations at all.
  refused,
}

/// Presents an update to the user. Completes when the user is done with it.
typedef UpdatePromptCallback = Future<void> Function(UpdateInfo info);

/// Self-update from the GitHub releases of this fork.
///
/// The user can search at any time. Searching by itself is opt-in, and so is
/// installing without a question, which also needs Device Owner. Test versions
/// are never offered unless the user asks for them.
class UpdateService extends ChangeNotifier with WidgetsBindingObserver {
  UpdateService({
    required ConfigProvider configProvider,
    Dio? dio,
    this.native = const NativeUpdaterService(),
  })  : _config = configProvider,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 30),
              ),
            );

  static const _repo = 'skyjumpy/openphotoframe';

  /// Release that always holds the latest build of the master branch.
  static const _latestBuildTag = 'dev-latest';

  /// Releases with a build of an open pull request, see build-apk.yml.
  static const _testTagPrefix = 'test-pr-';

  static final _apkName = RegExp(
    r'^OpenPhotoFrame-(.+)-(armeabi-v7a|arm64-v8a|x86_64)\.apk$',
  );

  /// Periodic fallback interval while the app keeps running.
  static const _checkInterval = Duration(hours: 8);

  /// Minimum gap between opportunistic checks (app start / resume) so frequent
  /// restarts or wake-ups don't hammer GitHub.
  static const _minCheckGap = Duration(hours: 4);

  final ConfigProvider _config;
  final Dio _dio;
  final NativeUpdaterService native;
  final _log = Logger('UpdateService');

  Timer? _timer;
  bool _checking = false;
  bool _prompting = false;
  int _attempt = 0;

  /// Invoked when a search by itself found an update.
  UpdatePromptCallback? onUpdateAvailable;

  UpdatePhase _phase = UpdatePhase.idle;
  UpdatePhase get phase => _phase;

  double? _downloadProgress;
  double? get downloadProgress => _downloadProgress;

  /// Why the last installation did not work.
  UpdateProblem? _problem;
  UpdateProblem? get problem => _problem;

  /// Android's own words about [problem], if there are any.
  String? _problemDetails;
  String? get problemDetails => _problemDetails;

  void start() {
    if (!native.isSupported) return;
    unawaited(_deleteOldDownload());
    _timer?.cancel();
    // 8h periodic fallback while the app stays alive.
    _timer = Timer.periodic(_checkInterval, (_) => checkAutomatically());
    // Check on every resume (e.g. the frame waking from its night schedule),
    // and once at startup.
    WidgetsBinding.instance.addObserver(this);
    unawaited(_maybeCheckOpportunistic());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_maybeCheckOpportunistic());
    }
  }

  /// A check triggered by app start or resume, throttled to at most once per
  /// [_minCheckGap] so restarts/wake-ups don't check too often.
  Future<void> _maybeCheckOpportunistic() async {
    final last = _config.autoUpdateLastCheck;
    if (last != null && DateTime.now().difference(last) < _minCheckGap) {
      return;
    }
    await checkAutomatically();
  }

  /// Searches if the user allowed it, then installs silently or prompts, as
  /// configured. Ignores test versions.
  Future<void> checkAutomatically() async {
    if (!_config.autoUpdateEnabled) return;
    if (_checking || _prompting || _phase != UpdatePhase.idle) return;
    _checking = true;
    final UpdateInfo? update;
    try {
      update = (await findUpdates()).update;
    } catch (e, st) {
      _log.warning('Update check failed', e, st);
      return;
    } finally {
      _checking = false;
    }
    if (update == null) return;
    if (_config.autoUpdateSkippedVersion == update.version.name) {
      _log.info('Update ${update.version} was skipped by user');
      return;
    }
    if (_config.autoUpdateSilent && await native.isDeviceOwner()) {
      _log.info('Silently updating to ${update.version}');
      await downloadAndInstall(update);
      return;
    }
    _prompting = true;
    try {
      await onUpdateAvailable?.call(update);
    } finally {
      _prompting = false;
    }
  }

  /// Asks GitHub for versions that are newer than this one. Throws if GitHub
  /// can't be reached.
  Future<AvailableUpdates> findUpdates() async {
    final installed = await _installedVersion();
    final response = await _dio.get<List<dynamic>>(
      'https://api.github.com/repos/$_repo/releases',
      queryParameters: {'per_page': 100},
      options: Options(
        responseType: ResponseType.json,
        headers: {'Accept': 'application/vnd.github+json'},
      ),
    );
    _config.autoUpdateLastCheck = DateTime.now();
    await _config.save();

    final abis = await native.getSupportedAbis();
    UpdateInfo? update;
    final tests = <UpdateInfo>[];
    for (final release in response.data!.whereType<Map<String, dynamic>>()) {
      if (release['draft'] == true) continue;
      final tag = '${release['tag_name']}';
      final isTest = tag.startsWith(_testTagPrefix);
      if (!isTest && release['prerelease'] == true && tag != _latestBuildTag) {
        continue;
      }
      final info = _pickApk(
        release['assets'],
        abis,
        testTitle: isTest ? '${release['name'] ?? tag}' : null,
      );
      if (info == null || !(info.version > installed)) continue;
      if (isTest) {
        tests.add(info);
      } else if (update == null || info.version > update.version) {
        update = info;
      }
    }
    tests.sort((a, b) => b.version.compareTo(a.version));
    return AvailableUpdates(update: update, tests: tests);
  }

  Future<AppVersion> _installedVersion() async {
    final name = (await PackageInfo.fromPlatform()).version;
    final version = AppVersion.tryParse(name);
    if (version == null) throw FormatException('Unknown app version', name);
    return version;
  }

  /// The APK of a release for the best matching processor type, if any.
  UpdateInfo? _pickApk(Object? assets, List<String> abis, {String? testTitle}) {
    if (assets is! List) return null;
    for (final abi in abis) {
      for (final asset in assets.whereType<Map<String, dynamic>>()) {
        final match = _apkName.firstMatch('${asset['name']}');
        if (match == null || match.group(2) != abi) continue;
        final version = AppVersion.tryParse(match.group(1)!);
        final url = '${asset['browser_download_url']}';
        if (version == null || !_isOwnDownload(url)) continue;
        final digest = '${asset['digest']}';
        return UpdateInfo(
          version: version,
          downloadUrl: url,
          sha256: digest.startsWith('sha256:') ? digest.substring(7) : null,
          testTitle: testTitle,
        );
      }
    }
    return null;
  }

  static bool _isOwnDownload(String url) => url.toLowerCase().startsWith(
    'https://github.com/$_repo/releases/download/',
  );

  /// Remembers [info] as skipped so it is not prompted again.
  Future<void> skip(UpdateInfo info) async {
    _config.autoUpdateSkippedVersion = info.version.name;
    await _config.save();
  }

  /// Forgets the problem of an earlier installation.
  void clearProblem() {
    _problem = null;
    _problemDetails = null;
  }

  /// Downloads and checks [info], then hands it to Android's installer or, if
  /// [asRoot], installs it directly. A successful update ends the app. If
  /// anything else happens, [problem] says what.
  ///
  /// With [asRoot], this may replace an installation that is still waiting for
  /// the user, because Android's question may not show up on some frames.
  Future<void> downloadAndInstall(UpdateInfo info, {bool asRoot = false}) async {
    if (_phase == UpdatePhase.waitingForAndroid && asRoot) {
      _attempt++;
      await native.cancelInstall();
    } else if (_phase != UpdatePhase.idle) {
      return;
    }
    final attempt = ++_attempt;
    clearProblem();
    _setPhase(UpdatePhase.downloading);
    UpdateProblem? problem;
    String? details;
    try {
      final apk = await _download(info);
      _setPhase(UpdatePhase.checking);
      problem = await _check(apk, info);
      if (problem == null) {
        _setPhase(
          asRoot ? UpdatePhase.installing : UpdatePhase.waitingForAndroid,
        );
        final result = asRoot
            ? await native.installApkAsRoot(apk.path)
            : await native.installApk(apk.path);
        problem = switch (result.outcome) {
          InstallOutcome.installed => null,
          InstallOutcome.cancelled => UpdateProblem.cancelled,
          InstallOutcome.failed => result.isRefusedByManufacturer
              ? UpdateProblem.refused
              : UpdateProblem.install,
        };
        details = result.message;
      }
    } catch (e, st) {
      _log.warning('Update failed', e, st);
      problem = UpdateProblem.download;
    }
    // A newer attempt has taken over
    if (attempt != _attempt) return;
    if (problem != null) _log.warning('Update failed: $problem $details');
    _problem = problem;
    _problemDetails = details;
    _setPhase(UpdatePhase.idle);
  }

  /// Gives up on Android's question, for example because it never showed up.
  Future<void> cancelWaiting() async {
    if (_phase != UpdatePhase.waitingForAndroid) return;
    _attempt++;
    _setPhase(UpdatePhase.idle);
    await native.cancelInstall();
  }

  void _setPhase(UpdatePhase phase) {
    _phase = phase;
    _downloadProgress = null;
    notifyListeners();
  }

  static Future<File> _downloadedApk() async =>
      File('${(await getTemporaryDirectory()).path}/update.apk');

  /// Frees the space of the update that was installed last.
  Future<void> _deleteOldDownload() async {
    try {
      final file = await _downloadedApk();
      if (_phase == UpdatePhase.idle && file.existsSync()) file.deleteSync();
    } catch (e) {
      _log.warning('Could not delete the old download', e);
    }
  }

  /// Returns the APK, without downloading it again after a failed install.
  Future<File> _download(UpdateInfo info) async {
    final file = await _downloadedApk();
    if (info.sha256 != null &&
        file.existsSync() &&
        await _sha256(file) == info.sha256) {
      return file;
    }
    var shownPercent = -1;
    await _dio.download(
      info.downloadUrl,
      file.path,
      onReceiveProgress: (received, total) {
        if (total <= 0) return;
        final percent = received * 100 ~/ total;
        if (percent == shownPercent) return;
        shownPercent = percent;
        _downloadProgress = received / total;
        notifyListeners();
      },
    );
    return file;
  }

  static Future<String> _sha256(File file) async =>
      '${await sha256.bind(file.openRead()).first}';

  /// Only accepts a newer version of this very app. Android checks the
  /// signature again when it installs the update.
  Future<UpdateProblem?> _check(File apk, UpdateInfo info) async {
    if (info.sha256 != null && await _sha256(apk) != info.sha256) {
      return UpdateProblem.damaged;
    }
    final details = await native.inspectApk(apk.path);
    if (details == null) return UpdateProblem.damaged;
    if (!details.isThisApp) return UpdateProblem.wrongApp;
    if (!details.isSignedLikeThisApp) return UpdateProblem.wrongSignature;
    final version = AppVersion.tryParse(details.versionName);
    if (version == null || !(version > await _installedVersion())) {
      return UpdateProblem.notNewer;
    }
    return null;
  }
}
