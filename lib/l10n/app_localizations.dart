import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @backToSlideshow.
  ///
  /// In en, this message translates to:
  /// **'Back to slideshow'**
  String get backToSlideshow;

  /// No description provided for @sectionClockAndPhotoInfo.
  ///
  /// In en, this message translates to:
  /// **'Clock and photo info'**
  String get sectionClockAndPhotoInfo;

  /// No description provided for @sectionDevice.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get sectionDevice;

  /// No description provided for @sectionDeviceSummary.
  ///
  /// In en, this message translates to:
  /// **'Start, updates, version'**
  String get sectionDeviceSummary;

  /// No description provided for @durationPerPhoto.
  ///
  /// In en, this message translates to:
  /// **'{duration} per photo'**
  String durationPerPhoto(String duration);

  /// No description provided for @clockAt.
  ///
  /// In en, this message translates to:
  /// **'Clock {position}'**
  String clockAt(String position);

  /// No description provided for @clockOff.
  ///
  /// In en, this message translates to:
  /// **'Clock off'**
  String get clockOff;

  /// No description provided for @timeRange.
  ///
  /// In en, this message translates to:
  /// **'{start} to {end}'**
  String timeRange(String start, String end);

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @less.
  ///
  /// In en, this message translates to:
  /// **'Less'**
  String get less;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @select.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get select;

  /// No description provided for @selected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get selected;

  /// No description provided for @show.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get show;

  /// No description provided for @preview.
  ///
  /// In en, this message translates to:
  /// **'Preview with a sample picture'**
  String get preview;

  /// No description provided for @positionTopLeft.
  ///
  /// In en, this message translates to:
  /// **'top left'**
  String get positionTopLeft;

  /// No description provided for @positionTopRight.
  ///
  /// In en, this message translates to:
  /// **'top right'**
  String get positionTopRight;

  /// No description provided for @positionBottomLeft.
  ///
  /// In en, this message translates to:
  /// **'bottom left'**
  String get positionBottomLeft;

  /// No description provided for @positionBottomRight.
  ///
  /// In en, this message translates to:
  /// **'bottom right'**
  String get positionBottomRight;

  /// No description provided for @autoUpdateSearch.
  ///
  /// In en, this message translates to:
  /// **'Search for updates'**
  String get autoUpdateSearch;

  /// No description provided for @sectionSlideshow.
  ///
  /// In en, this message translates to:
  /// **'Slideshow'**
  String get sectionSlideshow;

  /// No description provided for @slideDuration.
  ///
  /// In en, this message translates to:
  /// **'Time per photo'**
  String get slideDuration;

  /// No description provided for @transitionDuration.
  ///
  /// In en, this message translates to:
  /// **'Transition time'**
  String get transitionDuration;

  /// No description provided for @photoOrder.
  ///
  /// In en, this message translates to:
  /// **'Photo order'**
  String get photoOrder;

  /// No description provided for @photoOrderShuffle.
  ///
  /// In en, this message translates to:
  /// **'Random'**
  String get photoOrderShuffle;

  /// No description provided for @photoOrderShuffleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Every photo comes once before any repeats, newer ones usually earlier'**
  String get photoOrderShuffleSubtitle;

  /// No description provided for @photoOrderDate.
  ///
  /// In en, this message translates to:
  /// **'Date taken'**
  String get photoOrderDate;

  /// No description provided for @photoOrderDateSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Without a date taken, the one in the file name counts, or else that of the file'**
  String get photoOrderDateSubtitle;

  /// No description provided for @photoOrderName.
  ///
  /// In en, this message translates to:
  /// **'File name'**
  String get photoOrderName;

  /// No description provided for @photoOrderNameSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Numbers are in order: IMG_2 comes before IMG_10'**
  String get photoOrderNameSubtitle;

  /// No description provided for @photoOrderPlace.
  ///
  /// In en, this message translates to:
  /// **'Place'**
  String get photoOrderPlace;

  /// No description provided for @photoOrderPlaceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Photos from the same place come together, those without a place come last'**
  String get photoOrderPlaceSubtitle;

  /// No description provided for @photoOrderStart.
  ///
  /// In en, this message translates to:
  /// **'Start with'**
  String get photoOrderStart;

  /// No description provided for @photoOrderOldestFirst.
  ///
  /// In en, this message translates to:
  /// **'Oldest'**
  String get photoOrderOldestFirst;

  /// No description provided for @photoOrderNewestFirst.
  ///
  /// In en, this message translates to:
  /// **'Newest'**
  String get photoOrderNewestFirst;

  /// No description provided for @photoOrderAToZ.
  ///
  /// In en, this message translates to:
  /// **'A to Z'**
  String get photoOrderAToZ;

  /// No description provided for @photoOrderZToA.
  ///
  /// In en, this message translates to:
  /// **'Z to A'**
  String get photoOrderZToA;

  /// No description provided for @showNewPhotosFirst.
  ///
  /// In en, this message translates to:
  /// **'Show new photos right away'**
  String get showNewPhotosFirst;

  /// No description provided for @showNewPhotosFirstSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Newly arrived photos come first, then the chosen order continues'**
  String get showNewPhotosFirstSubtitle;

  /// No description provided for @newPhotoDuration.
  ///
  /// In en, this message translates to:
  /// **'Show each new photo for'**
  String get newPhotoDuration;

  /// No description provided for @fillLandscapePhotos.
  ///
  /// In en, this message translates to:
  /// **'Fill the screen with landscape photos'**
  String get fillLandscapePhotos;

  /// No description provided for @fillLandscapePhotosSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Cuts off the edges evenly. Hold your finger on a photo to change it for that photo only'**
  String get fillLandscapePhotosSubtitle;

  /// No description provided for @pairPortraitPhotos.
  ///
  /// In en, this message translates to:
  /// **'Portrait photos in pairs'**
  String get pairPortraitPhotos;

  /// No description provided for @pairPortraitPhotosSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shows two portrait photos side by side'**
  String get pairPortraitPhotosSubtitle;

  /// No description provided for @fillScreen.
  ///
  /// In en, this message translates to:
  /// **'Fill the screen'**
  String get fillScreen;

  /// No description provided for @showWholePhoto.
  ///
  /// In en, this message translates to:
  /// **'Show the whole photo'**
  String get showWholePhoto;

  /// No description provided for @blurBorders.
  ///
  /// In en, this message translates to:
  /// **'Blur borders'**
  String get blurBorders;

  /// No description provided for @blurBordersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Fills black borders with the blurred photo'**
  String get blurBordersSubtitle;

  /// No description provided for @unitMinutes.
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get unitMinutes;

  /// No description provided for @unitSeconds.
  ///
  /// In en, this message translates to:
  /// **'sec'**
  String get unitSeconds;

  /// No description provided for @sectionClock.
  ///
  /// In en, this message translates to:
  /// **'Clock'**
  String get sectionClock;

  /// No description provided for @showClock.
  ///
  /// In en, this message translates to:
  /// **'Show Clock'**
  String get showClock;

  /// No description provided for @size.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get size;

  /// No description provided for @position.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get position;

  /// No description provided for @sectionPhotoInfo.
  ///
  /// In en, this message translates to:
  /// **'Photo info'**
  String get sectionPhotoInfo;

  /// No description provided for @showPhotoInfo.
  ///
  /// In en, this message translates to:
  /// **'Show Photo Info'**
  String get showPhotoInfo;

  /// No description provided for @showPhotoInfoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Date and place'**
  String get showPhotoInfoSubtitle;

  /// No description provided for @font.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get font;

  /// No description provided for @fontStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get fontStandard;

  /// No description provided for @resolveLocationNames.
  ///
  /// In en, this message translates to:
  /// **'Show place names'**
  String get resolveLocationNames;

  /// No description provided for @resolveLocationNamesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Asks OpenStreetMap'**
  String get resolveLocationNamesSubtitle;

  /// No description provided for @sectionPhotoSource.
  ///
  /// In en, this message translates to:
  /// **'Photo source'**
  String get sectionPhotoSource;

  /// No description provided for @localFolder.
  ///
  /// In en, this message translates to:
  /// **'Local folder'**
  String get localFolder;

  /// No description provided for @localFolderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Photos from a folder you choose, for example DCIM with Syncthing'**
  String get localFolderSubtitle;

  /// No description provided for @nextcloud.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud'**
  String get nextcloud;

  /// No description provided for @nextcloudSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Load photos from a Nextcloud link or WebDAV server'**
  String get nextcloudSubtitle;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loading;

  /// No description provided for @load.
  ///
  /// In en, this message translates to:
  /// **'Load'**
  String get load;

  /// No description provided for @change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @photoPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Photo permission denied'**
  String get photoPermissionDenied;

  /// No description provided for @failedToPickFolder.
  ///
  /// In en, this message translates to:
  /// **'Failed to pick folder: {error}'**
  String failedToPickFolder(String error);

  /// No description provided for @selectPhotoFolder.
  ///
  /// In en, this message translates to:
  /// **'Select Photo Folder'**
  String get selectPhotoFolder;

  /// No description provided for @folderUp.
  ///
  /// In en, this message translates to:
  /// **'One level up'**
  String get folderUp;

  /// No description provided for @folderUse.
  ///
  /// In en, this message translates to:
  /// **'Use this folder'**
  String get folderUse;

  /// No description provided for @folderUnreadable.
  ///
  /// In en, this message translates to:
  /// **'This folder can\'t be read.'**
  String get folderUnreadable;

  /// No description provided for @folderPhotoCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No photos directly in this folder} =1{1 photo directly in this folder} other{{count} photos directly in this folder}}. Photos in its subfolders are shown too.'**
  String folderPhotoCount(int count);

  /// No description provided for @nextcloudPublicShareUrl.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud Public Share URL'**
  String get nextcloudPublicShareUrl;

  /// No description provided for @nextcloudUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://cloud.example.com/s/abc123'**
  String get nextcloudUrlHint;

  /// No description provided for @webdavAuthPublicShare.
  ///
  /// In en, this message translates to:
  /// **'Public share'**
  String get webdavAuthPublicShare;

  /// No description provided for @webdavAuthLogin.
  ///
  /// In en, this message translates to:
  /// **'WebDAV login'**
  String get webdavAuthLogin;

  /// No description provided for @webdavUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'WebDAV URL'**
  String get webdavUrlLabel;

  /// No description provided for @webdavUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://cloud.example.com/remote.php/dav/files/user/'**
  String get webdavUrlHint;

  /// No description provided for @webdavUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get webdavUsername;

  /// No description provided for @webdavPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get webdavPassword;

  /// No description provided for @webdavAllowInvalidCertificate.
  ///
  /// In en, this message translates to:
  /// **'Accept invalid certificate'**
  String get webdavAllowInvalidCertificate;

  /// No description provided for @webdavAllowInvalidCertificateWarning.
  ///
  /// In en, this message translates to:
  /// **'Insecure: only for self-signed certificates on trusted networks.'**
  String get webdavAllowInvalidCertificateWarning;

  /// No description provided for @testConnection.
  ///
  /// In en, this message translates to:
  /// **'Test Connection'**
  String get testConnection;

  /// No description provided for @testing.
  ///
  /// In en, this message translates to:
  /// **'Testing...'**
  String get testing;

  /// No description provided for @connectionSuccessful.
  ///
  /// In en, this message translates to:
  /// **'Connection successful!'**
  String get connectionSuccessful;

  /// No description provided for @syncAllNextcloudFolders.
  ///
  /// In en, this message translates to:
  /// **'All folders'**
  String get syncAllNextcloudFolders;

  /// No description provided for @syncAllNextcloudFoldersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sync images from the share root and every subfolder'**
  String get syncAllNextcloudFoldersSubtitle;

  /// No description provided for @syncSelectedNextcloudFolders.
  ///
  /// In en, this message translates to:
  /// **'Selected folders'**
  String get syncSelectedNextcloudFolders;

  /// No description provided for @syncSelectedNextcloudFoldersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose the folders whose direct images should be used'**
  String get syncSelectedNextcloudFoldersSubtitle;

  /// No description provided for @loadNextcloudFolders.
  ///
  /// In en, this message translates to:
  /// **'Load folders'**
  String get loadNextcloudFolders;

  /// No description provided for @loadingNextcloudFolders.
  ///
  /// In en, this message translates to:
  /// **'Loading folders...'**
  String get loadingNextcloudFolders;

  /// No description provided for @nextcloudFolderSelectionHint.
  ///
  /// In en, this message translates to:
  /// **'Select the share root and any subfolders you want to include.'**
  String get nextcloudFolderSelectionHint;

  /// No description provided for @nextcloudShareRoot.
  ///
  /// In en, this message translates to:
  /// **'Share root'**
  String get nextcloudShareRoot;

  /// No description provided for @nextcloudShareRootSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Images directly in the shared root folder'**
  String get nextcloudShareRootSubtitle;

  /// No description provided for @nextcloudFolderPhotoCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo} other{{count} photos}}'**
  String nextcloudFolderPhotoCount(int count);

  /// No description provided for @nextcloudFoldersLoadError.
  ///
  /// In en, this message translates to:
  /// **'Error loading folders: {error}'**
  String nextcloudFoldersLoadError(String error);

  /// No description provided for @autoSyncInterval.
  ///
  /// In en, this message translates to:
  /// **'Auto-Sync Interval'**
  String get autoSyncInterval;

  /// No description provided for @deleteOrphanedFiles.
  ///
  /// In en, this message translates to:
  /// **'Delete orphaned files'**
  String get deleteOrphanedFiles;

  /// No description provided for @deleteOrphanedFilesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Remove local files that are no longer on server'**
  String get deleteOrphanedFilesSubtitle;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync Now'**
  String get syncNow;

  /// No description provided for @syncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing...'**
  String get syncing;

  /// No description provided for @syncCompletedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Sync completed successfully!'**
  String get syncCompletedSuccessfully;

  /// No description provided for @syncCancelled.
  ///
  /// In en, this message translates to:
  /// **'Sync cancelled.'**
  String get syncCancelled;

  /// No description provided for @syncError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String syncError(String error);

  /// No description provided for @nextcloudErrorInvalidShareLink.
  ///
  /// In en, this message translates to:
  /// **'The Nextcloud share link is no longer valid.'**
  String get nextcloudErrorInvalidShareLink;

  /// No description provided for @nextcloudErrorShareInaccessible.
  ///
  /// In en, this message translates to:
  /// **'The Nextcloud share is no longer accessible.'**
  String get nextcloudErrorShareInaccessible;

  /// No description provided for @nextcloudErrorConnectionTimeout.
  ///
  /// In en, this message translates to:
  /// **'Connection to Nextcloud timed out.'**
  String get nextcloudErrorConnectionTimeout;

  /// No description provided for @nextcloudErrorConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to Nextcloud. Check internet connection and share link.'**
  String get nextcloudErrorConnectionFailed;

  /// No description provided for @nextcloudErrorDownloadStalled.
  ///
  /// In en, this message translates to:
  /// **'Download timed out after 15 minutes without receiving data.'**
  String get nextcloudErrorDownloadStalled;

  /// No description provided for @nextcloudErrorInvalidUrlEmpty.
  ///
  /// In en, this message translates to:
  /// **'URL is empty.'**
  String get nextcloudErrorInvalidUrlEmpty;

  /// No description provided for @nextcloudErrorInvalidUrlScheme.
  ///
  /// In en, this message translates to:
  /// **'Invalid URL scheme. Use http or https.'**
  String get nextcloudErrorInvalidUrlScheme;

  /// No description provided for @nextcloudErrorInvalidUrlNoHost.
  ///
  /// In en, this message translates to:
  /// **'Invalid URL. Host is missing.'**
  String get nextcloudErrorInvalidUrlNoHost;

  /// No description provided for @nextcloudErrorInvalidUrlFormat.
  ///
  /// In en, this message translates to:
  /// **'Invalid URL format: {error}'**
  String nextcloudErrorInvalidUrlFormat(String error);

  /// No description provided for @nextcloudErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud sync failed: {error}'**
  String nextcloudErrorUnknown(String error);

  /// No description provided for @neverSynced.
  ///
  /// In en, this message translates to:
  /// **'Never synced'**
  String get neverSynced;

  /// No description provided for @lastSyncJustNow.
  ///
  /// In en, this message translates to:
  /// **'Last sync: Just now'**
  String get lastSyncJustNow;

  /// No description provided for @lastSyncMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'Last sync: {minutes} min ago'**
  String lastSyncMinutesAgo(int minutes);

  /// No description provided for @lastSyncHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'Last sync: {hours} hours ago'**
  String lastSyncHoursAgo(int hours);

  /// No description provided for @lastSyncDate.
  ///
  /// In en, this message translates to:
  /// **'Last sync: {date}'**
  String lastSyncDate(String date);

  /// No description provided for @sectionDisplaySchedule.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get sectionDisplaySchedule;

  /// No description provided for @dayNightSchedule.
  ///
  /// In en, this message translates to:
  /// **'Turn off at night'**
  String get dayNightSchedule;

  /// No description provided for @dayNightScheduleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The screen goes dark at fixed times'**
  String get dayNightScheduleSubtitle;

  /// No description provided for @dayStartsAt.
  ///
  /// In en, this message translates to:
  /// **'Turn on at'**
  String get dayStartsAt;

  /// No description provided for @nightStartsAt.
  ///
  /// In en, this message translates to:
  /// **'Turn off at'**
  String get nightStartsAt;

  /// No description provided for @differentNightTimeOnFridaysAndSaturdays.
  ///
  /// In en, this message translates to:
  /// **'Other time on Friday and Saturday'**
  String get differentNightTimeOnFridaysAndSaturdays;

  /// No description provided for @differentNightTimeFridaysAndSaturdays.
  ///
  /// In en, this message translates to:
  /// **'Turn off on Friday and Saturday at'**
  String get differentNightTimeFridaysAndSaturdays;

  /// No description provided for @nativeScreenOff.
  ///
  /// In en, this message translates to:
  /// **'Turn the screen off completely'**
  String get nativeScreenOff;

  /// No description provided for @deviceAdminExplanation.
  ///
  /// In en, this message translates to:
  /// **'Without the device admin permission it only turns black'**
  String get deviceAdminExplanation;

  /// No description provided for @grantDeviceAdmin.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get grantDeviceAdmin;

  /// No description provided for @screenLockWarning.
  ///
  /// In en, this message translates to:
  /// **'Only wakes up again if no screen lock (PIN, pattern, password) is set in Android'**
  String get screenLockWarning;

  /// No description provided for @deviceAdminActive.
  ///
  /// In en, this message translates to:
  /// **'Device Admin Active'**
  String get deviceAdminActive;

  /// No description provided for @deviceAdminUninstallWarning.
  ///
  /// In en, this message translates to:
  /// **'To uninstall this app, you must first disable Device Admin permission in Android settings.'**
  String get deviceAdminUninstallWarning;

  /// No description provided for @openDeviceAdminSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openDeviceAdminSettings;

  /// No description provided for @startOnBoot.
  ///
  /// In en, this message translates to:
  /// **'Start when switched on'**
  String get startOnBoot;

  /// No description provided for @startOnBootSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Opens the slideshow as soon as the frame has started'**
  String get startOnBootSubtitle;

  /// No description provided for @keepAppRunning.
  ///
  /// In en, this message translates to:
  /// **'Keep app running'**
  String get keepAppRunning;

  /// No description provided for @keepAppRunningSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keeps Android from closing the app when memory is low'**
  String get keepAppRunningSubtitle;

  /// No description provided for @notificationPermissionRequired.
  ///
  /// In en, this message translates to:
  /// **'Notification permission is required for Keep App Running'**
  String get notificationPermissionRequired;

  /// No description provided for @autoUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'Automatic updates'**
  String get autoUpdateTitle;

  /// No description provided for @autoUpdateSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Search GitHub for new versions regularly and offer them'**
  String get autoUpdateSubtitle;

  /// No description provided for @autoUpdateFdroidNote.
  ///
  /// In en, this message translates to:
  /// **'Only for installs from GitHub. If you installed via F-Droid, leave this off and update through F-Droid.'**
  String get autoUpdateFdroidNote;

  /// No description provided for @autoUpdateSilentTitle.
  ///
  /// In en, this message translates to:
  /// **'Install without confirmation'**
  String get autoUpdateSilentTitle;

  /// No description provided for @autoUpdateSilentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Device Owner detected: updates can be installed silently in the background.'**
  String get autoUpdateSilentSubtitle;

  /// No description provided for @autoUpdateCheckNow.
  ///
  /// In en, this message translates to:
  /// **'Check now'**
  String get autoUpdateCheckNow;

  /// No description provided for @autoUpdateUpToDate.
  ///
  /// In en, this message translates to:
  /// **'You\'re up to date.'**
  String get autoUpdateUpToDate;

  /// No description provided for @updateAvailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateAvailableTitle;

  /// No description provided for @updateAvailableMessage.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available. Download and install it now?'**
  String updateAvailableMessage(String version);

  /// No description provided for @updateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading…'**
  String get updateDownloading;

  /// No description provided for @updateSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get updateSkip;

  /// No description provided for @updateDownloadInstall.
  ///
  /// In en, this message translates to:
  /// **'Download & install'**
  String get updateDownloadInstall;

  /// No description provided for @versionLabel.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String versionLabel(String version);

  /// No description provided for @testVersions.
  ///
  /// In en, this message translates to:
  /// **'Test versions'**
  String get testVersions;

  /// No description provided for @testVersionsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Try out changes that are not part of the app yet'**
  String get testVersionsSubtitle;

  /// No description provided for @testVersionsNone.
  ///
  /// In en, this message translates to:
  /// **'There are no newer test versions right now.'**
  String get testVersionsNone;

  /// No description provided for @testVersionsExplanation.
  ///
  /// In en, this message translates to:
  /// **'These versions may still contain bugs. The next normal version replaces them.'**
  String get testVersionsExplanation;

  /// No description provided for @testVersionChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get testVersionChoose;

  /// No description provided for @updateSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not search for updates. Is the frame online?'**
  String get updateSearchFailed;

  /// No description provided for @updateRestartNote.
  ///
  /// In en, this message translates to:
  /// **'Android may ask you once more. The slideshow starts again after the update.'**
  String get updateRestartNote;

  /// No description provided for @updateChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the download…'**
  String get updateChecking;

  /// No description provided for @updateWaitingForAndroid.
  ///
  /// In en, this message translates to:
  /// **'Please confirm Android\'s question.'**
  String get updateWaitingForAndroid;

  /// No description provided for @updateInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing. The app will restart in a moment…'**
  String get updateInstalling;

  /// No description provided for @updateInstallAsRoot.
  ///
  /// In en, this message translates to:
  /// **'Install as root'**
  String get updateInstallAsRoot;

  /// No description provided for @updateRootNote.
  ///
  /// In en, this message translates to:
  /// **'If Android\'s question doesn\'t show up or doesn\'t work, this rooted device can install the update without it.'**
  String get updateRootNote;

  /// No description provided for @updateTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get updateTryAgain;

  /// No description provided for @updateClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get updateClose;

  /// No description provided for @updateProblemDownload.
  ///
  /// In en, this message translates to:
  /// **'The download did not work. Please try again later.'**
  String get updateProblemDownload;

  /// No description provided for @updateProblemDamaged.
  ///
  /// In en, this message translates to:
  /// **'The downloaded file is damaged and was not installed.'**
  String get updateProblemDamaged;

  /// No description provided for @updateProblemWrongApp.
  ///
  /// In en, this message translates to:
  /// **'The downloaded file is a different app and was not installed.'**
  String get updateProblemWrongApp;

  /// No description provided for @updateProblemWrongSignature.
  ///
  /// In en, this message translates to:
  /// **'The downloaded file was not signed by the maker of this app and was not installed.'**
  String get updateProblemWrongSignature;

  /// No description provided for @updateProblemNotNewer.
  ///
  /// In en, this message translates to:
  /// **'The downloaded version is not newer than the installed one.'**
  String get updateProblemNotNewer;

  /// No description provided for @updateProblemCancelled.
  ///
  /// In en, this message translates to:
  /// **'The update was not installed because Android\'s question was not confirmed.'**
  String get updateProblemCancelled;

  /// No description provided for @updateProblemInstall.
  ///
  /// In en, this message translates to:
  /// **'Android could not install the update.'**
  String get updateProblemInstall;

  /// No description provided for @keepAliveDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep App Running'**
  String get keepAliveDialogTitle;

  /// No description provided for @keepAliveWhatDoes.
  ///
  /// In en, this message translates to:
  /// **'What does this do?'**
  String get keepAliveWhatDoes;

  /// No description provided for @keepAliveWhatDoesExplanation.
  ///
  /// In en, this message translates to:
  /// **'This feature keeps the photo frame app running continuously, even when the device is low on memory.'**
  String get keepAliveWhatDoesExplanation;

  /// No description provided for @keepAliveWhyNeed.
  ///
  /// In en, this message translates to:
  /// **'Why would I need this?'**
  String get keepAliveWhyNeed;

  /// No description provided for @keepAliveWhyNeedExplanation.
  ///
  /// In en, this message translates to:
  /// **'On older devices with limited RAM, Android may stop the app to free up memory. This prevents that by running the app as a foreground service.'**
  String get keepAliveWhyNeedExplanation;

  /// No description provided for @keepAliveWhatHappens.
  ///
  /// In en, this message translates to:
  /// **'What will happen?'**
  String get keepAliveWhatHappens;

  /// No description provided for @keepAliveWhatHappensExplanation.
  ///
  /// In en, this message translates to:
  /// **'• A small notification will appear in the status bar\n• The app will be less likely to be stopped by Android\n• On Android 13+, you\'ll need to grant notification permission'**
  String get keepAliveWhatHappensExplanation;

  /// No description provided for @keepAliveDisableAnytime.
  ///
  /// In en, this message translates to:
  /// **'You can disable this at any time from the settings.'**
  String get keepAliveDisableAnytime;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @enable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get enable;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @aboutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Open Photo Frame v{version}'**
  String aboutSubtitle(String version);

  /// No description provided for @noPhotosFound.
  ///
  /// In en, this message translates to:
  /// **'No photos found'**
  String get noPhotosFound;

  /// No description provided for @tapCenterToOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Tap center of screen to open settings'**
  String get tapCenterToOpenSettings;

  /// No description provided for @screenOrientation.
  ///
  /// In en, this message translates to:
  /// **'Screen orientation'**
  String get screenOrientation;

  /// No description provided for @screenOrientationAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get screenOrientationAuto;

  /// No description provided for @screenOrientationPortraitUp.
  ///
  /// In en, this message translates to:
  /// **'Portrait'**
  String get screenOrientationPortraitUp;

  /// No description provided for @screenOrientationPortraitDown.
  ///
  /// In en, this message translates to:
  /// **'Portrait turned'**
  String get screenOrientationPortraitDown;

  /// No description provided for @screenOrientationLandscapeLeft.
  ///
  /// In en, this message translates to:
  /// **'Landscape'**
  String get screenOrientationLandscapeLeft;

  /// No description provided for @screenOrientationLandscapeRight.
  ///
  /// In en, this message translates to:
  /// **'Landscape turned'**
  String get screenOrientationLandscapeRight;

  /// No description provided for @deletePhoto.
  ///
  /// In en, this message translates to:
  /// **'Delete photo'**
  String get deletePhoto;

  /// No description provided for @deletePhotoTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this photo?'**
  String get deletePhotoTitle;

  /// No description provided for @deletePhotoText.
  ///
  /// In en, this message translates to:
  /// **'It is removed from this frame for good. If the folder is synchronized, for example with Syncthing, it also disappears from the other devices.'**
  String get deletePhotoText;

  /// No description provided for @deletePhotoConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deletePhotoConfirm;

  /// No description provided for @deletePhotoFailed.
  ///
  /// In en, this message translates to:
  /// **'The photo could not be deleted. The app may not be allowed to change files in this folder.'**
  String get deletePhotoFailed;

  /// No description provided for @reviewNewPhotos.
  ///
  /// In en, this message translates to:
  /// **'Look through new photos'**
  String get reviewNewPhotos;

  /// No description provided for @reviewArrived.
  ///
  /// In en, this message translates to:
  /// **'Arrived: {time}'**
  String reviewArrived(String time);

  /// No description provided for @reviewSwipeSideways.
  ///
  /// In en, this message translates to:
  /// **'Swipe sideways: next photo'**
  String get reviewSwipeSideways;

  /// No description provided for @reviewLastPhoto.
  ///
  /// In en, this message translates to:
  /// **'This is the last photo'**
  String get reviewLastPhoto;

  /// No description provided for @reviewSwipeUpDown.
  ///
  /// In en, this message translates to:
  /// **'Swipe up or down: move the photo'**
  String get reviewSwipeUpDown;

  /// No description provided for @reviewDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get reviewDone;

  /// No description provided for @addPhotos.
  ///
  /// In en, this message translates to:
  /// **'Add photos'**
  String get addPhotos;

  /// No description provided for @addPhotosTitle.
  ///
  /// In en, this message translates to:
  /// **'Send photos from a phone'**
  String get addPhotosTitle;

  /// No description provided for @addPhotosSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Scan a QR code and choose photos, without an app or an account'**
  String get addPhotosSubtitle;

  /// No description provided for @addPhotosShowCode.
  ///
  /// In en, this message translates to:
  /// **'Show QR code'**
  String get addPhotosShowCode;

  /// No description provided for @addPhotosStepWifi.
  ///
  /// In en, this message translates to:
  /// **'Connect the phone to the same Wi-Fi as this frame.'**
  String get addPhotosStepWifi;

  /// No description provided for @addPhotosStepScan.
  ///
  /// In en, this message translates to:
  /// **'Point the phone\'s camera at the code and open the link.'**
  String get addPhotosStepScan;

  /// No description provided for @addPhotosStepChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose photos and videos on the phone.'**
  String get addPhotosStepChoose;

  /// No description provided for @addPhotosReceiving.
  ///
  /// In en, this message translates to:
  /// **'Receiving…'**
  String get addPhotosReceiving;

  /// No description provided for @addPhotosSaved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 new file has arrived} other{{count} new files have arrived}}'**
  String addPhotosSaved(int count);

  /// No description provided for @addPhotosDuplicates.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 was already here} other{{count} were already here}}'**
  String addPhotosDuplicates(int count);

  /// No description provided for @addPhotosNoWifi.
  ///
  /// In en, this message translates to:
  /// **'The frame is not connected to Wi-Fi. The code appears here as soon as it is.'**
  String get addPhotosNoWifi;

  /// No description provided for @addPhotosNotWritable.
  ///
  /// In en, this message translates to:
  /// **'The app may not save anything in the photo folder. Choose another folder in the settings, or allow the app to use the storage.'**
  String get addPhotosNotWritable;

  /// No description provided for @addPhotosAppHint.
  ///
  /// In en, this message translates to:
  /// **'On Android phones it is even easier with the app “Send to frame”. The page behind the code helps to set it up.'**
  String get addPhotosAppHint;

  /// No description provided for @phoneApp.
  ///
  /// In en, this message translates to:
  /// **'App “Send to frame”'**
  String get phoneApp;

  /// No description provided for @phoneAppSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Connected phones can send photos at any time. Disconnecting applies to all phones.'**
  String get phoneAppSubtitle;

  /// No description provided for @phoneAppDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect all'**
  String get phoneAppDisconnect;

  /// No description provided for @allow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allow;

  /// No description provided for @openByItself.
  ///
  /// In en, this message translates to:
  /// **'Open by itself'**
  String get openByItself;

  /// No description provided for @openByItselfSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Android blocks this so far. The slideshow needs it to open after switching on, in the morning and after updates. Android calls it “Display over other apps”.'**
  String get openByItselfSubtitle;

  /// No description provided for @fileAccess.
  ///
  /// In en, this message translates to:
  /// **'Receive and delete photos'**
  String get fileAccess;

  /// No description provided for @fileAccessSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Android only lets the app look at the photos so far. Allow access to all files.'**
  String get fileAccessSubtitle;

  /// No description provided for @permissionPageMissing.
  ///
  /// In en, this message translates to:
  /// **'This device has no settings page for that. The permission can be granted from a computer with ADB, see the README on GitHub.'**
  String get permissionPageMissing;

  /// No description provided for @updateProblemRefused.
  ///
  /// In en, this message translates to:
  /// **'The manufacturer of this device blocks the installation of apps, also as root. This update can only be installed from a computer.'**
  String get updateProblemRefused;

  /// No description provided for @fileAccessStillMissing.
  ///
  /// In en, this message translates to:
  /// **'The app still can’t change anything in the photo folder. Restart the frame. If that doesn’t help, see the README on GitHub.'**
  String get fileAccessStillMissing;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
