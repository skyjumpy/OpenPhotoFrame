import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/infrastructure/services/json_config_service.dart';
import 'package:open_photo_frame/infrastructure/services/shared_photo_folders.dart';
import 'package:permission_handler/permission_handler.dart';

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

  group('access to files', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<Permission> requested;

    void answer(Map<Permission, PermissionStatus> before,
        [Map<Permission, PermissionStatus> after = const {}]) {
      requested = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        int statusOf(int id, Map<Permission, PermissionStatus> statuses) =>
            (statuses[Permission.byValue(id)] ?? PermissionStatus.denied).index;
        if (call.method == 'checkPermissionStatus') {
          return statusOf(call.arguments as int, before);
        }
        final ids = (call.arguments as List).cast<int>();
        requested.addAll(ids.map(Permission.byValue));
        return {for (final id in ids) id: statusOf(id, {...before, ...after})};
      });
    }

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final readOnly = Directory('/proc'); // Even for root

    test('before Android 11 only the storage permission is needed', () async {
      answer({Permission.manageExternalStorage: PermissionStatus.restricted});
      expect(await isFileAccessMissing(readOnly), isFalse);
      await requestFileAccess();
      expect(requested, [Permission.storage]);
    });

    test('newer versions need access to all files', () async {
      answer({Permission.storage: PermissionStatus.granted});
      expect(await isFileAccessMissing(readOnly), isTrue);
      await requestFileAccess();
      expect(requested, [Permission.manageExternalStorage]);
    });

    test('the folder counts, not what the permission says', () async {
      answer({Permission.manageExternalStorage: PermissionStatus.granted});
      expect(await isFileAccessMissing(readOnly), isTrue);
      await requestFileAccess();
      expect(requested, isEmpty);

      answer({});
      expect(await isFileAccessMissing(appFolder), isFalse);
      expect(appFolder.listSync(), isEmpty);
    });

    test('the place of photos is asked for, but not necessary', () async {
      answer({}, {Permission.storage: PermissionStatus.granted});
      expect(await requestPhotoAccess(), isTrue);
      expect(requested, [Permission.storage, Permission.accessMediaLocation]);
    });
  });
}
