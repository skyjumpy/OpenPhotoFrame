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
  String get photoOrder => 'Photo order';

  @override
  String get photoOrderShuffle => 'Random';

  @override
  String get photoOrderShuffleSubtitle =>
      'Every photo comes once before any repeats, newer ones usually earlier';

  @override
  String get photoOrderDate => 'Date taken';

  @override
  String get photoOrderDateSubtitle =>
      'Without a date taken, the one in the file name counts, or else that of the file';

  @override
  String get photoOrderName => 'File name';

  @override
  String get photoOrderNameSubtitle =>
      'Numbers are in order: IMG_2 comes before IMG_10';

  @override
  String get photoOrderPlace => 'Place';

  @override
  String get photoOrderPlaceSubtitle =>
      'Photos from the same place come together, those without a place come last';

  @override
  String get photoOrderStart => 'Start with';

  @override
  String get photoOrderOldestFirst => 'Oldest';

  @override
  String get photoOrderNewestFirst => 'Newest';

  @override
  String get photoOrderAToZ => 'A to Z';

  @override
  String get photoOrderZToA => 'Z to A';

  @override
  String get showNewPhotosFirst => 'Show new photos right away';

  @override
  String get showNewPhotosFirstSubtitle =>
      'Newly arrived photos come first, then the chosen order continues';

  @override
  String get newPhotoDuration => 'Show each new photo for';

  @override
  String get fillLandscapePhotos => 'Fill the screen with landscape photos';

  @override
  String get fillLandscapePhotosSubtitle =>
      'Cuts off the edges evenly. Hold your finger on a photo to change it for that photo only';

  @override
  String get pairPortraitPhotos => 'Portrait photos in pairs';

  @override
  String get pairPortraitPhotosSubtitle =>
      'Shows two portrait photos side by side';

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
  String get font => 'Font';

  @override
  String get fontStandard => 'Standard';

  @override
  String get resolveLocationNames => 'Show place names';

  @override
  String get resolveLocationNamesSubtitle => 'Asks OpenStreetMap';

  @override
  String get sectionPhotoSource => 'Photo source';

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
  String get load => 'Load';

  @override
  String get change => 'Change';

  @override
  String get reset => 'Reset';

  @override
  String get photoPermissionDenied => 'Photo permission denied';

  @override
  String failedToPickFolder(String error) {
    return 'Failed to pick folder: $error';
  }

  @override
  String get selectPhotoFolder => 'Select Photo Folder';

  @override
  String get folderUp => 'One level up';

  @override
  String get folderUse => 'Use this folder';

  @override
  String get folderUnreadable => 'This folder can\'t be read.';

  @override
  String folderPhotoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos directly in this folder',
      one: '1 photo directly in this folder',
      zero: 'No photos directly in this folder',
    );
    return '$_temp0. Photos in its subfolders are shown too.';
  }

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

  @override
  String get reviewNewPhotos => 'Look through new photos';

  @override
  String reviewArrived(String time) {
    return 'Arrived: $time';
  }

  @override
  String get reviewSwipeSideways => 'Swipe sideways: next photo';

  @override
  String get reviewLastPhoto => 'This is the last photo';

  @override
  String get reviewSwipeUpDown => 'Swipe up or down: move the photo';

  @override
  String get reviewDone => 'Done';

  @override
  String get addPhotos => 'Add photos';

  @override
  String get addPhotosTitle => 'Send photos from a phone';

  @override
  String get addPhotosSubtitle =>
      'Scan a QR code and choose photos, without an app or an account';

  @override
  String get addPhotosShowCode => 'Show QR code';

  @override
  String get addPhotosStepWifi =>
      'Connect the phone to the same Wi-Fi as this frame.';

  @override
  String get addPhotosStepScan =>
      'Point the phone\'s camera at the code and open the link.';

  @override
  String get addPhotosStepChoose => 'Choose photos and videos on the phone.';

  @override
  String get addPhotosReceiving => 'Receiving…';

  @override
  String addPhotosSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new files have arrived',
      one: '1 new file has arrived',
    );
    return '$_temp0';
  }

  @override
  String addPhotosDuplicates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count were already here',
      one: '1 was already here',
    );
    return '$_temp0';
  }

  @override
  String get addPhotosNoWifi =>
      'The frame is not connected to Wi-Fi. The code appears here as soon as it is.';

  @override
  String get addPhotosNotWritable =>
      'The app may not save anything in the photo folder. Choose another folder in the settings, or allow the app to use the storage.';

  @override
  String get addPhotosAppHint =>
      'On Android phones it is even easier with the app “Send to frame”. The page behind the code helps to set it up.';

  @override
  String get phoneApp => 'App “Send to frame”';

  @override
  String get phoneAppSubtitle =>
      'Connected phones can send photos at any time. Disconnecting applies to all phones.';

  @override
  String get phoneAppDisconnect => 'Disconnect all';

  @override
  String get allow => 'Allow';

  @override
  String get openByItself => 'Open by itself';

  @override
  String get openByItselfSubtitle =>
      'Android blocks this so far. The slideshow needs it to open after switching on, in the morning and after updates. Android calls it “Display over other apps”.';

  @override
  String get fileAccess => 'Receive and delete photos';

  @override
  String get fileAccessSubtitle =>
      'Android only lets the app look at the photos so far. Allow access to all files.';

  @override
  String get permissionPageMissing =>
      'This device has no settings page for that. The permission can be granted from a computer with ADB, see the README on GitHub.';

  @override
  String get updateProblemRefused =>
      'The manufacturer of this device blocks the installation of apps, also as root. This update can only be installed from a computer.';

  @override
  String get fileAccessStillMissing =>
      'The app still can’t change anything in the photo folder. Restart the frame. If that doesn’t help, see the README on GitHub.';
}
