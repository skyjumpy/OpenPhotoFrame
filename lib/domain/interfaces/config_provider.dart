import 'package:flutter/foundation.dart';
import '../models/photo_fit.dart';
import '../models/photo_info_font.dart';
import '../models/photo_order.dart';

abstract class ConfigProvider extends ChangeNotifier {
  Future<void> load();
  Future<void> save();
  
  // Source settings
  String get activeSourceType;
  set activeSourceType(String value);
  Map<String, dynamic> getSourceConfig(String type);
  void setSourceConfig(String type, Map<String, dynamic> config);
  
  // Slideshow settings
  int get slideDurationSeconds; // How long each slide is shown
  set slideDurationSeconds(int value);
  
  int get transitionDurationMs; // Fade transition duration
  set transitionDurationMs(int value);

  PhotoOrder get photoOrder; // Order in which the photos are shown
  set photoOrder(PhotoOrder value);

  bool get photoOrderReversed; // Newest first, or Z to A
  set photoOrderReversed(bool value);

  bool get blurBorders; // Blur borders outside image
  set blurBorders(bool value);

  bool get fillLandscapePhotos; // Landscape photos fill the screen (cropped)
  set fillLandscapePhotos(bool value);
  bool get pairPortraitPhotos; // Two portrait photos side by side
  set pairPortraitPhotos(bool value);

  /// The choice made for a single photo, or null if it follows the setting.
  ///
  /// [isPortraitAlone] is true for a portrait photo that has a landscape screen
  /// for itself. What was chosen for it in a pair would not suit it there, so
  /// both are stored, here and for the position.
  PhotoFit? getPhotoFit(String path, {bool isPortraitAlone = false});
  void setPhotoFit(String path, PhotoFit? value, {bool isPortraitAlone = false});

  /// Which part of a photo that is too high for the screen is visible, from -1
  /// (its top) to 1 (its bottom). 0 is the center.
  double getPhotoPosition(String path, {bool isPortraitAlone = false});
  void setPhotoPosition(String path, double value, {bool isPortraitAlone = false});
  
  /// What the sender wrote about a photo, or null.
  String? getPhotoComment(String path);
  void setPhotoComment(String path, String? value);

  /// Gives a photo everything that was chosen for another one.
  void copyPhotoChoices(String from, String to);

  /// Key with which the phone app may send photos to this frame at any time.
  /// Null if no phone was connected.
  String? get phoneAppKey;
  set phoneAppKey(String? value);
  
  // Sync settings
  int get syncIntervalMinutes; // 0 = disabled, otherwise interval in minutes
  set syncIntervalMinutes(int value);
  
  bool get deleteOrphanedFiles; // Delete local files not on server
  set deleteOrphanedFiles(bool value);
  
  DateTime? get lastSuccessfulSync; // Timestamp of last successful sync
  set lastSuccessfulSync(DateTime? value);
  
  // Android specific settings
  bool get autostartOnBoot; // Start app when device boots (Android only)
  set autostartOnBoot(bool value);
  
  bool get keepAliveEnabled; // Keep app running with foreground service (Android only)
  set keepAliveEnabled(bool value);

  // Auto-update settings (GitHub releases; opt-in, not for Play Store)
  bool get autoUpdateEnabled; // Periodically check GitHub for new releases
  set autoUpdateEnabled(bool value);

  bool get autoUpdateSilent; // Install silently without prompt (requires Device Owner)
  set autoUpdateSilent(bool value);

  String? get autoUpdateSkippedVersion; // Version the user chose to skip
  set autoUpdateSkippedVersion(String? value);

  DateTime? get autoUpdateLastCheck; // Timestamp of last update check
  set autoUpdateLastCheck(DateTime? value);

  // Clock display settings
  bool get showClock; // Show clock overlay
  set showClock(bool value);
  
  String get clockSize; // 'small', 'medium', 'large'
  set clockSize(String value);
  
  String get clockPosition; // 'bottomRight', 'bottomLeft', 'topRight', 'topLeft'
  set clockPosition(String value);
  
  // Display schedule settings (day/night mode)
  bool get scheduleEnabled; // Enable day/night schedule
  set scheduleEnabled(bool value);
  
  int get dayStartHour; // Hour when day mode starts (0-23), default 8
  set dayStartHour(int value);
  
  int get dayStartMinute; // Minute when day mode starts (0-59), default 0
  set dayStartMinute(int value);
  
  int get nightStartHour; // Hour when night mode starts (0-23), default 22
  set nightStartHour(int value);
  
  int get nightStartMinute; // Minute when night mode starts (0-59), default 0
  set nightStartMinute(int value);

  int? get fridaySaturdayNightStartHour; // Null = use regular night start time
  set fridaySaturdayNightStartHour(int? value);

  int? get fridaySaturdayNightStartMinute; // Null = use regular night start time
  set fridaySaturdayNightStartMinute(int? value);
  
  bool get useNativeScreenOff; // Use Device Admin lockNow() for true screen off (Android)
  set useNativeScreenOff(bool value);
  
  // Custom photo directory (for "local folder" mode)
  String? get customPhotoPath; // null = use internal app folder, otherwise external path
  set customPhotoPath(String? value);
  
  // Newly arrived pictures
  bool get showNewPhotosFirst; // Show pictures that just arrived before resuming the shuffle
  set showNewPhotosFirst(bool value);

  int get newPhotoDurationSeconds; // How long each newly arrived picture is shown
  set newPhotoDurationSeconds(int value);

  // Photo info overlay settings
  bool get showPhotoInfo; // Show photo info overlay (date, location)
  set showPhotoInfo(bool value);
  
  String get photoInfoPosition; // 'bottomRight', 'bottomLeft', 'topRight', 'topLeft'
  set photoInfoPosition(String value);
  
  String get photoInfoSize; // 'small', 'medium', 'large'
  set photoInfoSize(String value);
  
  PhotoInfoFont get photoInfoFont;
  set photoInfoFont(PhotoInfoFont value);
  
  // Geocoding settings
  bool get geocodingEnabled; // Enable reverse geocoding for GPS coordinates
  set geocodingEnabled(bool value);
  
  // Screen orientation settings
  // Values: 'auto', 'portraitUp', 'portraitDown', 'landscapeLeft', 'landscapeRight'
  String get screenOrientation;
  set screenOrientation(String value);
}
