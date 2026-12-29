import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/photo_fit.dart';
import 'package:open_photo_frame/domain/models/photo_info_font.dart';
import 'package:open_photo_frame/infrastructure/services/json_config_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('json_config_service_test_');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  JsonConfigService createService() {
    return JsonConfigService(
      defaultConfigLoader: () async => json.encode({
        'slide_duration_seconds': 600,
        'transition_duration_ms': 2000,
        'blur_borders': true,
        'sync_interval_minutes': 15,
        'delete_orphaned_files': true,
        'active_source': '',
        'sources': {
          'nextcloud_link': {
            'url': '',
            'folder_sync_mode': 'all',
            'selected_folders': <String>[],
          },
        },
      }),
      documentsDirectoryProvider: () async => tempDir,
    );
  }

  Directory configDirectory() {
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      return Directory('${tempDir.path}/OpenPhotoFrame');
    }
    return tempDir;
  }

  File configFile() => File('${configDirectory().path}/config.json');
  File backupFile() => File('${configFile().path}.bak');

  test('the script font stays on after an update until another font is chosen',
      () async {
    configFile()
      ..createSync(recursive: true)
      ..writeAsStringSync(json.encode({'use_script_font_for_metadata': true}));

    var service = createService();
    await service.load();
    expect(service.photoInfoFont, PhotoInfoFont.rougeScript);
    service.photoInfoFont = PhotoInfoFont.standard;
    await service.save();

    service = createService();
    await service.load();
    expect(service.photoInfoFont, PhotoInfoFont.standard);
  });

  test('the choice for a single photo survives a restart until the photo is '
      'deleted', () async {
    final first = File('${tempDir.path}/Ausflug 1.jpg')..createSync();
    final second = File('${tempDir.path}/second.jpg')..createSync();

    var service = createService();
    await service.load();
    expect(service.fillLandscapePhotos, isFalse);
    expect(service.pairPortraitPhotos, isFalse);
    expect(service.getPhotoFit(first.path), isNull);
    service.fillLandscapePhotos = true;
    service.pairPortraitPhotos = true;
    service.setPhotoFit(first.path, PhotoFit.whole);
    service.setPhotoFit(second.path, PhotoFit.fill);
    expect(service.getPhotoPosition(first.path), 0);
    service.setPhotoPosition(first.path, -1);
    service.setPhotoPosition(second.path, 0.25);
    await service.save();

    service = createService();
    await service.load();
    expect(service.fillLandscapePhotos, isTrue);
    expect(service.pairPortraitPhotos, isTrue);
    expect(service.getPhotoFit(first.path), PhotoFit.whole);
    expect(service.getPhotoFit(second.path), PhotoFit.fill);

    expect(service.getPhotoPosition(first.path), -1);
    expect(service.getPhotoPosition(second.path), 0.25);

    first.deleteSync();
    service.setPhotoPosition(second.path, 0);
    expect(service.getPhotoPosition(first.path), 0);
    expect(service.getPhotoPosition(second.path), 0);
    service.setPhotoFit(second.path, null);
    expect(service.getPhotoFit(first.path), isNull);
    expect(service.getPhotoFit(second.path), isNull);
  });

  test('gives a photo the choices of another one', () async {
    final service = createService();
    await service.load();
    final photos = await Directory.systemTemp.createTemp('choices_test');
    addTearDown(() => photos.delete(recursive: true));
    final [from, to] = [
      for (final name in ['a', 'b'])
        (File('${photos.path}/$name.jpg')..createSync()).path,
    ];
    service
      ..setPhotoComment(from, 'Am See')
      ..setPhotoFit(from, PhotoFit.fill)
      ..setPhotoPosition(from, 0.5, isPortraitAlone: true)
      ..phoneAppKey = 'key';
    service.copyPhotoChoices(from, to);
    // All at once, as different parts of the app save independently
    await Future.wait([for (var i = 0; i < 5; i++) service.save()]);

    final loaded = createService();
    await loaded.load();
    expect(loaded.lastLoadResult.state, ConfigLoadState.clean);
    expect(loaded.getPhotoComment(to), 'Am See');
    expect(loaded.getPhotoFit(to), PhotoFit.fill);
    expect(loaded.getPhotoPosition(to), 0);
    expect(loaded.getPhotoPosition(to, isPortraitAlone: true), 0.5);
    expect(loaded.phoneAppKey, 'key');
    loaded.phoneAppKey = null;
    expect(loaded.phoneAppKey, isNull);
  });

  test('load falls back to backup when config is unreadable', () async {
    await configDirectory().create(recursive: true);
    await configFile().writeAsString('');
    await backupFile().writeAsString(json.encode({
      'sync_interval_minutes': 7,
      'active_source': 'nextcloud_link',
    }));

    final service = createService();

    await service.load();

    expect(service.lastLoadResult.state, ConfigLoadState.recoveredFromBackup);
    expect(service.syncIntervalMinutes, 7);
    expect(service.activeSourceType, 'nextcloud_link');

    final repairedConfig = json.decode(await configFile().readAsString()) as Map<String, dynamic>;
    expect(repairedConfig['sync_interval_minutes'], 7);
    expect(repairedConfig['active_source'], 'nextcloud_link');
    expect(await backupFile().readAsString(), await configFile().readAsString());
  });

  test('load falls back to defaults when config and backup are unreadable', () async {
    await configDirectory().create(recursive: true);
    await configFile().writeAsString('');
    await backupFile().writeAsString('{');

    final service = createService();

    await service.load();

    expect(service.lastLoadResult.state, ConfigLoadState.resetToDefaults);
    expect(service.syncIntervalMinutes, 15);
    expect(service.activeSourceType, '');

    final repairedConfig = json.decode(await configFile().readAsString()) as Map<String, dynamic>;
    expect(repairedConfig['sync_interval_minutes'], 15);
    expect(repairedConfig['active_source'], '');
    expect(await backupFile().readAsString(), await configFile().readAsString());
  });

  test('save updates primary and backup config atomically from memory', () async {
    final service = createService();

    await service.load();
    service.syncIntervalMinutes = 23;
    service.activeSourceType = 'nextcloud_link';

    await service.save();

    final mainConfig = await configFile().readAsString();
    final backupConfig = await backupFile().readAsString();

    expect(mainConfig, backupConfig);

    final decoded = json.decode(mainConfig) as Map<String, dynamic>;
    expect(decoded['sync_interval_minutes'], 23);
    expect(decoded['active_source'], 'nextcloud_link');
  });
}