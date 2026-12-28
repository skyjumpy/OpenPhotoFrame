import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:open_photo_frame/infrastructure/services/native_updater_service.dart';

final _apkBytes = utf8.encode('an app');
final fakeApkDigest = '${sha256.convert(_apkBytes)}';

/// A release as GitHub describes it.
Map<String, dynamic> release(
  String tag,
  String version, {
  String? name,
  bool prerelease = true,
  String repo = 'skyjumpy/OpenPhotoFrame',
}) => {
  'tag_name': tag,
  'name': name ?? tag,
  'draft': false,
  'prerelease': prerelease,
  'assets': [
    for (final type in ['arm64-v8a', 'armeabi-v7a', 'debug', 'x86_64'])
      {
        'name': 'OpenPhotoFrame-$version-$type.apk',
        'digest': 'sha256:$fakeApkDigest',
        'browser_download_url':
            'https://github.com/$repo/releases/download/$tag/'
            'OpenPhotoFrame-$version-$type.apk',
      },
  ],
};

class FakeGitHub implements HttpClientAdapter {
  List<Map<String, dynamic>> releases = [];
  List<int> apkBytes = _apkBytes;
  bool offline = false;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    if (options.path.endsWith('.apk')) {
      return ResponseBody.fromBytes(apkBytes, 200);
    }
    return ResponseBody.fromString(
      jsonEncode(releases),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ApkDetails apk({
  bool isThisApp = true,
  bool isSignedLikeThisApp = true,
  String versionName = '1.12.1-dev.23',
}) => ApkDetails(
  isThisApp: isThisApp,
  isSignedLikeThisApp: isSignedLikeThisApp,
  versionName: versionName,
);

class FakeNativeUpdater implements NativeUpdaterService {
  bool deviceOwner = false;
  bool rooted = false;
  List<String> abis = ['armeabi-v7a', 'armeabi'];
  ApkDetails? apk = const ApkDetails(
    isThisApp: true,
    isSignedLikeThisApp: true,
    versionName: '1.12.1-dev.23',
  );

  InstallResult result = const InstallResult(InstallOutcome.installed);

  /// Leaves Android's question open until it is cancelled.
  bool waitForUser = false;
  Completer<InstallResult>? _question;

  final calls = <String>[];

  @override
  bool get isSupported => true;

  @override
  Future<bool> isDeviceOwner() async => deviceOwner;

  @override
  Future<bool> hasRoot() async => rooted;

  @override
  Future<List<String>> getSupportedAbis() async => abis;

  @override
  Future<ApkDetails?> inspectApk(String path) async => apk;

  @override
  Future<InstallResult> installApk(String path) async {
    calls.add('installApk');
    if (!waitForUser) return result;
    return (_question = Completer()).future;
  }

  @override
  Future<InstallResult> installApkAsRoot(String path) async {
    calls.add('installApkAsRoot');
    return const InstallResult(InstallOutcome.installed);
  }

  @override
  Future<void> cancelInstall() async {
    calls.add('cancelInstall');
    _question?.complete(const InstallResult(InstallOutcome.cancelled));
    _question = null;
  }
}
