import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/infrastructure/services/native_updater_service.dart';
import 'package:open_photo_frame/infrastructure/services/update_service.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../ui/screens/screen_test_harness.dart';
import '../../update_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late FakeGitHub github;
  late FakeNativeUpdater native;
  late MemoryConfig config;
  late UpdateService service;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('update_test');
    addTearDown(() => temp.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => temp.path,
        );
    PackageInfo.setMockInitialValues(
      appName: 'test',
      packageName: 'test',
      version: '1.12.1-dev.21',
      buildNumber: '171',
      buildSignature: '',
    );
    github = FakeGitHub();
    native = FakeNativeUpdater();
    config = MemoryConfig();
    service = UpdateService(
      configProvider: config,
      dio: Dio()..httpClientAdapter = github,
      native: native,
    );
  });

  group('search', () {
    test('finds the latest build and the test versions', () async {
      github.releases = [
        release('dev-latest', '1.12.1-dev.23'),
        release('test-pr-7', '1.12.1-dev.25', name: 'Use less memory'),
        release('test-pr-8', '1.12.1-dev.26', name: 'Portrait pairs'),
        release('test-pr-2', '1.12.1-dev.9', name: 'Old test'),
        release('some-experiment', '9.0.0'),
      ];
      final found = await service.findUpdates();
      expect(found.update!.version.name, '1.12.1-dev.23');
      expect(found.update!.isTest, isFalse);
      expect(found.update!.downloadUrl, endsWith('-armeabi-v7a.apk'));
      expect(found.tests.map((t) => t.testTitle), [
        'Portrait pairs',
        'Use less memory',
      ]);
      expect(github.requests.single.path, contains('/skyjumpy/openphotoframe/'));
    });

    test('prefers a release over the builds that led to it', () async {
      github.releases = [
        release('dev-latest', '1.12.1-dev.23'),
        release('v1.12.1', '1.12.1', prerelease: false),
      ];
      expect((await service.findUpdates()).update!.version.name, '1.12.1');
    });

    test('offers nothing that is not newer', () async {
      github.releases = [release('dev-latest', '1.12.1-dev.21')];
      expect((await service.findUpdates()).update, isNull);
    });

    test('ignores downloads from other projects', () async {
      github.releases = [
        release('v2.0.0', '2.0.0', prerelease: false, repo: 'micw/OpenPhotoFrame'),
      ];
      expect((await service.findUpdates()).update, isNull);
    });

    test('ignores releases without an APK for this device', () async {
      github.releases = [release('dev-latest', '1.12.1-dev.23')];
      native.abis = ['x86'];
      expect((await service.findUpdates()).update, isNull);
    });

    test('reports that GitHub is unreachable', () async {
      github.offline = true;
      await expectLater(service.findUpdates(), throwsA(isA<DioException>()));
    });
  });

  group('automatic search', () {
    final offered = <String>[];

    setUp(() {
      offered.clear();
      github.releases = [
        release('dev-latest', '1.12.1-dev.23'),
        release('test-pr-7', '1.12.1-dev.25'),
      ];
      service.onUpdateAvailable = (info) async =>
          offered.add(info.version.name);
    });

    test('is off by default', () async {
      await service.checkAutomatically();
      expect(github.requests, isEmpty);
    });

    test('asks, and never offers test versions', () async {
      config.autoUpdateEnabled = true;
      await service.checkAutomatically();
      expect(offered, ['1.12.1-dev.23']);
      expect(native.calls, isEmpty);
    });

    test('leaves out a skipped version', () async {
      config
        ..autoUpdateEnabled = true
        ..autoUpdateSkippedVersion = '1.12.1-dev.23';
      await service.checkAutomatically();
      expect(offered, isEmpty);
    });

    test('installs without asking only as Device Owner', () async {
      config
        ..autoUpdateEnabled = true
        ..autoUpdateSilent = true;
      native.rooted = true;
      await service.checkAutomatically();
      expect(offered, hasLength(1));

      native.deviceOwner = true;
      await service.checkAutomatically();
      expect(offered, hasLength(1));
      expect(native.calls, ['installApk']);
    });
  });

  group('installation', () {
    Future<UpdateInfo> find() async {
      github.releases = [release('dev-latest', '1.12.1-dev.23')];
      return (await service.findUpdates()).update!;
    }

    test('hands a good download to Android', () async {
      await service.downloadAndInstall(await find());
      expect(native.calls, ['installApk']);
      expect(service.problem, isNull);
      expect(service.phase, UpdatePhase.idle);
    });

    test('rejects everything but a newer version of this app', () async {
      final info = await find();
      final cases = {
        UpdateProblem.wrongApp: apk(isThisApp: false),
        UpdateProblem.wrongSignature: apk(isSignedLikeThisApp: false),
        UpdateProblem.notNewer: apk(versionName: '1.12.1-dev.21'),
        UpdateProblem.damaged: null,
      };
      for (final MapEntry(key: problem, value: details) in cases.entries) {
        native.apk = details;
        for (final asRoot in [false, true]) {
          await service.downloadAndInstall(info, asRoot: asRoot);
          expect(service.problem, problem);
        }
      }
      expect(native.calls, isEmpty);
    });

    test('rejects a download with the wrong checksum', () async {
      final info = await find();
      github.apkBytes = utf8.encode('something else');
      await service.downloadAndInstall(info);
      expect(service.problem, UpdateProblem.damaged);
      expect(native.calls, isEmpty);
    });

    test('reports a failed download', () async {
      final info = await find();
      github.offline = true;
      await service.downloadAndInstall(info);
      expect(service.problem, UpdateProblem.download);
      expect(service.phase, UpdatePhase.idle);
    });

    test('tells a refusal by the manufacturer from other failures', () async {
      final info = await find();
      for (final (message, problem) in const [
        ('Failure [io.github is not allow to install]', UpdateProblem.refused),
        ('INSTALL_FAILED_INSUFFICIENT_STORAGE', UpdateProblem.install),
        (null, UpdateProblem.install),
      ]) {
        native.result = InstallResult(InstallOutcome.failed, message);
        await service.downloadAndInstall(info);
        expect(service.problem, problem);
      }
    });

    test('root takes over while Android waits, without a new download', () async {
      final info = await find();
      native.waitForUser = true;
      final first = service.downloadAndInstall(info);
      while (service.phase != UpdatePhase.waitingForAndroid) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final requests = github.requests.length;
      await service.downloadAndInstall(info, asRoot: true);
      await first;
      expect(native.calls, ['installApk', 'cancelInstall', 'installApkAsRoot']);
      expect(github.requests, hasLength(requests));
      expect(service.problem, isNull);
      expect(service.phase, UpdatePhase.idle);
    });
  });

  test('the fake checksum matches the fake download', () {
    expect('${sha256.convert(github.apkBytes)}', fakeApkDigest);
  });
}
