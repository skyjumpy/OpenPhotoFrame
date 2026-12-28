// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get settings => 'Settings';

  @override
  String get backToSlideshow => 'Back to slideshow';

  @override
  String get sectionClockAndPhotoInfo => 'Clock and photo info';

  @override
  String get sectionDevice => 'Device';

  @override
  String get sectionDeviceSummary => 'Start, updates, version';

  @override
  String durationPerPhoto(String duration) {
    return '$duration per photo';
  }

  @override
  String clockAt(String position) {
    return 'Clock $position';
  }

  @override
  String get clockOff => 'Clock off';

  @override
  String timeRange(String start, String end) {
    return '$start to $end';
  }

  @override
  String get off => 'Off';

  @override
  String get less => 'Less';

  @override
  String get more => 'More';

  @override
  String get select => 'Select';

  @override
  String get selected => 'Selected';

  @override
  String get show => 'Show';

  @override
  String get preview => 'Preview with a sample picture';

  @override
  String get positionTopLeft => 'top left';

  @override
  String get positionTopRight => 'top right';

  @override
  String get positionBottomLeft => 'bottom left';

  @override
  String get positionBottomRight => 'bottom right';

  @override
  String get autoUpdateSearch => 'Search for updates';

  @override
  String get sectionSlideshow => 'Slideshow';

  @override
  String get slideDuration => 'Time per photo';

  @override
  String get transitionDuration => 'Transition time';

  @override
  String get showNewPhotosFirst => 'Show new photos right away';

  @override
  String get showNewPhotosFirstSubtitle =>
      'Newly arrived photos come first, then the random order continues';

  @override
  String get newPhotoDuration => 'Show each new photo for';

  @override
  String get fillLandscapePhotos => 'Fill the screen with landscape photos';

  @override
  String get fillLandscapePhotosSubtitle =>
      'Cuts off the edges evenly. Hold your finger on a photo to change it for that photo only';

  @override
  String get fillScreen => 'Fill the screen';

  @override
  String get showWholePhoto => 'Show the whole photo';

  @override
  String get blurBorders => 'Blur borders';

  @override
  String get blurBordersSubtitle =>
      'Fills black borders with the blurred photo';

  @override
  String get unitMinutes => 'min';

  @override
  String get unitSeconds => 'sec';

  @override
  String get sectionClock => 'Clock';

  @override
  String get showClock => 'Show Clock';

  @override
  String get size => 'Size';

  @override
  String get position => 'Position';

  @override
  String get sectionPhotoInfo => 'Photo info';

  @override
  String get showPhotoInfo => 'Show Photo Info';

  @override
  String get showPhotoInfoSubtitle => 'Date and place';

  @override
  String get useScriptFont => 'Handwriting font';

  @override
  String get resolveLocationNames => 'Show place names';

  @override
  String get resolveLocationNamesSubtitle => 'Asks OpenStreetMap';

  @override
  String get sectionPhotoSource => 'Photo source';

  @override
  String get appFolder => 'App folder';

  @override
  String get appFolderSubtitle =>
      'Photos in the app\'s own folder, deleted when the app is uninstalled';

  @override
  String get appFolderWarning =>
      'Copy photos to this folder. They will be deleted when uninstalling the app.';

  @override
  String get devicePhotos => 'Device photos';

  @override
  String get devicePhotosSubtitle =>
      'Photos and albums from Android\'s photo library';

  @override
  String get localFolder => 'Local folder';

  @override
  String get localFolderSubtitle =>
      'Photos from a folder you choose, for example DCIM with Syncthing';

  @override
  String get nextcloud => 'Nextcloud';

  @override
  String get nextcloudSubtitle =>
      'Load photos from a Nextcloud link or WebDAV server';

  @override
  String get loading => 'Loading...';

  @override
  String get loadingAlbums => 'Loading albums...';

  @override
  String get oneAlbum => 'One album';

  @override
  String get load => 'Load';

  @override
  String get photoAlbum => 'Photo album';

  @override
  String get allPhotos => 'All photos';

  @override
  String get change => 'Change';

  @override
  String get reset => 'Reset';

  @override
  String get photoPermissionDenied => 'Photo permission denied';

  @override
  String errorLoadingAlbums(String error) {
    return 'Error loading albums: $error';
  }

  @override
  String failedToPickFolder(String error) {
    return 'Failed to pick folder: $error';
  }

  @override
  String get selectPhotoFolder => 'Select Photo Folder';

  @override
  String get nextcloudPublicShareUrl => 'Nextcloud Public Share URL';

  @override
  String get nextcloudUrlHint => 'https://cloud.example.com/s/abc123';

  @override
  String get webdavAuthPublicShare => 'Public share';

  @override
  String get webdavAuthLogin => 'WebDAV login';

  @override
  String get webdavUrlLabel => 'WebDAV URL';

  @override
  String get webdavUrlHint =>
      'https://cloud.example.com/remote.php/dav/files/user/';

  @override
  String get webdavUsername => 'Username';

  @override
  String get webdavPassword => 'Password';

  @override
  String get webdavAllowInvalidCertificate => 'Accept invalid certificate';

  @override
  String get webdavAllowInvalidCertificateWarning =>
      'Insecure: only for self-signed certificates on trusted networks.';

  @override
  String get testConnection => 'Test Connection';

  @override
  String get testing => 'Testing...';

  @override
  String get connectionSuccessful => 'Connection successful!';

  @override
  String get syncAllNextcloudFolders => 'All folders';

  @override
  String get syncAllNextcloudFoldersSubtitle =>
      'Sync images from the share root and every subfolder';

  @override
  String get syncSelectedNextcloudFolders => 'Selected folders';

  @override
  String get syncSelectedNextcloudFoldersSubtitle =>
      'Choose the folders whose direct images should be used';

  @override
  String get loadNextcloudFolders => 'Load folders';

  @override
  String get loadingNextcloudFolders => 'Loading folders...';

  @override
  String get nextcloudFolderSelectionHint =>
      'Select the share root and any subfolders you want to include.';

  @override
  String get nextcloudShareRoot => 'Share root';

  @override
  String get nextcloudShareRootSubtitle =>
      'Images directly in the shared root folder';

  @override
  String nextcloudFolderPhotoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String nextcloudFoldersLoadError(String error) {
    return 'Error loading folders: $error';
  }

  @override
  String get autoSyncInterval => 'Auto-Sync Interval';

  @override
  String get deleteOrphanedFiles => 'Delete orphaned files';

  @override
  String get deleteOrphanedFilesSubtitle =>
      'Remove local files that are no longer on server';

  @override
  String get syncNow => 'Sync Now';

  @override
  String get syncing => 'Syncing...';

  @override
  String get syncCompletedSuccessfully => 'Sync completed successfully!';

  @override
  String get syncCancelled => 'Sync cancelled.';

  @override
  String syncError(String error) {
    return 'Error: $error';
  }

  @override
  String get nextcloudErrorInvalidShareLink =>
      'The Nextcloud share link is no longer valid.';

  @override
  String get nextcloudErrorShareInaccessible =>
      'The Nextcloud share is no longer accessible.';

  @override
  String get nextcloudErrorConnectionTimeout =>
      'Connection to Nextcloud timed out.';

  @override
  String get nextcloudErrorConnectionFailed =>
      'Could not connect to Nextcloud. Check internet connection and share link.';

  @override
  String get nextcloudErrorDownloadStalled =>
      'Download timed out after 15 minutes without receiving data.';

  @override
  String get nextcloudErrorInvalidUrlEmpty => 'URL is empty.';

  @override
  String get nextcloudErrorInvalidUrlScheme =>
      'Invalid URL scheme. Use http or https.';

  @override
  String get nextcloudErrorInvalidUrlNoHost => 'Invalid URL. Host is missing.';

  @override
  String nextcloudErrorInvalidUrlFormat(String error) {
    return 'Invalid URL format: $error';
  }

  @override
  String nextcloudErrorUnknown(String error) {
    return 'Nextcloud sync failed: $error';
  }

  @override
  String get neverSynced => 'Never synced';

  @override
  String get lastSyncJustNow => 'Last sync: Just now';

  @override
  String lastSyncMinutesAgo(int minutes) {
    return 'Last sync: $minutes min ago';
  }

  @override
  String lastSyncHoursAgo(int hours) {
    return 'Last sync: $hours hours ago';
  }

  @override
  String lastSyncDate(String date) {
    return 'Last sync: $date';
  }

  @override
  String get sectionDisplaySchedule => 'Night';

  @override
  String get dayNightSchedule => 'Turn off at night';

  @override
  String get dayNightScheduleSubtitle => 'The screen goes dark at fixed times';

  @override
  String get dayStartsAt => 'Turn on at';

  @override
  String get nightStartsAt => 'Turn off at';

  @override
  String get differentNightTimeOnFridaysAndSaturdays =>
      'Other time on Friday and Saturday';

  @override
  String get differentNightTimeFridaysAndSaturdays =>
      'Turn off on Friday and Saturday at';

  @override
  String get nativeScreenOff => 'Turn the screen off completely';

  @override
  String get deviceAdminExplanation =>
      'Without the device admin permission it only turns black';

  @override
  String get grantDeviceAdmin => 'Allow';

  @override
  String get screenLockWarning =>
      'Only wakes up again if no screen lock (PIN, pattern, password) is set in Android';

  @override
  String get deviceAdminActive => 'Device Admin Active';

  @override
  String get deviceAdminUninstallWarning =>
      'To uninstall this app, you must first disable Device Admin permission in Android settings.';

  @override
  String get openDeviceAdminSettings => 'Open settings';

  @override
  String get startOnBoot => 'Start when switched on';

  @override
  String get startOnBootSubtitle =>
      'Opens the slideshow as soon as the frame has started';

  @override
  String get keepAppRunning => 'Keep app running';

  @override
  String get keepAppRunningSubtitle =>
      'Keeps Android from closing the app when memory is low';

  @override
  String get notificationPermissionRequired =>
      'Notification permission is required for Keep App Running';

  @override
  String get autoUpdateTitle => 'Automatic updates';

  @override
  String get autoUpdateSubtitle =>
      'Search GitHub for new versions regularly and offer them';

  @override
  String get autoUpdateFdroidNote =>
      'Only for installs from GitHub. If you installed via F-Droid, leave this off and update through F-Droid.';

  @override
  String get autoUpdateSilentTitle => 'Install without confirmation';

  @override
  String get autoUpdateSilentSubtitle =>
      'Device Owner detected: updates can be installed silently in the background.';

  @override
  String get autoUpdateCheckNow => 'Check now';

  @override
  String get autoUpdateUpToDate => 'You\'re up to date.';

  @override
  String get updateAvailableTitle => 'Update available';

  @override
  String updateAvailableMessage(String version) {
    return 'Version $version is available. Download and install it now?';
  }

  @override
  String get updateDownloading => 'Downloading…';

  @override
  String get updateSkip => 'Skip';

  @override
  String get updateDownloadInstall => 'Download & install';

  @override
  String versionLabel(String version) {
    return 'Version $version';
  }

  @override
  String get testVersions => 'Test versions';

  @override
  String get testVersionsSubtitle =>
      'Try out changes that are not part of the app yet';

  @override
  String get testVersionsNone => 'There are no newer test versions right now.';

  @override
  String get testVersionsExplanation =>
      'These versions may still contain bugs. The next normal version replaces them.';

  @override
  String get testVersionChoose => 'Choose';

  @override
  String get updateSearchFailed =>
      'Could not search for updates. Is the frame online?';

  @override
  String get updateRestartNote =>
      'Android may ask you once more. The slideshow starts again after the update.';

  @override
  String get updateChecking => 'Checking the download…';

  @override
  String get updateWaitingForAndroid => 'Please confirm Android\'s question.';

  @override
  String get updateInstalling =>
      'Installing. The app will restart in a moment…';

  @override
  String get updateInstallAsRoot => 'Install as root';

  @override
  String get updateRootNote =>
      'If Android\'s question doesn\'t show up or doesn\'t work, this rooted device can install the update without it.';

  @override
  String get updateTryAgain => 'Try again';

  @override
  String get updateClose => 'Close';

  @override
  String get updateProblemDownload =>
      'The download did not work. Please try again later.';

  @override
  String get updateProblemDamaged =>
      'The downloaded file is damaged and was not installed.';

  @override
  String get updateProblemWrongApp =>
      'The downloaded file is a different app and was not installed.';

  @override
  String get updateProblemWrongSignature =>
      'The downloaded file was not signed by the maker of this app and was not installed.';

  @override
  String get updateProblemNotNewer =>
      'The downloaded version is not newer than the installed one.';

  @override
  String get updateProblemCancelled =>
      'The update was not installed because Android\'s question was not confirmed.';

  @override
  String get updateProblemInstall => 'Android could not install the update.';

  @override
  String get keepAliveDialogTitle => 'Keep App Running';

  @override
  String get keepAliveWhatDoes => 'What does this do?';

  @override
  String get keepAliveWhatDoesExplanation =>
      'This feature keeps the photo frame app running continuously, even when the device is low on memory.';

  @override
  String get keepAliveWhyNeed => 'Why would I need this?';

  @override
  String get keepAliveWhyNeedExplanation =>
      'On older devices with limited RAM, Android may stop the app to free up memory. This prevents that by running the app as a foreground service.';

  @override
  String get keepAliveWhatHappens => 'What will happen?';

  @override
  String get keepAliveWhatHappensExplanation =>
      '• A small notification will appear in the status bar\n• The app will be less likely to be stopped by Android\n• On Android 13+, you\'ll need to grant notification permission';

  @override
  String get keepAliveDisableAnytime =>
      'You can disable this at any time from the settings.';

  @override
  String get cancel => 'Cancel';

  @override
  String get enable => 'Enable';

  @override
  String get about => 'About';

  @override
  String aboutSubtitle(String version) {
    return 'Open Photo Frame v$version';
  }

  @override
  String get noPhotosFound => 'No photos found';

  @override
  String get tapCenterToOpenSettings => 'Tap center of screen to open settings';

  @override
  String get screenOrientation => 'Screen orientation';

  @override
  String get screenOrientationAuto => 'Automatic';

  @override
  String get screenOrientationPortraitUp => 'Portrait';

  @override
  String get screenOrientationPortraitDown => 'Portrait turned';

  @override
  String get screenOrientationLandscapeLeft => 'Landscape';

  @override
  String get screenOrientationLandscapeRight => 'Landscape turned';

  @override
  String get deletePhoto => 'Delete photo';

  @override
  String get deletePhotoTitle => 'Delete this photo?';

  @override
  String get deletePhotoText =>
      'It is removed from this frame for good. If the folder is synchronized, for example with Syncthing, it also disappears from the other devices.';

  @override
  String get deletePhotoConfirm => 'Delete';

  @override
  String get deletePhotoFailed =>
      'The photo could not be deleted. The app may not be allowed to change files in this folder.';
}
