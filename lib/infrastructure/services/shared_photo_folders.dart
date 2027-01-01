import 'dart:io';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../domain/interfaces/config_provider.dart';
import '../../domain/models/media_type.dart';

final _log = Logger('SharedPhotoFolders');

/// Android only: the internal storage, followed by SD cards and USB drives.
Future<List<String>> getStorageRoots() async {
  final roots = <String>{};
  try {
    // <root>/Android/data/<app id>/files
    final appDirs = [
      await getExternalStorageDirectory(),
      ...?await getExternalStorageDirectories(),
    ];
    for (final dir in appDirs.nonNulls) {
      if (dir.path.contains('/Android/')) {
        roots.add(dir.path.split('/Android/').first);
      }
    }
  } catch (_) {
    // Keep what was found
  }
  return roots.isEmpty ? ['/storage/emulated/0'] : roots.toList();
}

/// Android only: the shared DCIM folder, e.g. /storage/emulated/0/DCIM.
Future<String> getDcimPath() async => '${(await getStorageRoots()).first}/DCIM';

/// Android only: asks for access to photos outside the app's own folder.
/// Android shows no question if the access was already granted.
Future<bool> requestPhotoAccess() async {
  // Android 12 and older. Newer versions always refuse this one.
  var isGranted = await Permission.storage.request().isGranted;
  if (!isGranted) {
    // Android 13 and newer, where the user can also allow only some photos
    final photos = await Permission.photos.request();
    isGranted = photos.isGranted || photos.isLimited;
  }
  // Android 10 and newer remove the place from photos without this one. The
  // slideshow works anyway, so the answer doesn't matter.
  if (isGranted) await Permission.accessMediaLocation.request();
  return isGranted;
}

/// Whether the app can really add and delete files in [folder].
///
/// This tries it, because the permissions don't tell: some frames refuse the
/// access although Android reports the permission as granted, or the reverse.
bool canWriteTo(Directory folder) {
  // Named like an unfinished file of Syncthing, which it does not send
  final test = File('${folder.path}/.syncthing.openphotoframe-test.tmp');
  try {
    test.createSync();
    test.deleteSync();
    return true;
  } on FileSystemException catch (e) {
    _log.warning('Cannot write to ${folder.path}', e);
    return false;
  }
}

/// Android only: whether the settings should offer [requestFileAccess] for
/// [folder]. Always false before Android 11, where Android asks for it when it
/// is needed.
Future<bool> isFileAccessMissing(Directory folder) async {
  try {
    final status = await Permission.manageExternalStorage.status;
    return !status.isRestricted && !canWriteTo(folder);
  } on MissingPluginException {
    return false; // Not on Android
  }
}

/// Android only: asks for permission to add, replace and delete files in
/// shared folders, unless it was already granted. The answer doesn't tell
/// whether it works, see [canWriteTo].
///
/// Since Android 11 this opens a page of Android's settings. Throws a
/// [PlatformException] if the device has no such page.
Future<void> requestFileAccess() async {
  final status = await Permission.manageExternalStorage.status;
  if (status.isRestricted) {
    await Permission.storage.request(); // Before Android 11
  } else if (!status.isGranted) {
    await Permission.manageExternalStorage.request();
  }
}

/// Android only: gives [config] a folder if it has no photo source.
///
/// That is the case after the installation, and for settings from versions
/// that also offered the app's own folder and Android's photo library. Photos
/// in [appFolder] stay in the slideshow, everything else starts with [dcim].
Future<void> ensurePhotoFolder(
  ConfigProvider config, {
  required Directory? appFolder,
  required String dcim,
}) async {
  final source = config.activeSourceType;
  final usedPhotoLibrary = source == 'device_photos';
  if (source.isNotEmpty && !usedPhotoLibrary) return;

  final hasFolder = config.customPhotoPath?.isNotEmpty ?? false;
  if (hasFolder && !usedPhotoLibrary) return;

  config.activeSourceType = '';
  if (!hasFolder) {
    final keepAppFolder =
        !usedPhotoLibrary && appFolder != null && await _hasPhotos(appFolder);
    config.customPhotoPath = keepAppFolder ? appFolder.path : dcim;
  }
  _log.info('Photo folder is now ${config.customPhotoPath}');
  await config.save();
}

/// Runs [ensurePhotoFolder] with the folders of this device.
Future<void> ensurePhotoFolderOnAndroid(ConfigProvider config) async {
  if (!Platform.isAndroid) return;
  try {
    final appDir = await getExternalStorageDirectory();
    await ensurePhotoFolder(
      config,
      appFolder: appDir == null ? null : Directory('${appDir.path}/photos'),
      dcim: await getDcimPath(),
    );
  } catch (e) {
    // The slideshow has to start anyway
    _log.warning('Could not choose a photo folder', e);
  }
}

Future<bool> _hasPhotos(Directory folder) async {
  try {
    return await folder
        .list(recursive: true, followLinks: false)
        .any((entity) => entity is File && isSlideshowFile(entity.path));
  } on FileSystemException {
    return false;
  }
}
