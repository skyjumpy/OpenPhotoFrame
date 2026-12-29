import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/config_provider.dart';
import 'package:open_photo_frame/domain/interfaces/metadata_provider.dart';
import 'package:open_photo_frame/domain/interfaces/sync_provider.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/infrastructure/services/json_config_service.dart';
import 'package:open_photo_frame/infrastructure/services/photo_service.dart';
import 'package:open_photo_frame/l10n/app_localizations.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final testPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class MemoryConfig extends JsonConfigService {
  // Skips the blur, which is slow to render in tests
  @override
  bool get blurBorders => false;

  @override
  Future<void> save() async {}
}

/// A photo that takes [loadTime] to read, like a large photo on a slow frame.
class _SlowFile extends Fake implements File {
  _SlowFile(this.path, this.loadTime);

  @override
  final String path;
  final Duration loadTime;

  @override
  Future<int> length() async => testPng.length;

  @override
  Future<Uint8List> readAsBytes() async {
    await Future<void>.delayed(loadTime);
    return testPng;
  }
}

class FakePhotoService extends ChangeNotifier implements PhotoService {
  FakePhotoService(this.loadTime);

  final Duration loadTime;
  int served = 0;

  @override
  Stream<void> get onPhotosChanged => const Stream.empty();

  @override
  bool get isShowingNewPhoto => false;

  @override
  bool get isReviewing => false;

  @override
  PhotoEntry? nextNewPhoto() => null;

  @override
  Future<void> initialize() async {}

  @override
  PhotoEntry? nextPhoto() => PhotoEntry(
    file: _SlowFile('/photo_${served++}.png', loadTime),
    date: DateTime(2026),
    sizeBytes: testPng.length,
  );

  @override
  PhotoEntry? peekNextPhoto() => null;

  @override
  bool get isSyncing => false;

  @override
  SyncStatus? get syncStatus => null;

  @override
  SyncProgress? get syncProgress => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoMetadata implements MetadataProvider {
  @override
  Future<ExifMetadata> getExifMetadata(File file) async => const ExifMetadata();
}

Widget testApp(JsonConfigService config, PhotoService photos, Widget home) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ConfigProvider>.value(value: config),
        ChangeNotifierProvider<PhotoService>.value(value: photos),
        Provider<MetadataProvider>.value(value: _NoMetadata()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );

/// Resets shared state and stands in for the platform plugins.
void setUpScreenTest() {
  // Otherwise photos loaded by an earlier test appear without any load time
  imageCache.clear();
  imageCache.clearLiveImages();
  SharedPreferences.setMockInitialValues({});
  PackageInfo.setMockInitialValues(
    appName: 'test',
    packageName: 'test',
    version: '1.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => Directory.systemTemp.path,
      );
}
