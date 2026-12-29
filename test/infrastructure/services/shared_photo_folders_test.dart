import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/infrastructure/services/json_config_service.dart';
import 'package:open_photo_frame/infrastructure/services/shared_photo_folders.dart';

class _MemoryConfig extends JsonConfigService {
  int saves = 0;

  @override
  Future<void> save() async => saves++;
}

void main() {
  const dcim = '/storage/emulated/0/DCIM';
  late Directory appFolder;
  late _MemoryConfig config;

  setUp(() {
    appFolder = Directory.systemTemp.createTempSync('app_folder');
    config = _MemoryConfig();
  });
  tearDown(() => appFolder.deleteSync(recursive: true));

  Future<void> ensure() =>
      ensurePhotoFolder(config, appFolder: appFolder, dcim: dcim);

  test('a new installation starts with DCIM', () async {
    await ensure();
    expect(config.customPhotoPath, dcim);
    expect(config.saves, 1);

    await ensure();
    expect(config.saves, 1);
  });

  test('photos in the app folder stay in the slideshow', () async {
    File('${appFolder.path}/album/a.jpg').createSync(recursive: true);
    await ensure();
    expect(config.customPhotoPath, appFolder.path);
  });

  test('the photo library of Android is replaced by DCIM', () async {
    File('${appFolder.path}/a.jpg').createSync();
    config.activeSourceType = 'device_photos';
    await ensure();
    expect(config.activeSourceType, '');
    expect(config.customPhotoPath, dcim);
  });

  test('a chosen folder is kept', () async {
    config.customPhotoPath = '/storage/emulated/0/Pictures/Bilderrahmen';
    await ensure();
    expect(config.customPhotoPath, '/storage/emulated/0/Pictures/Bilderrahmen');
    expect(config.saves, 0);
  });

  test('Nextcloud keeps downloading into the app folder', () async {
    config.activeSourceType = 'nextcloud_link';
    await ensure();
    expect(config.activeSourceType, 'nextcloud_link');
    expect(config.customPhotoPath, isNull);
    expect(config.saves, 0);
  });
}
