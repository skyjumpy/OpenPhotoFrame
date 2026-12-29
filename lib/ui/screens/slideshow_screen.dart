import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../l10n/app_localizations.dart';
import '../../domain/interfaces/config_provider.dart';
import '../../domain/interfaces/display_controller.dart';
import '../../domain/interfaces/metadata_provider.dart';
import '../../infrastructure/services/photo_service.dart';
import '../../infrastructure/services/native_display_controller.dart';
import '../../infrastructure/services/native_screen_control_service.dart';
import '../../infrastructure/services/geocoding_service.dart';
import '../../infrastructure/services/keep_alive_service.dart';
import '../../domain/models/media_type.dart';
import '../../domain/models/photo_entry.dart';
import '../../domain/models/photo_fit.dart';
import '../../domain/models/photo_pair.dart';
import '../../domain/models/slide_duration.dart';
import '../widgets/photo_actions_menu.dart';
import '../widgets/photo_review_bar.dart';
import '../widgets/photo_slide.dart';
import '../widgets/slide_video.dart';
import '../widgets/still_image.dart';
import '../widgets/photo_zoom_layer.dart';
import '../widgets/clock_overlay.dart';
import '../widgets/photo_info_overlay.dart';
import '../widgets/settings_controls.dart';
import '../../infrastructure/services/json_config_service.dart';
import 'add_photos_screen.dart';
import 'settings_screen.dart';

final _log = Logger('SlideshowScreen');
final _geocodingService = GeocodingService();

/// Convert screen orientation setting to DeviceOrientation list
List<DeviceOrientation> _getDeviceOrientations(String orientation) {
  switch (orientation) {
    case 'portraitUp':
      return [DeviceOrientation.portraitUp];
    case 'portraitDown':
      return [DeviceOrientation.portraitDown];
    case 'landscapeLeft':
      return [DeviceOrientation.landscapeLeft];
    case 'landscapeRight':
      return [DeviceOrientation.landscapeRight];
    case 'auto':
    default:
      return DeviceOrientation.values; // All orientations
  }
}

/// Ends the review of new photos when nobody touches the screen anymore, so that
/// an unattended frame always returns to the slideshow.
const reviewIdleTimeout = Duration(minutes: 3);

class SlideshowScreen extends StatefulWidget {
  const SlideshowScreen({
    super.key,
    this.initialConfigLoadResult = const ConfigLoadResult.clean(),
  });

  final ConfigLoadResult initialConfigLoadResult;

  @override
  State<SlideshowScreen> createState() => _SlideshowScreenState();
}

class _SlideshowScreenState extends State<SlideshowScreen> with TickerProviderStateMixin, WidgetsBindingObserver {
  PhotoEntry? _currentPhoto;
  Timer? _timer;
  bool _isLoading = true;
  StreamSubscription? _photosSubscription;
  
  // App lifecycle state
  bool _isPaused = false;
  
  // True while the user looks at a zoomed photo (no auto-advance)
  bool _isZoomed = false;

  // True while the menu for the current photo is open (no auto-advance)
  bool _isMenuOpen = false;

  // The photo a finger is moving up or down right now (no auto-advance). The
  // position is stored once the finger is lifted.
  bool _isMoving = false;
  ({String path, double position, bool isPortraitAlone})? _movedPhoto;

  Timer? _reviewTimer;

  // Custom Stack for Transitions
  final List<_SlideItem> _slides = [];
  
  // How much longer than expected a video may take before it is skipped
  static const _videoGracePeriod = Duration(seconds: 30);

  // Completes when all videos that are no longer shown are closed
  Future<void> _videoReleased = Future.value();
  
  // The next slide, loaded while the current one is shown
  _PreparedSlide? _prepared;
  
  // Transaction ID to cancel outdated transitions
  int _transitionId = 0;
  
  // Screen size for optimized image loading
  Size? _screenSize;

  // Display schedule
  StreamSubscription? _scheduleSubscription;
  Timer? _scheduleTimer;
  bool _scheduleWasEnabled = false; // Track previous state for detecting changes
  
  // Display off state for black overlay
  bool _isDisplayOff = false;
  
  // Location names of the photos on screen by path (from geocoding)
  final Map<String, String> _locationNames = {};

  // The photo of a pair whose menu is open. The other one is darkened.
  PhotoEntry? _menuPhoto;

  @override
  void initState() {
    super.initState();
    // Register lifecycle observer
    WidgetsBinding.instance.addObserver(this);
    
    // Apply configured screen orientation
    final config = context.read<ConfigProvider>();
    SystemChrome.setPreferredOrientations(_getDeviceOrientations(config.screenOrientation));
    
    // Keep screen on (Safe implementation for Linux/Dev)
    _enableWakelock();
    
    // Initialize Service
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initService();
      _initKeepAliveService();
      _showStartupConfigNoticeIfNeeded();
      // Schedule init is now handled reactively in build() via _updateDisplaySchedule()
    });
  }

  void _showStartupConfigNoticeIfNeeded() {
    if (!mounted || !widget.initialConfigLoadResult.requiresUserNotice) {
      return;
    }

    final message = _buildStartupConfigNoticeMessage();
    if (message == null) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 10),
      ),
    );
  }

  String? _buildStartupConfigNoticeMessage() {
    final isGerman = Localizations.localeOf(context).languageCode == 'de';

    switch (widget.initialConfigLoadResult.state) {
      case ConfigLoadState.clean:
        return null;
      case ConfigLoadState.recoveredFromBackup:
        return isGerman
            ? 'Konfiguration war defekt. Das Backup wurde gelesen. Die Anwendung startet mit der letzten gespeicherten Version.'
            : 'The config was corrupted. The backup was loaded. The app started with the last saved version.';
      case ConfigLoadState.resetToDefaults:
        return isGerman
            ? 'Konfiguration war defekt. Kein lesbares Backup gefunden. Die Anwendung startet unkonfiguriert.'
            : 'The config was corrupted. No readable backup was found. The app started unconfigured.';
    }
  }
  
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
        _pauseSlideshow();
        break;
      case AppLifecycleState.resumed:
        // Always re-check schedule when app comes to foreground
        // This is critical for wake-ups where activity might already be running
        final config = context.read<ConfigProvider>();
        if (config.scheduleEnabled) {
          _applyScheduleState();
        }
        
        // Resume slideshow if it was paused
        _resumeSlideshow();
        break;
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        // App is being terminated or hidden, do nothing special
        break;
    }
  }
  
  /// Pause slideshow when app goes to background
  void _pauseSlideshow() {
    // Don't pause if already paused or if display is off (night mode)
    if (_isPaused || _isDisplayOff) return;
    _isPaused = true;
    
    print('⏸️ App paused - stopping timers and wakelock');
    _stopTimer();
    _releasePrepared();
    _scheduleTimer?.cancel();
    WakelockPlus.disable();
  }
  
  /// Resume slideshow when app comes back to foreground
  void _resumeSlideshow() {
    if (!_isPaused) return;
    _isPaused = false;
    
    print('▶️ App resumed - restarting timers and wakelock');
    _enableWakelock();
    
    // Restart slideshow timer if we have photos
    if (_currentPhoto != null) {
      _startTimer();
      _showNewPhotosIfWaiting();
    }
    
    // IMPORTANT: Always re-apply schedule state when resuming
    // This ensures correct state after wake-ups (even if timer hasn't fired yet)
    final config = context.read<ConfigProvider>();
    if (config.scheduleEnabled) {
      _applyScheduleState();
      _scheduleTimer?.cancel();
      _scheduleTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        _applyScheduleState();
      });
    }
  }

  /// Update display schedule based on config settings.
  /// Called from build() to react to config changes.
  void _updateDisplaySchedule(ConfigProvider config) {
    final scheduleEnabled = config.scheduleEnabled;
    
    // Detect state change
    if (scheduleEnabled != _scheduleWasEnabled) {
      print('📺 Schedule enabled changed: $_scheduleWasEnabled -> $scheduleEnabled');
      _scheduleWasEnabled = scheduleEnabled;
      
      if (scheduleEnabled) {
        // Schedule was just enabled - start timer
        print('📺 Display schedule enabled: Day ${config.dayStartHour}:${config.dayStartMinute.toString().padLeft(2, '0')}, Night ${config.nightStartHour}:${config.nightStartMinute.toString().padLeft(2, '0')}');
        
        // Cancel any existing timer
        _scheduleTimer?.cancel();
        
        // Check initial state and apply
        _applyScheduleState();
        
        // Check every minute for schedule changes
        _scheduleTimer = Timer.periodic(const Duration(minutes: 1), (_) {
          _applyScheduleState();
        });
      } else {
        // Schedule was just disabled - stop timer and restore display
        print('📺 Display schedule disabled');
        _scheduleTimer?.cancel();
        _scheduleTimer = null;
        
        // Restore display to normal if it was off
        if (_isDisplayOff) {
          _restoreDisplay();
        }
      }
    }
  }
  
  /// Restore display to normal mode
  Future<void> _restoreDisplay() async {
    final displayController = context.read<DisplayController>();
    final nativeController = displayController is NativeDisplayController 
        ? displayController 
        : null;
    
    print('📺 Restoring display to normal');
    if (nativeController != null) {
      await nativeController.wakeNow();
    } else {
      await displayController.setMode(DisplayMode.normal);
    }
    if (mounted) {
      setState(() => _isDisplayOff = false);
      _updateVideo();
      _prepareNextSlide();
      _showNewPhotosIfWaiting();
    }
  }
  
  /// Apply current schedule state (day/night) based on time
  Future<void> _applyScheduleState() async {
    final config = context.read<ConfigProvider>();
    if (!config.scheduleEnabled) return;
    
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day, config.dayStartHour, config.dayStartMinute);
    final nightStart = _effectiveNightStartFor(now, config);
    
    // Determine if we're in day or night mode
    bool isNight;
    DateTime nextTransition;
    
    if (nightStart.isAfter(dayStart)) {
      // Normal case: day is before night (e.g., 8:00 - 22:00)
      isNight = now.isBefore(dayStart) || !now.isBefore(nightStart);
      if (isNight) {
        // We're in night mode, next transition is day start
        nextTransition = now.isBefore(dayStart) ? dayStart : dayStart.add(const Duration(days: 1));
      } else {
        // We're in day mode, next transition is night start
        nextTransition = nightStart;
      }
    } else {
      // Inverted case: night starts before day (e.g., 22:00 - 8:00 next day)
      isNight = !now.isBefore(nightStart) && now.isBefore(dayStart);
      if (isNight) {
        nextTransition = dayStart;
      } else {
        nextTransition = nightStart;
      }
    }
    
    final displayController = context.read<DisplayController>();
    final nativeController = displayController is NativeDisplayController 
        ? displayController 
        : null;
    
    if (isNight && !_isDisplayOff) {
      // Switch to night mode (screen off)
      print('📺 Switching to NIGHT mode (screen off), wake at $nextTransition');
      
      if (config.useNativeScreenOff && nativeController != null) {
        await nativeController.sleepUntil(nextTransition);
      } else {
        await displayController.setMode(DisplayMode.off);
      }
      if (mounted) {
        setState(() => _isDisplayOff = true);
        _updateVideo();
        _releasePrepared();
        // Only the current photo is needed until the morning
        PaintingBinding.instance.imageCache.clear();
      }
      
    } else if (!isNight && _isDisplayOff) {
      // Switch to day mode (screen on)
      print('📺 Switching to DAY mode (screen on)');
      
      if (nativeController != null) {
        await nativeController.wakeNow();
      } else {
        await displayController.setMode(DisplayMode.normal);
      }
      if (mounted) {
        setState(() => _isDisplayOff = false);
        _updateVideo();
        _prepareNextSlide();
        _showNewPhotosIfWaiting();
      }
    } else if (!isNight && !_isDisplayOff && NativeScreenControlService.isSupported) {
      // Day mode and we think display is on - verify actual screen state.
      // This handles the case where the app was restarted after a crash
      // and _isDisplayOff is false (default) but the screen is actually off.
      final screenOn = await NativeScreenControlService.isScreenOn();
      if (!screenOn) {
        print('📺 Screen is physically off but should be on (e.g. after crash) - waking up');
        if (nativeController != null) {
          await nativeController.wakeNow();
        } else {
          await displayController.setMode(DisplayMode.normal);
        }
      }
    }
  }

  DateTime _effectiveNightStartFor(DateTime date, ConfigProvider config) {
    final hasFridaySaturdayOverride = config.fridaySaturdayNightStartHour != null &&
        config.fridaySaturdayNightStartMinute != null;
    final useFridaySaturdayOverride = hasFridaySaturdayOverride &&
        (date.weekday == DateTime.friday || date.weekday == DateTime.saturday);

    final hour = useFridaySaturdayOverride
        ? config.fridaySaturdayNightStartHour!
        : config.nightStartHour;
    final minute = useFridaySaturdayOverride
        ? config.fridaySaturdayNightStartMinute!
        : config.nightStartMinute;

    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  Future<void> _enableWakelock() async {
    try {
      await WakelockPlus.enable();
    } catch (e) {
      print("Wakelock not supported or failed on this platform (ignoring): $e");
    }
  }

  Future<void> _initService() async {
    final service = context.read<PhotoService>();
    
    // Listen for updates (photo list changed due to sync or directory change)
    _photosSubscription = service.onPhotosChanged.listen((_) {
      if (mounted) {
        final photoService = context.read<PhotoService>();
        
        // The photo must not change under the menu. Checked when it closes.
        if (_isMenuOpen) return;
        
        if (_showNewPhotosIfWaiting()) return;
        
        // Only react if a photo on screen is no longer in the list
        // This handles: directory change, photo deleted
        if (_currentPhoto != null &&
            _photosOnScreen.every(photoService.containsPhoto)) {
          // Current photo still exists - keep displaying it
          _prepareNextSlide(); // The next one may be gone
          return;
        }
        
        _replaceMissingPhoto();
      }
    });

    await service.initialize();
    
    // Initial check
    final firstPhoto = service.nextPhoto();
    if (mounted) {
      if (firstPhoto != null) {
        _transitionTo(firstPhoto);
        _startTimer();
      } else {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// The photos on screen. Two if portrait photos are shown in pairs.
  List<PhotoEntry> get _photosOnScreen {
    final slide = _slides.lastOrNull;
    if (slide == null) return [if (_currentPhoto != null) _currentPhoto!];
    final partner = _partnerOf(slide);
    return [slide.photo, if (partner != null) partner];
  }

  /// The photo next to the one of [slide]. A pair only fits a landscape screen,
  /// so after turning the screen the partner is left out.
  PhotoEntry? _partnerOf(_SlideItem slide) =>
      canPairOnScreen(_screenSize!) ? slide.partner : null;

  /// True if the photos of [slide] have only half of the screen each. That is
  /// also the case for a single one that is shown as it would be in a pair.
  bool _isPairedSlide(_SlideItem slide) =>
      canPairOnScreen(_screenSize!) && (slide.partner != null || slide.isHalf);

  /// True if [photo], which has no partner, is shown as it would be in a pair.
  /// In the review that allows to move it up and down for later pairs.
  bool _isShownAsHalf(PhotoEntry photo) =>
      context.read<PhotoService>().isReviewing &&
      context.read<ConfigProvider>().pairPortraitPhotos &&
      canPairOnScreen(_screenSize!) &&
      !photo.isVideo &&
      isPortraitPhoto(photo.aspectRatio);

  /// The size the photos of a slide are decoded for
  Size _photoAreaSize({required bool isPaired}) =>
      isPaired ? photoPairCellSize(_screenSize!) : _screenSize!;

  /// The current photo is gone (or we have none) - try to get a new one
  void _replaceMissingPhoto() {
    final service = context.read<PhotoService>();
    // If only one photo of a pair is gone, the other one stays
    final photos = _photosOnScreen;
    final next = photos.length > 1 && photos.any(service.containsPhoto)
        ? photos.firstWhere(service.containsPhoto)
        : service.replaceMissing();
    if (next != null) {
      _transitionTo(next);
      if (!_isPaused) _startTimer();
    } else if (_currentPhoto != null) {
      // No photos available anymore - show empty state
      _stopTimer();
      _transitionId++; // Drop a photo change that is still loading
      _releasePrepared();
      setState(() {
        _slides.forEach(_disposeSlide);
        _slides.clear();
        _currentPhoto = null;
        _isLoading = false;
      });
    }
  }

  void _startTimer() {
    _timer?.cancel();
    // Restarted by _onZoomEnd, _openPhotoMenu or _onMoveEnd
    if (_isZoomed || _isMenuOpen || _isMoving) return;
    if (context.read<PhotoService>().isReviewing) {
      // The user decides when the next photo comes
      _timer = null;
      _updateVideo();
      _prepareNextSlide();
      return;
    }
    // One-shot timer that is re-armed once the next photo is on screen. With a
    // periodic timer and a short duration, a photo that takes longer to decode
    // than the slide duration would be superseded before it is ever shown.
    late final Timer timer;
    timer = Timer(_currentSlideDuration(), () async {
      try {
        await _nextSlide();
      } finally {
        // Skip if the slideshow was paused or restarted in the meantime
        if (mounted && identical(_timer, timer)) _startTimer();
      }
    });
    _timer = timer;
    _updateVideo();
    _prepareNextSlide();
  }

  /// How much longer the current slide stays. Videos end the slide themselves,
  /// so for them this is only a safety net until they have finished.
  Duration _currentSlideDuration() {
    final slide = _slides.lastOrNull;
    final minDuration = const Duration(seconds: minSlideDurationSeconds);
    if (slide != null && slide.photo.isVideo) {
      switch (slide.video?.state) {
        case null:
        case SlideVideoState.loading:
          return _videoGracePeriod;
        case SlideVideoState.ready:
          return slide.video!.remaining + _videoGracePeriod;
        case SlideVideoState.finished:
          // Very short videos stay on their last frame for a moment
          final missing = minDuration - slide.video!.duration;
          return missing.isNegative ? Duration.zero : missing;
        case SlideVideoState.failed:
          break; // Its first frame is shown like a photo
      }
    }

    final config = context.read<ConfigProvider>();
    final isNewPhoto = context.read<PhotoService>().isShowingNewPhoto;
    return Duration(
      seconds: max(
        isNewPhoto ? config.newPhotoDurationSeconds : config.slideDurationSeconds,
        minSlideDurationSeconds,
      ),
    );
  }

  /// Stops auto-advance, also if a photo is being loaded right now.
  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
    _updateVideo();
  }

  /// True if the slideshow is running, or the user looks through the new photos.
  bool get _isActive =>
      _timer != null ||
      (context.read<PhotoService>().isReviewing && !_isZoomed && !_isMenuOpen);

  /// Starts, pauses or closes the video of the current slide, depending on
  /// whether the slideshow is running and visible.
  void _updateVideo() {
    final slide = _slides.lastOrNull;
    if (slide == null || !slide.photo.isVideo || !slide.isSettled) return;

    if (_isPaused || _isDisplayOff) {
      // Don't occupy the video decoder all night. Starts over afterwards.
      if (slide.video != null) setState(() => _releaseVideo(slide));
    } else if (!_isActive) {
      slide.video?.pause();
    } else if (slide.video == null) {
      final video = slide.video = SlideVideo(
        slide.photo.file,
        onStateChanged: () => _onVideoStateChanged(slide),
      );
      // Small devices can't decode two videos at once
      _videoReleased.then((_) => video.open());
    } else {
      slide.video!.play();
    }
  }

  void _onVideoStateChanged(_SlideItem slide) {
    if (!mounted || slide != _slides.lastOrNull) return;
    setState(() {}); // Shows the video as soon as it is ready

    final failed = slide.video?.state == SlideVideoState.failed;
    if (failed) slide.photo.unplayable = true;
    if (_timer == null) return;
    _startTimer();
    if (!failed) return;

    final next = context.read<PhotoService>().replaceUnplayable(slide.photo);
    if (next != null) _transitionTo(next);
  }

  /// Loads the next slide while the current one is shown, so that the change
  /// comes on time and a swipe is answered at once. At most one slide is kept,
  /// and none while nobody can see the slideshow.
  Future<void> _prepareNextSlide() async {
    final current = _slides.lastOrNull;
    // Loading during a transition would make it stutter
    if (current == null || !current.isSettled) return;
    if (!_isActive || _isPaused || _isDisplayOff) return;

    final service = context.read<PhotoService>();
    final photo = service.peekNextPhoto();
    final path = photo?.file.path;
    final prepared = _prepared;
    if (prepared != null &&
        prepared.photo.file.path == path &&
        prepared.screenSize == _screenSize &&
        (prepared.partner == null || service.containsPhoto(prepared.partner!))) {
      return;
    }
    _releasePrepared();
    if (photo == null || path == current.photo.file.path) return;
    // Its first frame needs the video decoder, which small devices have only
    // once. HEIC pictures use the same decoder.
    bool needsDecoder(PhotoEntry? photo) =>
        photo != null && (photo.isVideo || isHeicFile(photo.file.path));
    final isDecoderBusy = current.photo.isVideo && !current.photo.unplayable;
    if (isDecoderBusy && needsDecoder(photo)) return;

    final next = _prepared = _PreparedSlide(photo, _screenSize!);
    final partner = await _findPartner(photo);
    if (!mounted || next.isReleased) return;
    next.partner = partner;
    if (isDecoderBusy && needsDecoder(partner)) return;
    // If this fails, it is tried again, and handled, when it is its turn
    await _loadPictures(
      photo,
      partner,
      isNeeded: () => mounted && !next.isReleased,
      keepIn: next,
    );
  }

  void _releasePrepared() {
    _prepared?.release();
    _prepared = null;
  }

  void _releaseVideo(_SlideItem slide) {
    final video = slide.video;
    if (video == null) return;
    slide.video = null;
    _videoReleased = Future.wait([_videoReleased, video.release()]);
  }

  void _disposeSlide(_SlideItem slide) {
    slide.controller.dispose();
    _releaseVideo(slide);
  }

  /// Interrupts the shuffle to show pictures that just arrived. They stay
  /// waiting while the display is off or the slideshow is stopped (app in the
  /// background, settings open). Returns true if a new picture is shown.
  bool _showNewPhotosIfWaiting() {
    final service = context.read<PhotoService>();
    if (_timer == null || _isDisplayOff || service.isShowingNewPhoto) return false;

    final photo = service.nextNewPhoto();
    if (photo == null) return false;

    _transitionTo(photo);
    _startTimer();
    return true;
  }

  Future<void> _nextSlide() async {
    // Nobody can see the slides, so don't use up newly arrived pictures
    if (_isDisplayOff) return;

    final service = context.read<PhotoService>();
    final photo = service.nextPhoto();
    
    if (photo != null && photo.file.path != _currentPhoto?.file.path) {
      await _transitionTo(photo);
    } else if (_slides.lastOrNull?.video?.state == SlideVideoState.finished) {
      // Nothing else to show, so play it again
      setState(() => _releaseVideo(_slides.last));
    }
  }

  void _manualNavigation(bool forward) {
    _stopTimer(); // Stop auto-advance
    
    final service = context.read<PhotoService>();
    final photo = forward ? service.nextPhoto() : service.previousPhoto();
    
    if (photo != null) {
      // Slide direction: next = slide from right, previous = slide from left
      _transitionTo(photo, slideDirection: forward ? SlideDirection.right : SlideDirection.left);
    }
    
    // Restart timer after interaction
    _startTimer();
  }

  void _onZoomStart() {
    _isZoomed = true;
    _stopTimer();
    _releasePrepared(); // The zoomed photo needs the memory
    _transitionId++; // Drop a photo change that is still loading
  }

  void _onZoomEnd() {
    _isZoomed = false;
    if (!_isPaused) _startTimer();
  }

  void _onMoveStart() {
    _isMoving = true;
    _stopTimer();
    _transitionId++; // Drop a photo change that is still loading
  }

  void _onMove(PhotoEntry photo, double position) => setState(
    () => _movedPhoto = (
      path: photo.file.path,
      position: position,
      isPortraitAlone: _isPortraitAlone(_slides.last, photo),
    ),
  );

  /// Stores where the photo was moved to
  void _onMoveEnd() {
    _isMoving = false;
    final moved = _movedPhoto;
    _movedPhoto = null;
    if (moved != null) {
      final config = context.read<ConfigProvider>();
      config.setPhotoPosition(
        moved.path,
        moved.position,
        isPortraitAlone: moved.isPortraitAlone,
      );
      config.save();
    }
    if (!_isPaused) _startTimer();
  }

  bool _isPortraitAlone(_SlideItem slide, PhotoEntry photo) =>
      !_isPairedSlide(slide) && isPortraitPhoto(slide.aspectRatioOf(photo));

  double _positionOf(
    _SlideItem slide,
    PhotoEntry photo,
    ConfigProvider config,
  ) {
    final moved = _movedPhoto;
    return moved != null && moved.path == photo.file.path
        ? moved.position
        : config.getPhotoPosition(
            photo.file.path,
            isPortraitAlone: _isPortraitAlone(slide, photo),
          );
  }

  /// Stops the slideshow and shows the photo that arrived last. From there the
  /// user can go through the earlier ones. With [only], just the photos at these
  /// paths are shown.
  Future<void> _startReview({Set<String>? only}) async {
    if (!mounted) return;
    final service = context.read<PhotoService>();
    await service.startReview(only: only);
    if (!mounted) return;
    _stopTimer();
    _releasePrepared();
    _restartReviewTimer();
    final photo = service.nextPhoto();
    if (photo != null) unawaited(_transitionTo(photo));
    setState(() {});
  }

  void _restartReviewTimer() {
    _reviewTimer?.cancel();
    if (!context.read<PhotoService>().isReviewing) return;
    _reviewTimer = Timer(
      reviewIdleTimeout,
      // The menu closes by itself. Photos may just be arriving from a phone.
      () => _isMenuOpen ? _restartReviewTimer() : _endReview(),
    );
  }

  void _endReview() {
    _reviewTimer?.cancel();
    context.read<PhotoService>().endReview();
    setState(() {});
    if (_isPaused) return;
    _startTimer();
    _showNewPhotosIfWaiting();
  }

  /// Opens the menu with everything that can be done with [photo], which is
  /// one of the photos on screen.
  Future<void> _openPhotoMenu(PhotoEntry photo) async {
    if (_isMenuOpen || _isDisplayOff) return;
    final actions = _photoActions(photo);
    if (actions.isEmpty) return;

    _isMenuOpen = true;
    _stopTimer();
    _transitionId++; // Drop a photo change that is still loading
    setState(() => _menuPhoto = photo);
    try {
      await showPhotoActionsMenu(context, actions);
    } finally {
      _isMenuOpen = false;
      if (mounted) setState(() => _menuPhoto = null);
    }
    if (!mounted) return;

    // Deleted in the menu, or by a sync in the meantime
    if (!_photosOnScreen.every(context.read<PhotoService>().containsPhoto)) {
      _replaceMissingPhoto();
    } else if (!_isPaused) {
      _startTimer();
      _showNewPhotosIfWaiting();
    }
  }

  List<PhotoAction> _photoActions(PhotoEntry photo) {
    final l10n = AppLocalizations.of(context)!;
    final slide = _slides.last;
    final isPaired = _isPairedSlide(slide);
    final aspectRatio = slide.aspectRatioOf(photo);
    final isFilled =
        _fitOf(slide, photo, context.read<ConfigProvider>()) == PhotoFit.fill;
    return [
      if (isPaired
          ? canChoosePairFit(
              aspectRatio: aspectRatio,
              cellSize: photoPairCellSize(_screenSize!),
            )
          : canChoosePhotoFit(
              aspectRatio: aspectRatio,
              screenSize: _screenSize!,
            ))
        PhotoAction(
          icon: isFilled ? Icons.fullscreen_exit : Icons.fullscreen,
          label: isFilled ? l10n.showWholePhoto : l10n.fillScreen,
          onSelected: () => _togglePhotoFit(slide, photo),
        ),
      if (!context.read<PhotoService>().isReviewing)
        PhotoAction(
          icon: Icons.photo_library_outlined,
          label: l10n.reviewNewPhotos,
          onSelected: _startReview,
        ),
      if (context.read<PhotoService>().canReceivePhotos)
        PhotoAction(
          icon: Icons.qr_code_2,
          label: l10n.addPhotos,
          onSelected: _openAddPhotos,
        ),
      if (context.read<PhotoService>().canDeletePhotos)
        PhotoAction(
          icon: Icons.delete_outline,
          label: l10n.deletePhoto,
          onSelected: () => _deletePhoto(photo),
        ),
    ];
  }

  Future<void> _deletePhoto(PhotoEntry photo) async {
    if (!mounted) return;
    final service = context.read<PhotoService>();
    final confirmed = await confirmPhotoDeletion(
      context,
      photo,
      screenSize: _photoAreaSize(isPaired: _isPairedSlide(_slides.last)),
    );
    if (!confirmed) return;

    final deleted = await service.deletePhoto(photo);
    if (deleted || !mounted) return;
    final scale = SettingsScale.factorFor(MediaQuery.sizeOf(context));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context)!.deletePhotoFailed,
          style: TextStyle(fontSize: 26 * scale),
        ),
        duration: const Duration(seconds: 10),
      ),
    );
  }

  /// Shows the QR code for sending photos from a phone, and then the photos
  /// that were sent, if the user wants to look through them.
  Future<void> _openAddPhotos() async {
    if (!mounted) return;
    final review = await Navigator.of(context).push(
      MaterialPageRoute<Set<String>>(builder: (context) => const AddPhotosScreen()),
    );
    if (review != null) await _startReview(only: review);
  }

  void _openSettings() {
    // Too easy to hit by accident while moving photos
    if (context.read<PhotoService>().isReviewing) return;
    _stopTimer(); // Stop auto-advance while in settings
    _releasePrepared(); // The settings may change what comes next
    
    Navigator.of(context).push(
      MaterialPageRoute<SettingsResult>(
        builder: (context) => const SettingsScreen(),
      ),
    ).then((result) async {
      // Restore immersive mode after returning from settings
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      
      // Re-apply configured screen orientation
      final config = context.read<ConfigProvider>();
      SystemChrome.setPreferredOrientations(_getDeviceOrientations(config.screenOrientation));
      
      if (result == SettingsResult.addPhotos) {
        await _openAddPhotos();
        if (!mounted) return;
      }
      
      // Restart timer when returning from settings
      _startTimer();
      _showNewPhotosIfWaiting();
    });
  }

  Future<void> _transitionTo(PhotoEntry photo, {SlideDirection? slideDirection}) async {
    // Increment transaction ID - this invalidates any pending transitions
    final myTransitionId = ++_transitionId;
    
    // Ensure we have screen size (might not be available on first call)
    if (_screenSize == null) {
      // Fallback: use a reasonable default until MediaQuery is available
      _screenSize = const Size(1920, 1080);
    }
    
    final partner = await _findPartner(photo);
    if (!mounted || myTransitionId != _transitionId) return;
    // Load the pictures before starting the transition
    final pictures = await _loadPictures(
      photo,
      partner,
      isNeeded: () => mounted && myTransitionId == _transitionId,
    );
    if (pictures.hasFailed) {
      // Deleted since the last scan - keep showing the current one
      if (!photo.file.existsSync()) return;
      if (photo.isVideo || isHeicFile(photo.file.path)) {
        // This device can't show it, so go on with something else
        if (!mounted || myTransitionId != _transitionId) return;
        final next = context.read<PhotoService>().replaceUnplayable(
          photo,
          backwards: slideDirection == SlideDirection.left,
        );
        if (next == null || next.file.path == _currentPhoto?.file.path) {
          setState(() => _isLoading = false);
          return;
        }
        return _transitionTo(next, slideDirection: slideDirection);
      }
      // Continue anyway - the image might still load
    }

    // Check if this transition is still valid (not superseded by a newer one)
    if (!mounted || myTransitionId != _transitionId) {
      return; // A newer transition was started, abort this one
    }

    // Force all existing slides to 100% opacity immediately
    // This ensures that if a slide is mid-animation, it becomes fully visible
    // so the new slide can cleanly fade in over it.
    for (var slide in _slides) {
      if (slide.controller.isAnimating) {
        slide.controller.stop();
      }
      slide.controller.value = 1.0;
    }

    // Create controller for new slide
    // Slide animation is faster (300ms) than fade (configurable)
    final config = context.read<ConfigProvider>();
    final duration = slideDirection != null
        ? const Duration(milliseconds: 300)
        : Duration(milliseconds: config.transitionDurationMs);
    
    final controller = AnimationController(
      vsync: this,
      duration: duration,
    );

    final newItem = _SlideItem(
      photo: photo,
      aspectRatio: pictures.aspectRatio,
      partner: pictures.partner,
      partnerAspectRatio: pictures.partnerAspectRatio,
      isHalf: pictures.isHalf,
      controller: controller,
      slideDirection: slideDirection,
    );

    setState(() {
      _isLoading = false;
      _currentPhoto = photo;
      _slides.add(newItem);
      _locationNames.clear();
    });
    // Log EXIF metadata when displaying a photo
    _logPhotoMetadata(photo);
    if (newItem.partner != null) _logPhotoMetadata(newItem.partner!);
    // Count from now on, and not by what was shown before
    if (_timer != null) _startTimer();

    // Start animation
    controller.forward().then((_) {
      // When finished, remove all slides below this one to save memory
      if (mounted && _slides.contains(newItem)) {
        setState(() {
          while (_slides.first != newItem) {
            _disposeSlide(_slides.removeAt(0));
          }
          newItem.isSettled = true;
        });
        _updateVideo();
        _prepareNextSlide();
      }
    });
  }

  /// Loads EXIF metadata lazily and logs it
  Future<void> _logPhotoMetadata(PhotoEntry photo) async {
    final config = context.read<ConfigProvider>();
    
    // Load EXIF data lazily if not already loaded
    if (!photo.exifLoaded) {
      try {
        final metadataProvider = context.read<MetadataProvider>();
        final exif = await metadataProvider.getExifMetadata(photo.file);
        photo.setExifMetadata(
          captureDate: exif.captureDate,
          latitude: exif.location?.latitude,
          longitude: exif.location?.longitude,
        );
        // Trigger rebuild to show updated EXIF data in overlay
        if (mounted) setState(() {});
      } catch (e) {
        _log.warning('Failed to load EXIF for ${photo.file.path}: $e');
        photo.setExifMetadata(); // Mark as loaded (with no data)
      }
    }
    
    final fileName = photo.file.path.split('/').last;
    final buffer = StringBuffer('Displaying: $fileName');
    
    buffer.write(' | File date: ${photo.date}');
    
    if (photo.hasCaptureDate) {
      buffer.write(' | Capture date: ${photo.captureDate}');
    }
    
    if (photo.hasLocation) {
      buffer.write(' | GPS: (${photo.latitude!.toStringAsFixed(4)}, ${photo.longitude!.toStringAsFixed(4)})');
      
      // Reverse geocode only if enabled in settings
      if (config.geocodingEnabled) {
        _geocodingService.getLocationName(photo.latitude!, photo.longitude!).then((location) {
          if (location != null) {
            _log.info('Location: $location');
            // Update UI with location name
            if (mounted && _photosOnScreen.contains(photo)) {
              setState(() => _locationNames[photo.file.path] = location);
            }
          }
        });
      }
    }
    
    _log.info(buffer.toString());
  }

  /// The second photo to show next to [photo], if there is one
  Future<PhotoEntry?> _findPartner(PhotoEntry photo) async {
    final isPairing = context.read<ConfigProvider>().pairPortraitPhotos &&
        canPairOnScreen(_screenSize!);
    return isPairing ? context.read<PhotoService>().partnerFor(photo) : null;
  }

  /// Loads everything that a slide with [photo], and with [partner] if there is
  /// one, needs to appear at once. Stops early if it [isNeeded] no more. With
  /// [keepIn] the images stay in memory until that is released.
  ///
  /// The result has no partner if its picture can't be loaded. The photo is
  /// shown alone then.
  Future<_SlidePictures> _loadPictures(
    PhotoEntry photo,
    PhotoEntry? partner, {
    required bool Function() isNeeded,
    _PreparedSlide? keepIn,
  }) async {
    double? partnerAspectRatio;
    if (partner != null) {
      try {
        // One after the other, to need less memory at the same time
        partnerAspectRatio = await _loadPicture(
          partner,
          isPaired: true,
          isNeeded: isNeeded,
          keepIn: keepIn,
        );
      } catch (e) {
        print('Failed to preload second image: $e');
        partner.unplayable = true;
        partner = null;
      }
    }
    double? aspectRatio;
    var hasFailed = false;
    // The shape is known by now, because a partner was looked for
    final isHalf = partner == null && _isShownAsHalf(photo);
    if (isNeeded()) {
      try {
        aspectRatio = await _loadPicture(
          photo,
          isPaired: partner != null || isHalf,
          isNeeded: isNeeded,
          keepIn: keepIn,
        );
      } catch (e) {
        print('Failed to preload image: $e');
        hasFailed = true;
      }
    }
    return (
      aspectRatio: aspectRatio,
      partner: partner,
      partnerAspectRatio: partnerAspectRatio,
      isHalf: isHalf,
      hasFailed: hasFailed,
    );
  }

  /// Decodes a photo and its blurred background, if it will need one. Returns
  /// the aspect ratio.
  Future<double> _loadPicture(
    PhotoEntry photo, {
    required bool isPaired,
    required bool Function() isNeeded,
    _PreparedSlide? keepIn,
  }) async {
    // Use ResizeImage for faster decoding on slower devices
    final imageProvider = PhotoSlide.createOptimizedProvider(
      photo.file,
      _photoAreaSize(isPaired: isPaired),
    );
    final aspectRatio = await _preloadImage(imageProvider, keepIn: keepIn);
    photo.aspectRatio = aspectRatio;
    if (!isNeeded()) return aspectRatio;

    // Have the blurred background ready too, so that it doesn't pop in late
    final config = context.read<ConfigProvider>();
    final fit = _fitFor(photo, aspectRatio, config, isPaired: isPaired);
    if (config.blurBorders && fit == PhotoFit.whole) {
      try {
        await _preloadImage(BlurredBackdropImage(imageProvider), keepIn: keepIn);
      } catch (e) {
        print('Failed to prepare blurred background: $e');
      }
    }
    return aspectRatio;
  }

  PhotoFit _automaticFitFor(
    double? aspectRatio,
    ConfigProvider config, {
    required bool isPaired,
  }) =>
      isPaired
          ? automaticPairFit(
              aspectRatio: aspectRatio,
              cellSize: photoPairCellSize(_screenSize!),
            )
          : automaticPhotoFit(
              aspectRatio: aspectRatio,
              screenSize: _screenSize!,
              fillLandscape: config.fillLandscapePhotos,
            );

  /// How a photo is shown: as chosen for this photo, or else as set for all
  PhotoFit _fitFor(
    PhotoEntry photo,
    double? aspectRatio,
    ConfigProvider config, {
    required bool isPaired,
  }) {
    final automatic = _automaticFitFor(aspectRatio, config, isPaired: isPaired);
    final chosen = config.getPhotoFit(
      photo.file.path,
      isPortraitAlone: !isPaired && isPortraitPhoto(aspectRatio),
    );
    return chosen ?? automatic;
  }

  PhotoFit _fitOf(_SlideItem slide, PhotoEntry photo, ConfigProvider config) =>
      _fitFor(
        photo,
        slide.aspectRatioOf(photo),
        config,
        isPaired: _isPairedSlide(slide),
      );

  bool _canMove(_SlideItem slide, PhotoEntry photo, ConfigProvider config) =>
      hiddenPhotoHeight(
        aspectRatio: slide.aspectRatioOf(photo),
        area: _photoAreaSize(isPaired: _isPairedSlide(slide)),
        fit: _fitOf(slide, photo, config),
      ) >
      0;

  /// Switches one photo between filling the screen and being shown whole
  Future<void> _togglePhotoFit(_SlideItem slide, PhotoEntry photo) async {
    if (!mounted) return;
    final config = context.read<ConfigProvider>();
    final automatic = _automaticFitFor(
      slide.aspectRatioOf(photo),
      config,
      isPaired: _isPairedSlide(slide),
    );
    final fit = _fitOf(slide, photo, config) == PhotoFit.fill
        ? PhotoFit.whole
        : PhotoFit.fill;
    setState(() {
      // Without a choice of its own the photo follows the setting again
      config.setPhotoFit(
        photo.file.path,
        fit == automatic ? null : fit,
        isPortraitAlone: _isPortraitAlone(slide, photo),
      );
    });
    await config.save();
  }

  /// Preloads an image, waits for it to be fully decoded and returns its
  /// aspect ratio (as displayed, with the EXIF rotation applied).
  /// With [keepIn] the image stays in memory until that is released.
  Future<double> _preloadImage(
    ImageProvider provider, {
    _PreparedSlide? keepIn,
  }) {
    final completer = Completer<double>();
    final stream = provider.resolve(ImageConfiguration.empty);
    keepIn?.keep(stream);
    late ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        completer.complete(info.image.width / info.image.height);
        info.dispose();
        stream.removeListener(listener);
      },
      onError: (error, stackTrace) {
        completer.completeError(error, stackTrace);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  @override
  void dispose() {
    // Remove lifecycle observer
    WidgetsBinding.instance.removeObserver(this);
    
    // Remove config listener
    try {
      context.read<ConfigProvider>().removeListener(_onConfigChanged);
    } catch (e) {
      // Ignore if context is already disposed
    }
    
    // Stop Keep Alive service if it was running
    KeepAliveService.stopService();
    
    _timer?.cancel();
    _reviewTimer?.cancel();
    _photosSubscription?.cancel();
    _scheduleSubscription?.cancel();
    _scheduleTimer?.cancel();
    _slides.forEach(_disposeSlide);
    _releasePrepared();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Cache screen size for optimized image loading
    // IMPORTANT: Use physical pixels (multiply by devicePixelRatio)
    final mediaQuerySize = MediaQuery.of(context).size;
    final devicePixelRatio = MediaQuery.of(context).devicePixelRatio;
    final physicalSize = Size(
      mediaQuerySize.width * devicePixelRatio,
      mediaQuerySize.height * devicePixelRatio,
    );
    if (_screenSize != physicalSize) {
      if (kDebugMode) {
        print('Screen size changed: ${_screenSize?.width?.toInt()}x${_screenSize?.height?.toInt()} -> ${physicalSize.width.toInt()}x${physicalSize.height.toInt()} (logical: ${mediaQuerySize.width.toInt()}x${mediaQuerySize.height.toInt()}, dpr: $devicePixelRatio)');
      }
      _screenSize = physicalSize;
      _limitImageCache(physicalSize);
    }
    final config = context.watch<ConfigProvider>();
    
    // React to schedule config changes
    _updateDisplaySchedule(config);
    
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_slides.isEmpty) {
      return Scaffold(
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _openSettings,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.photo_library_outlined, size: 64, color: Colors.white54),
                SizedBox(height: 16),
                Text(
                  AppLocalizations.of(context)!.noPhotosFound,
                  style: TextStyle(color: Colors.white, fontSize: 20),
                ),
                SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context)!.tapCenterToOpenSettings,
                  style: TextStyle(color: Colors.white54, fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final partner = _partnerOf(_slides.last);
    final service = context.read<PhotoService>();
    return Scaffold(
      body: Listener(
        onPointerDown: (_) => _restartReviewTimer(),
        child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Content Layer (Custom Stack)
          ..._slides.map((slide) {
            final child = _buildSlide(slide, config);
            
            // Use slide animation for manual navigation, fade for auto-advance
            if (slide.slideDirection != null) {
              // Slide from right (next) or left (previous)
              final beginOffset = slide.slideDirection == SlideDirection.right
                  ? const Offset(1.0, 0.0)  // Start from right
                  : const Offset(-1.0, 0.0); // Start from left
              
              return SlideTransition(
                position: Tween<Offset>(
                  begin: beginOffset,
                  end: Offset.zero,
                ).animate(CurvedAnimation(
                  parent: slide.controller,
                  curve: Curves.easeOutCubic,
                )),
                child: child,
              );
            } else {
              // Fade transition for auto-advance
              return FadeTransition(
                opacity: slide.controller,
                child: child,
              );
            }
          }).toList(),

          // 2. Clock Overlay
          if (config.showClock)
            ClockOverlay(
              key: ValueKey('clock_${config.clockSize}_${config.clockPosition}'),
              size: config.clockSize,
              position: config.clockPosition,
            ),

          // 3. Photo Info Overlay
          // Comments were written to be seen, so they don't depend on the setting
          if (_currentPhoto != null &&
              (config.showPhotoInfo ||
                  _photosOnScreen.any(
                    (p) => config.getPhotoComment(p.file.path) != null,
                  )))
            _sideBySide([
              for (final photo in _photosOnScreen)
                PhotoInfoOverlay(
                  key: ValueKey('photo_info_${photo.file.path}_${config.photoInfoPosition}_${config.photoInfoSize}_${config.photoInfoFont.name}'),
                  photo: photo,
                  position: config.photoInfoPosition,
                  size: config.photoInfoSize,
                  locationName: config.geocodingEnabled
                      ? _locationNames[photo.file.path]
                      : null,
                  font: config.photoInfoFont,
                  comment: config.getPhotoComment(photo.file.path),
                  showDetails: config.showPhotoInfo,
                ),
            ]),

          // Shows which photo of a pair the open menu is about
          if (_menuPhoto != null && _photosOnScreen.length > 1)
            _sideBySide([
              for (final photo in _photosOnScreen)
                ColoredBox(
                  color: photo == _menuPhoto
                      ? Colors.transparent
                      : Colors.black54,
                ),
            ]),

          // 4. Touch Layer (on top, invisible unless zoomed)
          // The key keeps its state when other layers come and go
          Positioned.fill(
            key: const ValueKey('touch_layer'),
            child: PhotoZoomLayer(
              photo: _slides.last.photo,
              screenSize: _photoAreaSize(isPaired: _isPairedSlide(_slides.last)),
              isHalf: partner == null && _isPairedSlide(_slides.last),
              fit: _fitOf(_slides.last, _slides.last.photo, config),
              partner: partner,
              partnerFit: partner == null
                  ? PhotoFit.whole
                  : _fitOf(_slides.last, partner, config),
              position: _positionOf(_slides.last, _slides.last.photo, config),
              partnerPosition:
                  partner == null ? 0 : _positionOf(_slides.last, partner, config),
              onMoveStart: _onMoveStart,
              onMove: _onMove,
              onMoveEnd: _onMoveEnd,
              onNext: () => _manualNavigation(true),
              onPrevious: () => _manualNavigation(false),
              onOpenSettings: _openSettings,
              onLongPress: _openPhotoMenu,
              onZoomStart: _onZoomStart,
              onZoomEnd: _onZoomEnd,
            ),
          ),
          
          // 5. What the user needs while looking through the new photos
          if (service.isReviewing)
            PhotoReviewBar(
              arrival: service.arrivalOf(_slides.last.photo),
              isLast: service.peekNextPhoto() == null,
              canMove: _photosOnScreen.any(
                (photo) => _canMove(_slides.last, photo, config),
              ),
              onDone: _endReview,
            ),

          // 6. Black overlay when display is "off" (for LCD displays)
          // Uses IgnorePointer so touch events pass through to the layer below
          if (_isDisplayOff)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(color: Colors.black),
              ),
            ),
        ],
        ),
      ),
    );
  }

  /// Flutter keeps up to 100 MB of images that were shown before. The current,
  /// the next and the previous photo are enough, and a small frame needs the
  /// memory for other things.
  void _limitImageCache(Size screenSize) {
    final side = PhotoSlide.decodeSize(screenSize);
    PaintingBinding.instance.imageCache.maximumSizeBytes =
        min(3 * side * side * 4, 100 << 20);
  }

  Widget _buildSlide(_SlideItem slide, ConfigProvider config) {
    final partner = _partnerOf(slide);
    final isPaired = _isPairedSlide(slide);
    final areaSize = _photoAreaSize(isPaired: isPaired);
    final photos = _sideBySide([
      for (final photo in [slide.photo, if (partner != null) partner])
        PhotoSlide(
          key: ValueKey(photo.file.path),
          photo: photo,
          screenSize: areaSize,
          blurBorders: config.blurBorders,
          fit: _fitOf(slide, photo, config),
          position: _positionOf(slide, photo, config),
          video: slide.video,
        ),
    ], gapColor: Colors.black);
    if (!isPaired || partner != null) return photos;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: SizedBox(
          width: areaSize.width / MediaQuery.devicePixelRatioOf(context),
          child: photos,
        ),
      ),
    );
  }

  /// Gives each of two [children] its half of the screen, or all of it to one
  Widget _sideBySide(List<Widget> children, {Color? gapColor}) {
    if (children.length == 1) return children.single;
    final gap = photoPairGap / MediaQuery.devicePixelRatioOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: children.first),
        SizedBox(
          width: gap,
          child: gapColor == null ? null : ColoredBox(color: gapColor),
        ),
        Expanded(child: children.last),
      ],
    );
  }

  /// Initialize Keep Alive service based on config
  Future<void> _initKeepAliveService() async {
    final config = context.read<ConfigProvider>();
    if (config.keepAliveEnabled) {
      await KeepAliveService.startService();
    }
    
    // Listen to config changes to start/stop service
    config.addListener(_onConfigChanged);
  }

  /// Handle config changes for Keep Alive service
  void _onConfigChanged() {
    final config = context.read<ConfigProvider>();
    final shouldRun = config.keepAliveEnabled;
    
    // Start or stop service based on config
    if (shouldRun) {
      KeepAliveService.startService();
    } else {
      KeepAliveService.stopService();
    }
  }
}

/// Keeps the images of a slide in memory until the slide is shown.
class _PreparedSlide {
  _PreparedSlide(this.photo, this.screenSize);

  final PhotoEntry photo;
  PhotoEntry? partner;
  final Size screenSize;
  final List<ImageStream> _streams = [];
  final _listener = ImageStreamListener(
    (info, _) => info.dispose(),
    onError: (_, _) {}, // Reported to whoever loads the image
  );
  bool isReleased = false;

  void keep(ImageStream stream) {
    stream.addListener(_listener);
    _streams.add(stream);
  }

  void release() {
    isReleased = true;
    for (final stream in _streams) {
      stream.removeListener(_listener);
    }
    _streams.clear();
  }
}

/// What [_SlideshowScreenState._loadPictures] found out about a slide.
typedef _SlidePictures = ({
  double? aspectRatio,
  PhotoEntry? partner,
  double? partnerAspectRatio,
  bool isHalf,
  bool hasFailed,
});

class _SlideItem {
  final PhotoEntry photo;
  final double? aspectRatio; // Width / height, null if the photo is unreadable

  // The second portrait photo if this slide is a pair
  final PhotoEntry? partner;
  final double? partnerAspectRatio;

  // A single portrait photo that is shown as it would be in a pair
  final bool isHalf;

  final AnimationController controller;
  final SlideDirection? slideDirection; // null = fade, left/right = slide

  // The transition is over and no other slide is left. Videos start only then,
  // so that they run smoothly. Until then their first frame is shown.
  bool isSettled = false;
  SlideVideo? video;

  _SlideItem({
    required this.photo,
    required this.aspectRatio,
    this.partner,
    this.partnerAspectRatio,
    this.isHalf = false,
    required this.controller,
    this.slideDirection,
  });

  double? aspectRatioOf(PhotoEntry photo) =>
      identical(photo, partner) ? partnerAspectRatio : aspectRatio;
}

/// Direction for slide animation
enum SlideDirection { left, right }
