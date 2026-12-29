import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../l10n/app_localizations.dart';
import '../dialogs/folder_picker_dialog.dart';
import '../dialogs/update_dialog.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import '../../domain/interfaces/config_provider.dart';
import '../../domain/interfaces/photo_repository.dart';
import '../../domain/interfaces/storage_provider.dart';
import '../../domain/interfaces/sync_provider.dart';
import '../../domain/models/photo_info_font.dart';
import '../../domain/models/slide_duration.dart';
import '../../domain/models/photo_order.dart';
import '../../infrastructure/repositories/hybrid_photo_repository.dart';
import '../../infrastructure/services/photo_service.dart';
import '../../infrastructure/services/native_updater_service.dart';
import '../../infrastructure/services/update_service.dart';
import '../../infrastructure/services/webdav_source_config.dart';
import '../../infrastructure/services/webdav_sync_service.dart';
import '../../infrastructure/services/autostart_service.dart';
import '../../infrastructure/services/native_screen_control_service.dart';
import '../../infrastructure/services/keep_alive_service.dart';
import 'package:permission_handler/permission_handler.dart';
import '../widgets/settings_controls.dart';
import '../widgets/slideshow_preview.dart';

const PermissionRequestOption _devicePhotoPermissionRequest =
    PermissionRequestOption(
      androidPermission: AndroidPermission(
        type: RequestType.image,
        mediaLocation: false,
      ),
    );

/// What the user wants to do after leaving the settings.
enum SettingsResult { addPhotos }

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      Theme(data: settingsTheme(), child: const _SettingsView());
}

enum _Section {
  slideshow(Icons.slideshow),
  source(Icons.folder_outlined),
  overlays(Icons.schedule),
  night(Icons.nightlight_outlined),
  device(Icons.tablet_android);

  const _Section(this.icon);

  final IconData icon;
}

class _SettingsView extends StatefulWidget {
  const _SettingsView();

  @override
  State<_SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<_SettingsView> with WidgetsBindingObserver {
  static const TimeOfDay _defaultFridaySaturdayNightStartTime = TimeOfDay(
    hour: 23,
    minute: 0,
  );

  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  _Section _section = _Section.slideshow;
  bool _isClosing = false;
  Future<void> _pendingWrite = Future.value();

  late int _slideDurationSeconds;
  late double _transitionDurationSeconds;
  late PhotoOrder _photoOrder;
  late bool _photoOrderReversed;
  late bool _blurBorders;
  late bool _fillLandscapePhotos;
  late bool _pairPortraitPhotos;
  late bool _showNewPhotosFirst;
  late int _newPhotoDurationSeconds;
  late String _syncType;
  late TextEditingController _nextcloudUrlController;
  late WebDavAuthMode _webdavAuthMode;
  late TextEditingController _webdavUserController;
  late TextEditingController _webdavPasswordController;
  late bool _webdavAllowInvalidCertificate;
  late int _syncIntervalMinutes;
  late bool _deleteOrphanedFiles;
  late bool _autostartOnBoot;
  late bool _keepAliveEnabled;
  late bool _autoUpdateEnabled;
  late bool _autoUpdateSilent;
  bool _isSearchingUpdates = false;
  bool _isDeviceOwner = false;
  
  // Clock settings
  late bool _showClock;
  late String _clockSize;
  late String _clockPosition;
  
  // Photo info settings
  late bool _showPhotoInfo;
  late String _photoInfoPosition;
  late String _photoInfoSize;
  late bool _geocodingEnabled;
  late PhotoInfoFont _photoInfoFont;
  
  // Display schedule settings
  late bool _scheduleEnabled;
  late TimeOfDay _dayStartTime;
  late TimeOfDay _nightStartTime;
  TimeOfDay? _fridaySaturdayNightStartTime;
  TimeOfDay? _lastFridaySaturdayNightStartTime;
  late bool _useNativeScreenOff;
  bool _deviceAdminEnabled = false;
  
  // Screen orientation setting
  late String _screenOrientation;

  bool _isTestingConnection = false;
  String? _connectionTestResult;
  bool? _connectionTestSuccess;

  late WebDavFolderSyncMode _nextcloudFolderSyncMode;
  late Set<String> _selectedNextcloudFolders;
  List<WebDavFolder> _availableNextcloudFolders = [];
  // Number of locally synced images per folder path (relative). Used to show
  // "synced / total" in the picker.
  Map<String, int> _localFolderImageCounts = const {};
  bool _isLoadingNextcloudFolders = false;
  String? _nextcloudFolderLoadError;
  
  // Local folder path
  late String _localFolderPath;
  String _defaultFolderPath = '';
  String _appVersion = '';
  
  // Device photos album selection (Android only)
  List<AssetPathEntity> _availableAlbums = [];
  String? _selectedAlbumId;
  bool _isLoadingAlbums = false;
  
  // Track original values to detect changes
  late String _originalSyncType;
  late WebDavSourceConfig _originalWebDavSourceConfig;
  
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    // Exit immersive mode to show status bar and navigation
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
    );
    
    // Allow all orientations in settings for easier configuration
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    
    final config = context.read<ConfigProvider>();
    _slideDurationSeconds = config.slideDurationSeconds;
    _transitionDurationSeconds = (config.transitionDurationMs / 1000.0).clamp(0.5, 5.0);
    _photoOrder = config.photoOrder;
    _photoOrderReversed = config.photoOrderReversed;
    _blurBorders = config.blurBorders;
    _fillLandscapePhotos = config.fillLandscapePhotos;
    _pairPortraitPhotos = config.pairPortraitPhotos;
    _showNewPhotosFirst = config.showNewPhotosFirst;
    _newPhotoDurationSeconds = config.newPhotoDurationSeconds;
    // Without a sync source: local_folder if a folder is set, otherwise
    // app_folder on Android, local_folder on Desktop
    final hasCustomFolder = config.customPhotoPath?.isNotEmpty ?? false;
    final defaultSyncType =
        _isAndroid && !hasCustomFolder ? 'app_folder' : 'local_folder';
    _syncType = config.activeSourceType.isEmpty ? defaultSyncType : config.activeSourceType;
    _localFolderPath = config.customPhotoPath ?? '';
    _syncIntervalMinutes = config.syncIntervalMinutes;
    _deleteOrphanedFiles = config.deleteOrphanedFiles;
    _autostartOnBoot = config.autostartOnBoot;
    _keepAliveEnabled = config.keepAliveEnabled;
    _autoUpdateEnabled = config.autoUpdateEnabled;
    _autoUpdateSilent = config.autoUpdateSilent;
    if (Platform.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final isOwner = await const NativeUpdaterService().isDeviceOwner();
        if (mounted) {
          setState(() => _isDeviceOwner = isOwner);
        }
      });
    }
    _showClock = config.showClock;
    _clockSize = config.clockSize;
    _clockPosition = config.clockPosition;
    
    // Photo info settings
    _showPhotoInfo = config.showPhotoInfo;
    _photoInfoPosition = config.photoInfoPosition;
    _photoInfoSize = config.photoInfoSize;
    _geocodingEnabled = config.geocodingEnabled;
    _photoInfoFont = config.photoInfoFont;
    
    // Display schedule settings
    _scheduleEnabled = config.scheduleEnabled;
    _dayStartTime = TimeOfDay(hour: config.dayStartHour, minute: config.dayStartMinute);
    _nightStartTime = TimeOfDay(hour: config.nightStartHour, minute: config.nightStartMinute);
    final fridaySaturdayNightStartHour = config.fridaySaturdayNightStartHour;
    final fridaySaturdayNightStartMinute = config.fridaySaturdayNightStartMinute;
    _fridaySaturdayNightStartTime =
        fridaySaturdayNightStartHour != null && fridaySaturdayNightStartMinute != null
        ? TimeOfDay(
            hour: fridaySaturdayNightStartHour,
            minute: fridaySaturdayNightStartMinute,
          )
        : null;
    _lastFridaySaturdayNightStartTime = _fridaySaturdayNightStartTime;
    _useNativeScreenOff = config.useNativeScreenOff;
    
    // Screen orientation
    _screenOrientation = config.screenOrientation;
    
    // Check Device Admin status
    _checkDeviceAdmin();
    
    final nextcloudConfig = WebDavSourceConfig.fromMap(
      config.getSourceConfig('nextcloud_link'),
    );
    _nextcloudUrlController = TextEditingController(
      text: nextcloudConfig.url,
    );
    _webdavAuthMode = nextcloudConfig.authMode;
    _webdavUserController = TextEditingController(text: nextcloudConfig.username);
    _webdavPasswordController = TextEditingController(
      text: nextcloudConfig.password,
    );
    _webdavAllowInvalidCertificate = nextcloudConfig.allowInvalidCertificate;
    _nextcloudFolderSyncMode = nextcloudConfig.folderSyncMode;
    _selectedNextcloudFolders = {...nextcloudConfig.normalizedSelectedFolders};
    // Restore the cached folder tree so the picker renders offline (no connection).
    // Fall back to the already-selected folders for configs saved before the
    // cache existed, so previously subscribed folders still show up offline.
    final cachedFileCounts = <String, int>{
      for (final folder in nextcloudConfig.cachedFolders)
        WebDavSourceConfig.normalizeFolderPath(folder.path): folder.fileCount,
    };
    final knownFolderPaths = <String>{
      ...cachedFileCounts.keys,
      ..._selectedNextcloudFolders,
    };
    _availableNextcloudFolders = (knownFolderPaths.toList()..sort())
        .map(
          (path) => WebDavFolder.fromPath(
            path,
            fileCount: cachedFileCounts[path] ?? 0,
          ),
        )
        .toList(growable: false);
    
    // Store original values for comparison on save
    _originalSyncType = _syncType;
    _originalWebDavSourceConfig = nextcloudConfig;
    
    // Load saved album selection for device_photos mode
    final devicePhotosConfig = config.getSourceConfig('device_photos');
    _selectedAlbumId = devicePhotosConfig['albumId'] as String?;
    
    // If device_photos is active, auto-load albums (permission already granted)
    if (_syncType == 'device_photos') {
      // Use post-frame callback to avoid calling setState during build
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadDeviceAlbums();
      });
    }

    if (_syncType == 'nextcloud_link' &&
        nextcloudConfig.url.isNotEmpty &&
        _nextcloudFolderSyncMode == WebDavFolderSyncMode.selectedFolders) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _refreshLocalFolderImageCounts();
        _loadAvailableNextcloudFolders();
      });
    }
    
    // Load default folder path async
    _loadDefaultFolderPath();
    _loadAppVersion();
  }
  
  Future<void> _loadDefaultFolderPath() async {
    // Get the actual default directory (not custom path)
    // We need to compute it the same way StorageProvider does
    Directory? baseDir;
    String subDirName = 'photos'; // Default for Android/Sandbox

    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      // On Desktop, use a distinct folder name in Documents
      baseDir = await getApplicationDocumentsDirectory();
      subDirName = 'OpenPhotoFrame';
    } else if (Platform.isAndroid) {
      baseDir = await getExternalStorageDirectory();
    }
    
    baseDir ??= await getApplicationDocumentsDirectory();

    final dir = Directory('${baseDir.path}/$subDirName');
    
    if (mounted) {
      setState(() {
        _defaultFolderPath = dir.path;
      });
    }
  }

  Future<void> _loadAppVersion() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final version = packageInfo.version.trim();

    if (mounted) {
      setState(() {
        _appVersion = version;
      });
    }
  }
  
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nextcloudUrlController.dispose();
    _webdavUserController.dispose();
    _webdavPasswordController.dispose();
    super.dispose();
  }
  
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-check Device Admin status when app resumes (e.g., after granting permission)
    if (state == AppLifecycleState.resumed) {
      _checkDeviceAdmin();
    }
  }
  
  /// Saves everything that is safe to take effect while the settings are open.
  ///
  /// The photo source and the night schedule are left out, because a half typed
  /// address would start a sync, and enabling the schedule in the evening would
  /// turn the screen off before the times are set. [_saveSettings] adds them.
  Future<void> _saveSimpleSettings() async {
    final config = context.read<ConfigProvider>();
    config.slideDurationSeconds = _slideDurationSeconds;
    config.transitionDurationMs = (_transitionDurationSeconds * 1000).round();
    config.photoOrder = _photoOrder;
    config.photoOrderReversed = _photoOrderReversed;
    config.blurBorders = _blurBorders;
    config.fillLandscapePhotos = _fillLandscapePhotos;
    config.pairPortraitPhotos = _pairPortraitPhotos;
    config.showNewPhotosFirst = _showNewPhotosFirst;
    config.newPhotoDurationSeconds = _newPhotoDurationSeconds;
    config.syncIntervalMinutes = _syncIntervalMinutes;
    config.deleteOrphanedFiles = _deleteOrphanedFiles;
    config.autostartOnBoot = _autostartOnBoot;
    config.keepAliveEnabled = _keepAliveEnabled;
    config.autoUpdateEnabled = _autoUpdateEnabled;
    config.autoUpdateSilent = _autoUpdateSilent;
    config.showClock = _showClock;
    config.clockSize = _clockSize;
    config.clockPosition = _clockPosition;
    
    // Photo info settings
    config.showPhotoInfo = _showPhotoInfo;
    config.photoInfoPosition = _photoInfoPosition;
    config.photoInfoSize = _photoInfoSize;
    config.geocodingEnabled = _geocodingEnabled;
    config.photoInfoFont = _photoInfoFont;
    
    // Screen orientation
    config.screenOrientation = _screenOrientation;
    
    // Sync autostart setting to SharedPreferences for BootReceiver
    await AutostartService.setEnabled(_autostartOnBoot);
    
    // Sync keep alive setting to SharedPreferences for WakeReceiver
    await KeepAliveService.setEnabled(_keepAliveEnabled);
    
    await _writeConfig(config);
  }

  /// Runs saves one after the other, because they share a temporary file.
  Future<void> _writeConfig(ConfigProvider config) =>
      _pendingWrite = _pendingWrite.then((_) => config.save());

  /// Updates a setting on screen and saves it right away.
  void _change(VoidCallback update) {
    setState(update);
    _saveSimpleSettings();
  }

  void _savePhotoSource(ConfigProvider config) {
    // app_folder and local_folder both use empty activeSourceType (no sync)
    final isLocalMode = _syncType == 'local_folder' || _syncType == 'app_folder';
    config.activeSourceType = isLocalMode ? '' : _syncType;
    
    // Set custom photo path for local folder mode
    if (_syncType == 'local_folder') {
      config.customPhotoPath = _localFolderPath.isNotEmpty ? _localFolderPath : null;
    } else {
      config.customPhotoPath = null;
    }
    
    if (_syncType == 'nextcloud_link') {
      final webDavConfig = _buildWebDavSourceConfig(
        url: _nextcloudUrlController.text.trim(),
      );
      config.setSourceConfig('nextcloud_link', webDavConfig.toMap());
    }
  }

  Future<void> _saveSettings() async {
    final config = context.read<ConfigProvider>();
    final photoService = context.read<PhotoService>();
    
    // Detect if sync configuration changed
    final newNextcloudUrl = _nextcloudUrlController.text.trim();
    final nextcloudConfigChanged = !_nextcloudConfigsEqual(
      _buildWebDavSourceConfig(url: newNextcloudUrl),
      _originalWebDavSourceConfig,
    );
    final newSyncSourceConfigured =
        _syncType == 'nextcloud_link' &&
        newNextcloudUrl.isNotEmpty &&
        (_syncType != _originalSyncType || nextcloudConfigChanged);
    
    _savePhotoSource(config);
    
    // Display schedule settings
    config.scheduleEnabled = _scheduleEnabled;
    config.dayStartHour = _dayStartTime.hour;
    config.dayStartMinute = _dayStartTime.minute;
    config.nightStartHour = _nightStartTime.hour;
    config.nightStartMinute = _nightStartTime.minute;
    config.fridaySaturdayNightStartHour = _fridaySaturdayNightStartTime?.hour;
    config.fridaySaturdayNightStartMinute = _fridaySaturdayNightStartTime?.minute;
    config.useNativeScreenOff = _useNativeScreenOff;
    
    await _saveSimpleSettings();
    
    // If a new sync source was configured, trigger an immediate sync
    // This runs in the background (fire-and-forget) so the user can continue
    if (newSyncSourceConfigured) {
      // Don't await - let it run in the background
      photoService.triggerSync();
    }
  }

  /// Saves and returns to the slideshow, also for the Android back button.
  Future<void> _close([SettingsResult? result]) async {
    if (_isClosing) return;
    _isClosing = true;
    final navigator = Navigator.of(context);
    try {
      await _saveSettings();
    } finally {
      navigator.pop(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final s = SettingsScale.factorFor(screen);
    // The side menu needs room for all sections and the back button
    final wide = screen.width >= 1400 * s && screen.height >= 900 * s;
    
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: SettingsScale(
        scale: s,
        child: Scaffold(
          body: SafeArea(
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: 520 * s, child: _buildSideMenu(s)),
                      Expanded(child: _buildContent(s, 72 * s)),
                    ],
                  )
                : Column(
                    children: [
                      _buildTopMenu(s),
                      Expanded(child: _buildContent(s, 24 * s)),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildSideMenu(double s) {
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: SettingsColors.panel,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 24 * s, vertical: 40 * s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(24 * s, 0, 24 * s, 24 * s),
              child: Text(
                l10n.settings,
                style: TextStyle(fontSize: 40 * s, fontWeight: FontWeight.w500),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final section in _Section.values)
                    Padding(
                      padding: EdgeInsets.only(bottom: 12 * s),
                      child: _buildSideMenuItem(section, s),
                    ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: _close,
              icon: Icon(Icons.play_arrow, size: 36 * s),
              label: Text(l10n.backToSlideshow),
              style: FilledButton.styleFrom(
                minimumSize: Size.fromHeight(SettingsScale.touch(context, 96)),
                textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: 28 * s,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSideMenuItem(_Section section, double s) {
    final selected = section == _section;
    final color = selected ? SettingsColors.accent : SettingsColors.text;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? SettingsColors.control : Colors.transparent,
        borderRadius: BorderRadius.circular(20 * s),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openSection(section),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: 116 * s),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 24 * s, vertical: 16 * s),
              child: Row(
                children: [
                  Icon(section.icon, size: 40 * s, color: color),
                  SizedBox(width: 24 * s),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _sectionTitle(section),
                          style: TextStyle(
                            fontSize: 30 * s,
                            fontWeight: FontWeight.w500,
                            color: color,
                          ),
                        ),
                        SettingsHint(_sectionSummary(section)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Menu for portrait frames and phones.
  Widget _buildTopMenu(double s) {
    return Material(
      color: SettingsColors.panel,
      child: Padding(
        padding: EdgeInsets.all(16 * s),
        child: Row(
          children: [
            IconButton(
              onPressed: _close,
              icon: Icon(Icons.arrow_back, size: 40 * s),
              tooltip: AppLocalizations.of(context)!.backToSlideshow,
            ),
            SizedBox(width: 16 * s),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SettingsChoices<_Section>(
                  selected: _section,
                  onSelected: _openSection,
                  choices: [
                    for (final section in _Section.values)
                      SettingsChoice(section, _sectionTitle(section)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openSection(_Section section) {
    FocusScope.of(context).unfocus();
    setState(() => _section = section);
  }

  String _sectionTitle(_Section section) {
    final l10n = AppLocalizations.of(context)!;
    return switch (section) {
      _Section.slideshow => l10n.sectionSlideshow,
      _Section.source => l10n.sectionPhotoSource,
      _Section.overlays => l10n.sectionClockAndPhotoInfo,
      _Section.night => l10n.sectionDisplaySchedule,
      _Section.device => l10n.sectionDevice,
    };
  }

  String _sectionSummary(_Section section) {
    final l10n = AppLocalizations.of(context)!;
    return switch (section) {
      _Section.slideshow => l10n.durationPerPhoto(
        _formatDuration(_slideDurationSeconds),
      ),
      _Section.source => switch (_syncType) {
        'device_photos' => l10n.devicePhotos,
        'nextcloud_link' => l10n.nextcloud,
        'local_folder' => l10n.localFolder,
        _ => l10n.appFolder,
      },
      _Section.overlays =>
        _showClock
            ? l10n.clockAt(_cornerLabels[_clockPosition] ?? '')
            : l10n.clockOff,
      _Section.night =>
        _scheduleEnabled
            ? l10n.timeRange(
                _formatTimeOfDay(_nightStartTime),
                _formatTimeOfDay(_dayStartTime),
              )
            : l10n.off,
      _Section.device => l10n.sectionDeviceSummary,
    };
  }

  Widget _buildContent(double s, double sidePadding) {
    final panels = switch (_section) {
      _Section.slideshow => _buildSlideshowPanels(),
      _Section.source => _buildSourcePanels(),
      _Section.overlays => _buildOverlayPanels(s),
      _Section.night => _buildNightPanels(),
      _Section.device => _buildDevicePanels(),
    };
    return ListView(
      // A new section starts at the top
      key: ValueKey(_section),
      padding: EdgeInsets.symmetric(horizontal: sidePadding, vertical: 40 * s),
      children: [
        Text(
          _sectionTitle(_section),
          style: TextStyle(fontSize: 40 * s, fontWeight: FontWeight.w500),
        ),
        for (final panel in panels) ...[SizedBox(height: 24 * s), panel],
      ],
    );
  }

  String _formatDuration(int seconds) {
    final l10n = AppLocalizations.of(context)!;
    return seconds % 60 == 0
        ? '${seconds ~/ 60} ${l10n.unitMinutes}'
        : '$seconds ${l10n.unitSeconds}';
  }

  // === Slideshow ===

  List<Widget> _buildSlideshowPanels() {
    final l10n = AppLocalizations.of(context)!;
    final narrow = MediaQuery.sizeOf(context).width < 700;
    // Keep a value from an older version that has no button of its own
    final durations = {...slideDurationChoices, _slideDurationSeconds}.toList()
      ..sort();
    final newPhotoDurations = {
      ...newPhotoDurationChoices,
      _newPhotoDurationSeconds,
    }.toList()..sort();
    
    return [
      SettingsPanel(
        children: [
          SettingsRow(
            title: l10n.slideDuration,
            stacked: true,
            control: SettingsChoices<int>(
              fill: true,
              selected: _slideDurationSeconds,
              onSelected: (value) =>
                  _change(() => _slideDurationSeconds = value),
              choices: [
                for (final seconds in durations)
                  SettingsChoice(seconds, _formatDuration(seconds)),
              ],
            ),
          ),
          SettingsRow(
            title: l10n.transitionDuration,
            control: SettingsStepper(
              value:
                  '${NumberFormat('0.0', l10n.localeName).format(_transitionDurationSeconds)} ${l10n.unitSeconds}',
              lessLabel: l10n.less,
              moreLabel: l10n.more,
              onLess: _transitionDurationSeconds > 0.5
                  ? () => _changeTransitionDuration(-0.5)
                  : null,
              onMore: _transitionDurationSeconds < 5
                  ? () => _changeTransitionDuration(0.5)
                  : null,
            ),
          ),
          SettingsRow(
            title: l10n.photoOrder,
            subtitle: switch (_photoOrder) {
              PhotoOrder.shuffle => l10n.photoOrderShuffleSubtitle,
              PhotoOrder.date => l10n.photoOrderDateSubtitle,
              PhotoOrder.name => l10n.photoOrderNameSubtitle,
              PhotoOrder.place => l10n.photoOrderPlaceSubtitle,
            },
            stacked: true,
            control: SettingsChoices<PhotoOrder>(
              fill: true,
              selected: _photoOrder,
              onSelected: (value) => _change(() {
                // Another order starts with its usual direction
                if (value != _photoOrder) _photoOrderReversed = false;
                _photoOrder = value;
              }),
              choices: [
                SettingsChoice(PhotoOrder.shuffle, l10n.photoOrderShuffle),
                SettingsChoice(PhotoOrder.date, l10n.photoOrderDate),
                SettingsChoice(PhotoOrder.name, l10n.photoOrderName),
                SettingsChoice(PhotoOrder.place, l10n.photoOrderPlace),
              ],
            ),
          ),
          if (_photoOrder.hasDirection)
            SettingsRow(
              title: l10n.photoOrderStart,
              stacked: narrow,
              control: SettingsChoices<bool>(
                fill: narrow,
                selected: _photoOrderReversed,
                onSelected: (value) =>
                    _change(() => _photoOrderReversed = value),
                choices: _photoOrder == PhotoOrder.date
                    ? [
                        SettingsChoice(false, l10n.photoOrderOldestFirst),
                        SettingsChoice(true, l10n.photoOrderNewestFirst),
                      ]
                    : [
                        SettingsChoice(false, l10n.photoOrderAToZ),
                        SettingsChoice(true, l10n.photoOrderZToA),
                      ],
              ),
            ),
          SettingsSwitchRow(
            title: l10n.showNewPhotosFirst,
            subtitle: l10n.showNewPhotosFirstSubtitle,
            value: _showNewPhotosFirst,
            onChanged: (value) => _change(() => _showNewPhotosFirst = value),
          ),
          if (_showNewPhotosFirst)
            SettingsRow(
              title: l10n.newPhotoDuration,
              stacked: narrow,
              control: SettingsChoices<int>(
                fill: narrow,
                selected: _newPhotoDurationSeconds,
                onSelected: (value) =>
                    _change(() => _newPhotoDurationSeconds = value),
                choices: [
                  for (final seconds in newPhotoDurations)
                    SettingsChoice(seconds, _formatDuration(seconds)),
                ],
              ),
            ),
          SettingsSwitchRow(
            title: l10n.fillLandscapePhotos,
            subtitle: l10n.fillLandscapePhotosSubtitle,
            value: _fillLandscapePhotos,
            onChanged: (value) => _change(() => _fillLandscapePhotos = value),
          ),
          SettingsSwitchRow(
            title: l10n.pairPortraitPhotos,
            subtitle: l10n.pairPortraitPhotosSubtitle,
            value: _pairPortraitPhotos,
            onChanged: (value) => _change(() => _pairPortraitPhotos = value),
          ),
          SettingsSwitchRow(
            title: l10n.blurBorders,
            subtitle: l10n.blurBordersSubtitle,
            value: _blurBorders,
            onChanged: (value) => _change(() => _blurBorders = value),
          ),
          SettingsRow(
            title: l10n.screenOrientation,
            stacked: true,
            control: SettingsChoices<String>(
              fill: true,
              selected: _screenOrientation,
              onSelected: (value) => _change(() => _screenOrientation = value),
              choices: [
                SettingsChoice('auto', l10n.screenOrientationAuto),
                SettingsChoice(
                  'landscapeLeft',
                  l10n.screenOrientationLandscapeLeft,
                ),
                SettingsChoice(
                  'landscapeRight',
                  l10n.screenOrientationLandscapeRight,
                ),
                SettingsChoice('portraitUp', l10n.screenOrientationPortraitUp),
                SettingsChoice(
                  'portraitDown',
                  l10n.screenOrientationPortraitDown,
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  void _changeTransitionDuration(double step) {
    _change(() {
      // Stay on half seconds
      final halves = ((_transitionDurationSeconds + step) * 2).round();
      _transitionDurationSeconds = (halves / 2).clamp(0.5, 5.0);
    });
  }

  // === Clock and photo info ===

  Map<String, String> get _cornerLabels {
    final l10n = AppLocalizations.of(context)!;
    return {
      'topLeft': l10n.positionTopLeft,
      'topRight': l10n.positionTopRight,
      'bottomLeft': l10n.positionBottomLeft,
      'bottomRight': l10n.positionBottomRight,
    };
  }

  Widget _buildSizeRow(String size, ValueChanged<String> onSelected) {
    return SettingsRow(
      title: AppLocalizations.of(context)!.size,
      control: SettingsChoices<String>(
        selected: size,
        onSelected: onSelected,
        choices: const [
          SettingsChoice('small', 'S'),
          SettingsChoice('medium', 'M'),
          SettingsChoice('large', 'L'),
        ],
      ),
    );
  }

  Widget _buildPositionRow(String position, ValueChanged<String> onSelected) {
    return SettingsRow(
      title: AppLocalizations.of(context)!.position,
      control: SettingsCornerChoices(
        labels: _cornerLabels,
        selected: position,
        onSelected: onSelected,
      ),
    );
  }

  /// A button that shows the name of the font in the font itself.
  SettingsChoice<PhotoInfoFont> _fontChoice(PhotoInfoFont font, String label) {
    return SettingsChoice(
      font,
      label,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontFamily: font.family,
            fontFeatures: font.features,
          ),
        ),
      ),
    );
  }

  List<Widget> _buildOverlayPanels(double s) {
    final l10n = AppLocalizations.of(context)!;
    final clockPanel = SettingsPanel(
      children: [
        SettingsSwitchRow(
          title: l10n.sectionClock,
          value: _showClock,
          onChanged: (value) => _change(() => _showClock = value),
        ),
        if (_showClock) ...[
          _buildSizeRow(
            _clockSize,
            (value) => _change(() => _clockSize = value),
          ),
          _buildPositionRow(
            _clockPosition,
            (value) => _change(() => _clockPosition = value),
          ),
        ],
      ],
    );
    final photoInfoPanel = SettingsPanel(
      children: [
        SettingsSwitchRow(
          title: l10n.sectionPhotoInfo,
          subtitle: l10n.showPhotoInfoSubtitle,
          value: _showPhotoInfo,
          onChanged: (value) => _change(() => _showPhotoInfo = value),
        ),
        if (_showPhotoInfo) ...[
          _buildSizeRow(
            _photoInfoSize,
            (value) => _change(() => _photoInfoSize = value),
          ),
          _buildPositionRow(
            _photoInfoPosition,
            (value) => _change(() => _photoInfoPosition = value),
          ),
          SettingsSwitchRow(
            title: l10n.resolveLocationNames,
            subtitle: l10n.resolveLocationNamesSubtitle,
            value: _geocodingEnabled,
            onChanged: (value) => _change(() => _geocodingEnabled = value),
          ),
          SettingsRow(
            title: l10n.font,
            stacked: true,
            control: SettingsChoices<PhotoInfoFont>(
              fill: true,
              selected: _photoInfoFont,
              onSelected: (value) => _change(() => _photoInfoFont = value),
              choices: [
                for (final font in PhotoInfoFont.values)
                  _fontChoice(font, font.displayName ?? l10n.fontStandard),
              ],
            ),
          ),
        ],
      ],
    );
    
    return [
      Center(
        child: SlideshowPreview(
          semanticLabel: l10n.preview,
          clockSize: _showClock ? _clockSize : null,
          clockPosition: _clockPosition,
          photoInfoSize: _showPhotoInfo ? _photoInfoSize : null,
          photoInfoPosition: _photoInfoPosition,
          showLocation: _geocodingEnabled,
          photoInfoFont: _photoInfoFont,
        ),
      ),
      LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth >= 1000 * s
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 24 * s,
                children: [
                  Expanded(child: clockPanel),
                  Expanded(child: photoInfoPanel),
                ],
              )
            : Column(
                spacing: 24 * s,
                children: [clockPanel, photoInfoPanel],
              ),
      ),
    ];
  }

  // === Night schedule ===

  List<Widget> _buildNightPanels() {
    final l10n = AppLocalizations.of(context)!;
    final fridaySaturdayNightStartTime = _fridaySaturdayNightStartTime;
    
    return [
      SettingsPanel(
        children: [
          SettingsSwitchRow(
            title: l10n.dayNightSchedule,
            subtitle: l10n.dayNightScheduleSubtitle,
            value: _scheduleEnabled,
            onChanged: (value) => setState(() => _scheduleEnabled = value),
          ),
          if (_scheduleEnabled) ...[
            _buildTimeRow(
              l10n.dayStartsAt,
              _dayStartTime,
              (time) => _dayStartTime = time,
            ),
            _buildTimeRow(
              l10n.nightStartsAt,
              _nightStartTime,
              (time) => _nightStartTime = time,
            ),
            SettingsSwitchRow(
              title: l10n.differentNightTimeOnFridaysAndSaturdays,
              value: fridaySaturdayNightStartTime != null,
              onChanged: (_) => _toggleFridaySaturdayNightOverride(),
            ),
            if (fridaySaturdayNightStartTime != null)
              _buildTimeRow(
                l10n.differentNightTimeFridaysAndSaturdays,
                fridaySaturdayNightStartTime,
                (time) {
                  _fridaySaturdayNightStartTime = time;
                  _lastFridaySaturdayNightStartTime = time;
                },
              ),
            if (_isAndroid)
              if (_deviceAdminEnabled)
                SettingsSwitchRow(
                  title: l10n.nativeScreenOff,
                  subtitle: l10n.screenLockWarning,
                  value: _useNativeScreenOff,
                  onChanged: (value) =>
                      setState(() => _useNativeScreenOff = value),
                )
              else
                SettingsRow(
                  title: l10n.nativeScreenOff,
                  subtitle: l10n.deviceAdminExplanation,
                  control: SettingsButton(
                    label: l10n.grantDeviceAdmin,
                    onPressed: _requestDeviceAdmin,
                  ),
                ),
          ],
        ],
      ),
    ];
  }

  /// Plus and minus move in quarter hours, tapping the time picks any minute.
  Widget _buildTimeRow(
    String title,
    TimeOfDay time,
    ValueChanged<TimeOfDay> onChanged,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return SettingsRow(
      title: title,
      control: SettingsStepper(
        value: _formatTimeOfDay(time),
        lessLabel: l10n.less,
        moreLabel: l10n.more,
        onLess: () => setState(() => onChanged(_stepTime(time, -1))),
        onMore: () => setState(() => onChanged(_stepTime(time, 1))),
        onValueTap: () async {
          final picked = await _pickTime(time);
          if (picked != null && mounted) setState(() => onChanged(picked));
        },
      ),
    );
  }

  /// The previous or next full quarter hour.
  TimeOfDay _stepTime(TimeOfDay time, int direction) {
    final minutes = time.hour * 60 + time.minute;
    final quarter = direction > 0
        ? minutes ~/ 15 + 1
        : (minutes / 15).ceil() - 1;
    final stepped = quarter * 15 % (24 * 60);
    return TimeOfDay(hour: stepped ~/ 60, minute: stepped % 60);
  }

  // === Device ===

  List<Widget> _buildDevicePanels() {
    final l10n = AppLocalizations.of(context)!;
    final version = _appVersion.isEmpty ? '...' : _appVersion;
    
    return [
      SettingsPanel(
        children: [
          if (_isAndroid) ...[
            SettingsSwitchRow(
              title: l10n.startOnBoot,
              subtitle: l10n.startOnBootSubtitle,
              value: _autostartOnBoot,
              onChanged: (value) => _change(() => _autostartOnBoot = value),
            ),
            SettingsSwitchRow(
              title: l10n.keepAppRunning,
              subtitle: l10n.keepAppRunningSubtitle,
              value: _keepAliveEnabled,
              onChanged: _setKeepAlive,
            ),
            SettingsSwitchRow(
              title: l10n.autoUpdateTitle,
              subtitle: '${l10n.autoUpdateSubtitle}\n${l10n.autoUpdateFdroidNote}',
              value: _autoUpdateEnabled,
              onChanged: (value) => _change(() {
                _autoUpdateEnabled = value;
                if (!value) _autoUpdateSilent = false;
              }),
            ),
            if (_autoUpdateEnabled && _isDeviceOwner)
              SettingsSwitchRow(
                title: l10n.autoUpdateSilentTitle,
                subtitle: l10n.autoUpdateSilentSubtitle,
                value: _autoUpdateSilent,
                onChanged: (value) => _change(() => _autoUpdateSilent = value),
              ),
            SettingsRow(
              title: l10n.autoUpdateSearch,
              subtitle: l10n.versionLabel(version),
              control: SettingsButton(
                label: l10n.autoUpdateCheckNow,
                onPressed: _isSearchingUpdates ? null : _searchForUpdate,
              ),
            ),
            SettingsRow(
              title: l10n.testVersions,
              subtitle: l10n.testVersionsSubtitle,
              control: SettingsButton(
                label: l10n.show,
                onPressed: _isSearchingUpdates ? null : _showTestVersions,
              ),
            ),
          ],
          SettingsRow(
            title: l10n.about,
            subtitle: l10n.aboutSubtitle(version),
            control: SettingsButton(
              label: l10n.show,
              onPressed: () => showAboutDialog(
                context: context,
                applicationName: 'Open Photo Frame',
                applicationVersion: version,
                applicationLegalese: '© 2026 Michael Wyraz',
              ),
            ),
          ),
        ],
      ),
      if (_isAndroid && _deviceAdminEnabled)
        SettingsPanel(
          children: [
            SettingsRow(
              title: l10n.deviceAdminActive,
              subtitle: l10n.deviceAdminUninstallWarning,
              control: SettingsButton(
                label: l10n.openDeviceAdminSettings,
                onPressed: _openDeviceAdminSettings,
              ),
            ),
          ],
        ),
    ];
  }

  Future<void> _setKeepAlive(bool value) async {
    if (value) {
      // Show explanation dialog before enabling
      final confirmed = await _showKeepAliveExplanation();
      if (!confirmed) return;
      
      // Check if notification permission is needed
      if (await KeepAliveService.shouldRequestNotificationPermission()) {
        final permissionGranted = await _requestNotificationPermission();
        if (!permissionGranted) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppLocalizations.of(context)!.notificationPermissionRequired),
                duration: Duration(seconds: 4),
              ),
            );
          }
          return;
        }
      }
    }
    if (mounted) _change(() => _keepAliveEnabled = value);
  }


  Future<void> _searchForUpdate() async {
    final updates = await _findUpdates();
    if (updates == null || !mounted) return;
    final update = updates.update;
    if (update == null) {
      _showMessage(AppLocalizations.of(context)!.autoUpdateUpToDate);
      return;
    }
    await showUpdateDialog(context, update, context.read<UpdateService>());
  }

  Future<void> _showTestVersions() async {
    final updates = await _findUpdates();
    if (updates == null || !mounted) return;
    if (updates.tests.isEmpty) {
      _showMessage(AppLocalizations.of(context)!.testVersionsNone);
      return;
    }
    final test = await pickTestVersion(context, updates.tests);
    if (test == null || !mounted) return;
    await showUpdateDialog(context, test, context.read<UpdateService>());
  }

  /// Returns null after telling the user that GitHub could not be reached.
  Future<AvailableUpdates?> _findUpdates() async {
    setState(() => _isSearchingUpdates = true);
    try {
      return await context.read<UpdateService>().findUpdates();
    } catch (e) {
      debugPrint('Update search failed: $e');
      if (mounted) {
        _showMessage(AppLocalizations.of(context)!.updateSearchFailed);
      }
      return null;
    } finally {
      if (mounted) setState(() => _isSearchingUpdates = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  List<Widget> _buildSourcePanels() {
    final l10n = AppLocalizations.of(context)!;
    return [
      SettingsPanel(
        children: [
          _buildSourceRow(
            'local_folder',
            l10n.localFolder,
            l10n.localFolderSubtitle,
          ),
          if (_isAndroid) ...[
            _buildSourceRow(
              'device_photos',
              l10n.devicePhotos,
              l10n.devicePhotosSubtitle,
            ),
            _buildSourceRow(
              'app_folder',
              l10n.appFolder,
              l10n.appFolderSubtitle,
            ),
          ],
          _buildSourceRow(
            'nextcloud_link',
            l10n.nextcloud,
            l10n.nextcloudSubtitle,
          ),
        ],
      ),
      switch (_syncType) {
        'device_photos' => _buildDevicePhotosPanel(),
        'nextcloud_link' => _buildNextcloudPanel(),
        'local_folder' => _buildLocalFolderPanel(),
        _ => SettingsPanel(
          children: [
            SettingsRow(
              title: _getDefaultFolderPath(),
              subtitle: l10n.appFolderWarning,
            ),
          ],
        ),
      },
      if (_syncType == 'local_folder' || _syncType == 'app_folder')
        SettingsPanel(
          children: [
            SettingsRow(
              title: l10n.addPhotosTitle,
              subtitle: l10n.addPhotosSubtitle,
              control: SettingsButton(
                label: l10n.addPhotosShowCode,
                onPressed: () => _close(SettingsResult.addPhotos),
              ),
            ),
          ],
        ),
    ];
  }

  Widget _buildSourceRow(String type, String title, String subtitle) {
    final l10n = AppLocalizations.of(context)!;
    final selected = _syncType == type;
    return SettingsRow(
      title: title,
      subtitle: subtitle,
      onTap: () => _selectSource(type),
      control: SettingsButton(
        label: selected ? l10n.selected : l10n.select,
        selected: selected,
        padding: 20,
        onPressed: () => _selectSource(type),
      ),
    );
  }

  Future<void> _selectSource(String type) async {
    if (type == 'local_folder' && _isAndroid) {
      if (!await _requestPhotoPermission() || !mounted) return;
      // The app folder has its own entry, so start with the camera folder
      if (_localFolderPath.isEmpty) {
        final dcim = await _getDcimPath();
        if (!mounted) return;
        _localFolderPath = dcim;
      }
    }
    setState(() => _syncType = type);
    // Auto-load albums when switching to device_photos
    if (type == 'device_photos' && _availableAlbums.isEmpty) {
      _loadDeviceAlbums();
    }
  }

  /// Android only: asks for access to photos outside the app folder.
  Future<bool> _requestPhotoPermission() async {
    final permission = await PhotoManager.requestPermissionExtend(
      requestOption: _devicePhotoPermissionRequest,
    );
    if (!permission.hasAccess && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.photoPermissionDenied)),
      );
    }
    return permission.hasAccess;
  }

  /// Android only: the shared DCIM folder, e.g. /storage/emulated/0/DCIM.
  Future<String> _getDcimPath() async =>
      '${(await _getStorageRoots()).first}/DCIM';

  /// Android only: the internal storage, followed by SD cards and USB drives.
  Future<List<String>> _getStorageRoots() async {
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

  /// Android only: Device photos album selector using MediaStore
  Widget _buildDevicePhotosPanel() {
    final l10n = AppLocalizations.of(context)!;
    final String album;
    if (_isLoadingAlbums) {
      album = l10n.loadingAlbums;
    } else if (_selectedAlbumId == null) {
      album = l10n.allPhotos;
    } else {
      album = _availableAlbums
              .where((album) => album.id == _selectedAlbumId)
              .firstOrNull
              ?.name ??
          l10n.oneAlbum;
    }
    return SettingsPanel(
      children: [
        SettingsRow(
          title: l10n.photoAlbum,
          subtitle: album,
          control: SettingsButton(
            label: l10n.change,
            onPressed: _isLoadingAlbums ? null : _chooseAlbum,
          ),
        ),
      ],
    );
  }

  /// Reads the albums again, so that new ones show up, and lets the user pick.
  Future<void> _chooseAlbum() async {
    await _loadDeviceAlbums();
    if (!mounted || _availableAlbums.isEmpty) return;
    
    final s = SettingsScale.factorFor(MediaQuery.sizeOf(context));
    final choices = [
      SettingsChoice<String?>(null, AppLocalizations.of(context)!.allPhotos),
      for (final album in _availableAlbums)
        if (!album.isAll) SettingsChoice<String?>(album.id, album.name),
    ];
    // Wrapped in a list, because null stands for all photos
    final picked = await showDialog<List<String?>>(
      context: context,
      builder: (dialogContext) => SettingsScale(
        scale: s,
        child: SimpleDialog(
          title: Text(
            AppLocalizations.of(context)!.photoAlbum,
            style: TextStyle(fontSize: 32 * s),
          ),
          children: [
            for (final choice in choices)
              SettingsRow(
                title: choice.label,
                onTap: () => Navigator.of(dialogContext).pop([choice.value]),
                control: choice.value == _selectedAlbumId
                    ? Icon(
                        Icons.check,
                        size: 36 * s,
                        color: SettingsColors.accent,
                      )
                    : null,
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedAlbumId = picked.single);
    _onAlbumSelected(picked.single);
  }

  /// Local folder with Change button
  Widget _buildLocalFolderPanel() {
    final l10n = AppLocalizations.of(context)!;
    return SettingsPanel(
      children: [
        SettingsRow(
          title: l10n.localFolder,
          // Show the actual path (either custom or default)
          subtitle: _localFolderPath.isNotEmpty
              ? _localFolderPath
              : _getDefaultFolderPath(),
          control: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              // On Android the default is the app folder, which has its own entry
              if (!_isAndroid && _localFolderPath.isNotEmpty)
                SettingsButton(
                  label: l10n.reset,
                  onPressed: () => setState(() => _localFolderPath = ''),
                ),
              SettingsButton(label: l10n.change, onPressed: _pickFolder),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNextcloudPanel() {
    final l10n = AppLocalizations.of(context)!;
    final s = SettingsScale.factorFor(MediaQuery.sizeOf(context));
    return SettingsPanel(
      children: [
        _enlarged(
          Padding(
            padding: EdgeInsets.symmetric(vertical: 16 * s),
            child: _buildNextcloudSettings(),
          ),
        ),
        _buildSyncIntervalRow(),
        SettingsSwitchRow(
          title: l10n.deleteOrphanedFiles,
          subtitle: l10n.deleteOrphanedFilesSubtitle,
          value: _deleteOrphanedFiles,
          onChanged: (value) => _change(() => _deleteOrphanedFiles = value),
        ),
        _enlarged(
          Padding(
            padding: EdgeInsets.symmetric(vertical: 16 * s),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8 * s,
              children: [_buildSyncNowButton(), _buildLastSyncInfo()],
            ),
          ),
        ),
      ],
    );
  }

  /// Enlarges standard Material content to match the other settings.
  Widget _enlarged(Widget child) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        textScaler: TextScaler.linear(_enlargement(media.size)),
      ),
      child: child,
    );
  }

  double _enlargement(Size screen) =>
      (1.6 * SettingsScale.factorFor(screen)).clamp(1.0, 1.6);


  Future<void> _loadDeviceAlbums() async {
    setState(() => _isLoadingAlbums = true);
    
    try {
      if (!await _requestPhotoPermission()) {
        if (mounted) setState(() => _isLoadingAlbums = false);
        return;
      }
      
      final albums = await PhotoManager.getAssetPathList(type: RequestType.image);
      
      // Load current selection from config
      final photoRepo = context.read<PhotoRepository>();
      String? currentAlbumId;
      if (photoRepo is HybridPhotoRepository) {
        final config = context.read<ConfigProvider>();
        final sourceConfig = config.getSourceConfig('device_photos');
        currentAlbumId = sourceConfig['albumId'] as String?;
      }
      
      if (mounted) {
        setState(() {
          _availableAlbums = albums;
          _selectedAlbumId = currentAlbumId;
          _isLoadingAlbums = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingAlbums = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.errorLoadingAlbums(e.toString()))),
        );
      }
    }
  }
  
  void _onAlbumSelected(String? albumId) {
    final photoRepo = context.read<PhotoRepository>();
    if (photoRepo is HybridPhotoRepository) {
      photoRepo.setSelectedAlbum(albumId);
    }
  }
  
  String _getDefaultFolderPath() {
    return _defaultFolderPath.isNotEmpty ? _defaultFolderPath : AppLocalizations.of(context)!.loading;
  }
  
  Future<void> _pickFolder() async {
    try {
      final String? selectedDirectory;
      if (_isAndroid) {
        // Not Android's own picker: many photo frames lack it, and the plugin
        // hides the error, so that the button would seem to do nothing
        if (!await _requestPhotoPermission()) return;
        final roots = await _getStorageRoots();
        if (!mounted) return;
        selectedDirectory = await pickFolder(
          context,
          roots: roots,
          initialPath: _localFolderPath,
        );
      } else {
        selectedDirectory = await FilePicker.platform.getDirectoryPath(
          dialogTitle: AppLocalizations.of(context)!.selectPhotoFolder,
        );
      }

      if (selectedDirectory != null && mounted) {
        setState(() {
          _localFolderPath = selectedDirectory!;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.failedToPickFolder(e.toString()))),
        );
      }
    }
  }
  
  Widget _buildNextcloudSettings() {
    final localizations = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<WebDavAuthMode>(
            segments: [
              ButtonSegment(
                value: WebDavAuthMode.publicShare,
                label: Text(localizations.webdavAuthPublicShare),
              ),
              ButtonSegment(
                value: WebDavAuthMode.userPassword,
                label: Text(localizations.webdavAuthLogin),
              ),
            ],
            selected: {_webdavAuthMode},
            onSelectionChanged: (selection) {
              setState(() {
                _webdavAuthMode = selection.first;
                _connectionTestResult = null;
                _connectionTestSuccess = null;
                _availableNextcloudFolders = [];
                _nextcloudFolderLoadError = null;
              });
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nextcloudUrlController,
            decoration: InputDecoration(
              labelText: _webdavAuthMode == WebDavAuthMode.userPassword
                  ? localizations.webdavUrlLabel
                  : localizations.nextcloudPublicShareUrl,
              hintText: _webdavAuthMode == WebDavAuthMode.userPassword
                  ? localizations.webdavUrlHint
                  : localizations.nextcloudUrlHint,
              prefixIcon: const Icon(Icons.link),
              border: const OutlineInputBorder(),
            ),
            keyboardType: TextInputType.url,
            onChanged: (_) {
              setState(() {
                _connectionTestResult = null;
                _connectionTestSuccess = null;
                _availableNextcloudFolders = [];
                _nextcloudFolderLoadError = null;
              });
            },
          ),
          if (_webdavAuthMode == WebDavAuthMode.userPassword) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _webdavUserController,
              decoration: InputDecoration(
                labelText: localizations.webdavUsername,
                prefixIcon: const Icon(Icons.person),
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                setState(() {
                  _connectionTestResult = null;
                  _connectionTestSuccess = null;
                });
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _webdavPasswordController,
              obscureText: true,
              decoration: InputDecoration(
                labelText: localizations.webdavPassword,
                prefixIcon: const Icon(Icons.lock),
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                setState(() {
                  _connectionTestResult = null;
                  _connectionTestSuccess = null;
                });
              },
            ),
          ],
          const SizedBox(height: 4),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _webdavAllowInvalidCertificate,
            title: Text(localizations.webdavAllowInvalidCertificate),
            subtitle: Text(
              localizations.webdavAllowInvalidCertificateWarning,
              style: const TextStyle(fontSize: 12, color: Colors.orange),
            ),
            onChanged: (value) {
              setState(() {
                _webdavAllowInvalidCertificate = value ?? false;
                _connectionTestResult = null;
                _connectionTestSuccess = null;
              });
            },
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _isTestingConnection ? null : _testConnection,
            icon: _isTestingConnection
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.wifi_find, size: 18),
            label: Text(_isTestingConnection ? AppLocalizations.of(context)!.testing : AppLocalizations.of(context)!.testConnection),
          ),
          if (_connectionTestResult != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  _connectionTestSuccess! ? Icons.check_circle : Icons.error,
                  size: 16,
                  color: _connectionTestSuccess! ? Colors.green : Colors.red,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _connectionTestResult!,
                    style: TextStyle(
                      fontSize: 12,
                      color: _connectionTestSuccess! ? Colors.green : Colors.red,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          RadioListTile<WebDavFolderSyncMode>(
            title: Text(localizations.syncAllNextcloudFolders),
            subtitle: Text(localizations.syncAllNextcloudFoldersSubtitle),
            value: WebDavFolderSyncMode.all,
            groupValue: _nextcloudFolderSyncMode,
            onChanged: (value) {
              if (value == null) {
                return;
              }
              setState(() {
                _nextcloudFolderSyncMode = value;
              });
            },
          ),
          RadioListTile<WebDavFolderSyncMode>(
            title: Text(localizations.syncSelectedNextcloudFolders),
            subtitle: Text(localizations.syncSelectedNextcloudFoldersSubtitle),
            value: WebDavFolderSyncMode.selectedFolders,
            groupValue: _nextcloudFolderSyncMode,
            onChanged: (value) {
              if (value == null) {
                return;
              }
              setState(() {
                _nextcloudFolderSyncMode = value;
                if (_selectedNextcloudFolders.isEmpty) {
                  _selectedNextcloudFolders = {''};
                }
              });
            },
          ),
          if (_nextcloudFolderSyncMode == WebDavFolderSyncMode.selectedFolders) ...[
            const SizedBox(height: 8),
            _buildWebDavFolderSelection(),
          ],
        ],
      ),
    );
  }

  Widget _buildWebDavFolderSelection() {
    final localizations = AppLocalizations.of(context)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _isLoadingNextcloudFolders ? null : _loadAvailableNextcloudFolders,
          icon: _isLoadingNextcloudFolders
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.folder_open, size: 18),
          label: Text(
            _isLoadingNextcloudFolders
                ? localizations.loadingNextcloudFolders
                : localizations.loadNextcloudFolders,
          ),
        ),
        if (_nextcloudFolderLoadError != null) ...[
          const SizedBox(height: 8),
          Text(
            localizations.nextcloudFoldersLoadError(_nextcloudFolderLoadError!),
            style: const TextStyle(color: Colors.red, fontSize: 12),
          ),
        ],
        if (_availableNextcloudFolders.isEmpty && !_isLoadingNextcloudFolders) ...[
          const SizedBox(height: 8),
          Text(
            localizations.nextcloudFolderSelectionHint,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
        if (_availableNextcloudFolders.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            localizations.nextcloudFolderSelectionHint,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: _availableNextcloudFolders.map((folder) {
                final isSelected = _selectedNextcloudFolders.contains(folder.path);
                final displayName = folder.path.isEmpty
                    ? localizations.nextcloudShareRoot
                    : folder.name;

                return CheckboxListTile(
                  value: isSelected,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  contentPadding: EdgeInsets.only(
                    left: 12 + (folder.depth * 20),
                    right: 12,
                  ),
                  title: Text(displayName),
                  subtitle: folder.path.isEmpty
                      ? Text(localizations.nextcloudShareRootSubtitle)
                      : null,
                  secondary: _buildFolderSyncBadge(folder),
                  onChanged: (value) {
                    setState(() {
                      if (value ?? false) {
                        _selectedNextcloudFolders.add(folder.path);
                      } else {
                        _selectedNextcloudFolders.remove(folder.path);
                      }
                    });
                  },
                );
              }).toList(growable: false),
            ),
          ),
        ],
      ],
    );
  }
  
  Future<void> _testConnection() async {
    setState(() {
      _isTestingConnection = true;
      _connectionTestResult = null;
      _connectionTestSuccess = null;
    });
    
    final error = await WebDavSyncService.testConnection(
      _buildWebDavSourceConfig(url: _nextcloudUrlController.text.trim()),
    );
    
    if (mounted) {
      setState(() {
        _isTestingConnection = false;
        _connectionTestSuccess = error == null;
        _connectionTestResult = error == null
            ? AppLocalizations.of(context)!.connectionSuccessful
            : _localizeNextcloudError(error);
      });
    }
  }

  Future<void> _loadAvailableNextcloudFolders() async {
    final publicLink = _nextcloudUrlController.text.trim();
    if (publicLink.isEmpty) {
      setState(() {
        _nextcloudFolderLoadError = AppLocalizations.of(context)!.nextcloudErrorInvalidUrlEmpty;
        _availableNextcloudFolders = [];
      });
      return;
    }

    setState(() {
      _isLoadingNextcloudFolders = true;
      _nextcloudFolderLoadError = null;
    });

    try {
      final folders = await WebDavSyncService.listAvailableFolders(
        _buildWebDavSourceConfig(url: publicLink),
      );
      final availablePaths = folders.map((folder) => folder.path).toSet();

      if (!mounted) {
        return;
      }

      setState(() {
        _availableNextcloudFolders = folders;
        _selectedNextcloudFolders = _selectedNextcloudFolders
            .where(availablePaths.contains)
            .toSet();
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _nextcloudFolderLoadError = _localizeNextcloudError(e);
        // Keep the cached folder tree visible so the picker still works offline.
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingNextcloudFolders = false;
        });
      }
    }
  }

  /// Trailing badge for a folder row: "synced / total" with a check mark once
  /// every image in that folder is present locally.
  Widget _buildFolderSyncBadge(WebDavFolder folder) {
    final colorScheme = Theme.of(context).colorScheme;
    final total = folder.fileCount;
    final rawLocal = _localFolderImageCounts[folder.path] ?? 0;
    final local = total > 0 ? rawLocal.clamp(0, total) : rawLocal;
    final fullySynced = total > 0 && local >= total;
    final label = total > 0 ? '$local / $total' : '$rawLocal';
    final color = fullySynced ? Colors.green : colorScheme.onSurfaceVariant;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          fullySynced ? Icons.check_circle : Icons.cloud_download_outlined,
          size: 14,
          color: color,
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }

  /// Counts the locally synced images per folder so the picker can show
  /// "synced / total". Reads the local photo directory (works offline).
  Future<void> _refreshLocalFolderImageCounts() async {
    final storage = context.read<StorageProvider>();
    try {
      final dir = await storage.getPhotoDirectory();
      final counts = <String, int>{};
      if (await dir.exists()) {
        final prefixLength = dir.path.endsWith('/')
            ? dir.path.length
            : dir.path.length + 1;
        await for (final entity
            in dir.list(recursive: true, followLinks: false)) {
          if (entity is! File) {
            continue;
          }
          final name = entity.path.split('/').last;
          if (name.endsWith('.part') || !_isImageFileName(name)) {
            continue;
          }
          final relativePath = entity.path.length > prefixLength
              ? entity.path.substring(prefixLength)
              : '';
          final folder = WebDavSourceConfig.parentDirectoryOf(relativePath);
          counts[folder] = (counts[folder] ?? 0) + 1;
        }
      }

      if (!mounted) {
        return;
      }
      setState(() => _localFolderImageCounts = counts);
    } catch (_) {
      // Local counts are a nice-to-have; ignore failures (e.g. missing dir).
    }
  }

  bool _isImageFileName(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
  }

  WebDavSourceConfig _buildWebDavSourceConfig({required String url}) {
    var resolvedUrl = url;
    var username = _webdavUserController.text.trim();
    var password = _webdavPasswordController.text;

    if (_webdavAuthMode == WebDavAuthMode.userPassword) {
      // Accept an inline `user:pass@host` URL; explicit fields take priority.
      final split = WebDavSourceConfig.splitInlineCredentials(url);
      resolvedUrl = split.url;
      if (username.isEmpty && split.username != null) username = split.username!;
      if (password.isEmpty && split.password != null) password = split.password!;
    }

    final isUserPassword = _webdavAuthMode == WebDavAuthMode.userPassword;
    return WebDavSourceConfig(
      url: resolvedUrl,
      authMode: _webdavAuthMode,
      username: isUserPassword ? username : '',
      password: isUserPassword ? password : '',
      allowInvalidCertificate: _webdavAllowInvalidCertificate,
      folderSyncMode: _nextcloudFolderSyncMode,
      selectedFolders: _selectedNextcloudFolders.toList()..sort(),
      cachedFolders: _availableNextcloudFolders
          .map(
            (folder) => CachedWebDavFolder(
              path: folder.path,
              fileCount: folder.fileCount,
            ),
          )
          .toList(),
    );
  }

  bool _nextcloudConfigsEqual(
    WebDavSourceConfig left,
    WebDavSourceConfig right,
  ) {
    final leftFolders = left.normalizedSelectedFolders.toList()..sort();
    final rightFolders = right.normalizedSelectedFolders.toList()..sort();

    if (left.url != right.url ||
        left.authMode != right.authMode ||
        left.username != right.username ||
        left.password != right.password ||
        left.allowInvalidCertificate != right.allowInvalidCertificate ||
        left.folderSyncMode != right.folderSyncMode) {
      return false;
    }

    if (leftFolders.length != rightFolders.length) {
      return false;
    }

    for (var index = 0; index < leftFolders.length; index++) {
      if (leftFolders[index] != rightFolders[index]) {
        return false;
      }
    }

    return true;
  }
  
  Widget _buildSyncIntervalRow() {
    final l10n = AppLocalizations.of(context)!;
    return SettingsRow(
      title: l10n.autoSyncInterval,
      control: SettingsStepper(
        value: _syncIntervalMinutes == 0
            ? l10n.off
            : '$_syncIntervalMinutes ${l10n.unitMinutes}',
        lessLabel: l10n.less,
        moreLabel: l10n.more,
        onLess: _syncIntervalMinutes > 0
            ? () => _change(
                () => _syncIntervalMinutes = (_syncIntervalMinutes - 5).clamp(0, 60),
              )
            : null,
        onMore: _syncIntervalMinutes < 60
            ? () => _change(
                () => _syncIntervalMinutes = (_syncIntervalMinutes + 5).clamp(0, 60),
              )
            : null,
      ),
    );
  }


  Widget _buildSyncNowButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Consumer<PhotoService>(
        builder: (context, photoService, _) {
          final syncProgress = photoService.syncProgress;
          final isSyncing = photoService.isSyncing;
          final progressValue = syncProgress?.fraction;
          final progressLabel = syncProgress?.counterLabel;
          final statusText = _localizeSyncStatus(photoService.syncStatus);
          final statusIsError = photoService.syncStatus?.kind == SyncStatusKind.error;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isSyncing) ...[
                _buildSyncProgressIndicator(
                  progressValue: progressValue,
                  label: progressLabel ?? AppLocalizations.of(context)!.syncing,
                ),
                if (syncProgress != null && syncProgress.folders.length > 1)
                  _buildSyncFolderBreakdown(syncProgress.folders),
              ] else
                ElevatedButton.icon(
                  onPressed: _triggerSync,
                  icon: const Icon(Icons.sync),
                  label: Text(AppLocalizations.of(context)!.syncNow),
                ),
              if (statusText != null) ...[
                const SizedBox(height: 8),
                Text(
                  statusText,
                  style: TextStyle(
                    color: statusIsError ? Colors.red : Colors.green,
                    fontSize: 12,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildSyncProgressIndicator({
    required double? progressValue,
    required String label,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: 48,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          fit: StackFit.expand,
          children: [
            LinearProgressIndicator(
              value: progressValue,
              backgroundColor: colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
            ),
            Center(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: colorScheme.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSyncFolderBreakdown(List<SyncFolderProgress> folders) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final folder in folders)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      folder.folderPath.isEmpty
                          ? l10n.nextcloudShareRoot
                          : folder.folderPath,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    folder.counterLabel,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: folder.completedFiles >= folder.totalFiles
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String? _localizeSyncStatus(SyncStatus? status) {
    final l10n = AppLocalizations.of(context)!;
    if (status == null) {
      return null;
    }

    return switch (status.kind) {
      SyncStatusKind.success => l10n.syncCompletedSuccessfully,
      SyncStatusKind.cancelled => l10n.syncCancelled,
      SyncStatusKind.error => l10n.syncError(
        _localizeNextcloudError(status.error),
      ),
    };
  }

  String _localizeNextcloudError(Object? error) {
    final l10n = AppLocalizations.of(context)!;
    if (error is WebDavSyncException) {
      return switch (error.code) {
        WebDavSyncErrorCode.invalidShareLink =>
          l10n.nextcloudErrorInvalidShareLink,
        WebDavSyncErrorCode.shareInaccessible =>
          l10n.nextcloudErrorShareInaccessible,
        WebDavSyncErrorCode.connectionTimeout =>
          l10n.nextcloudErrorConnectionTimeout,
        WebDavSyncErrorCode.connectionFailed =>
          l10n.nextcloudErrorConnectionFailed,
        WebDavSyncErrorCode.downloadStalled =>
          l10n.nextcloudErrorDownloadStalled,
        WebDavSyncErrorCode.invalidUrlEmpty =>
          l10n.nextcloudErrorInvalidUrlEmpty,
        WebDavSyncErrorCode.invalidUrlScheme =>
          l10n.nextcloudErrorInvalidUrlScheme,
        WebDavSyncErrorCode.invalidUrlNoHost =>
          l10n.nextcloudErrorInvalidUrlNoHost,
        WebDavSyncErrorCode.invalidUrlFormat =>
          l10n.nextcloudErrorInvalidUrlFormat(error.details ?? ''),
        WebDavSyncErrorCode.unknown =>
          l10n.nextcloudErrorUnknown(error.details ?? error.cause?.toString() ?? ''),
      };
    }

    return l10n.nextcloudErrorUnknown(error?.toString() ?? '');
  }
  
  Widget _buildLastSyncInfo() {
    final config = context.read<ConfigProvider>();
    final lastSync = config.lastSuccessfulSync;
    final l10n = AppLocalizations.of(context)!;
    
    String text;
    if (lastSync == null) {
      text = l10n.neverSynced;
    } else {
      final now = DateTime.now();
      final diff = now.difference(lastSync);
      
      if (diff.inMinutes < 1) {
        text = l10n.lastSyncJustNow;
      } else if (diff.inMinutes < 60) {
        text = l10n.lastSyncMinutesAgo(diff.inMinutes);
      } else if (diff.inHours < 24) {
        text = l10n.lastSyncHoursAgo(diff.inHours);
      } else {
        // Format as date
        final dateStr = '${lastSync.day}.${lastSync.month}.${lastSync.year} '
               '${lastSync.hour.toString().padLeft(2, '0')}:'
               '${lastSync.minute.toString().padLeft(2, '0')}';
        text = l10n.lastSyncDate(dateStr);
      }
    }
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Colors.grey,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
  
  Future<void> _triggerSync() async {
    // First save the current photo source
    _savePhotoSource(context.read<ConfigProvider>());
    await _saveSimpleSettings();
    // This sync covers it, so leaving the settings does not start another one
    _originalSyncType = _syncType;
    _originalWebDavSourceConfig = _buildWebDavSourceConfig(
      url: _nextcloudUrlController.text.trim(),
    );
    
    try {
      final photoService = context.read<PhotoService>();
      
      // Use centralized sync via PhotoService
      // This handles cancellation of running syncs and uses current config
      await photoService.triggerSync();
    } catch (_) {
      // PhotoService already exposes the sync result for the UI.
    } finally {
      // Refresh the per-folder "synced / total" counts after the sync.
      await _refreshLocalFolderImageCounts();
    }
  }
  
  // === Device Admin and Schedule Methods ===
  
  Future<void> _checkDeviceAdmin() async {
    if (!Platform.isAndroid) return;
    
    final enabled = await NativeScreenControlService.isDeviceAdminEnabled();
    if (mounted) {
      setState(() {
        _deviceAdminEnabled = enabled;
        // If Device Admin is not enabled but setting is on, turn it off
        if (!enabled && _useNativeScreenOff) {
          _useNativeScreenOff = false;
        }
      });
    }
  }
  
  Future<void> _requestDeviceAdmin() async {
    await NativeScreenControlService.requestDeviceAdmin();
    // Check again after a delay (user might grant permission)
    await Future.delayed(const Duration(seconds: 1));
    await _checkDeviceAdmin();
  }

  Future<void> _openDeviceAdminSettings() async {
    await NativeScreenControlService.openDeviceAdminSettings();
  }

  void _toggleFridaySaturdayNightOverride() {
    setState(() {
      if (_fridaySaturdayNightStartTime == null) {
        _fridaySaturdayNightStartTime =
            _lastFridaySaturdayNightStartTime ??
            _defaultFridaySaturdayNightStartTime;
      } else {
        _lastFridaySaturdayNightStartTime = _fridaySaturdayNightStartTime;
        _fridaySaturdayNightStartTime = null;
      }
    });
  }

  Future<TimeOfDay?> _pickTime(TimeOfDay initialTime) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          // The clock dial has a fixed size, so enlarge the whole dialog
          child: Transform.scale(
            scale: _enlargement(MediaQuery.sizeOf(context)),
            child: child!,
          ),
        );
      },
    );

    return picked;
  }
  
  String _formatTimeOfDay(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
  
  /// Show explanation dialog for Keep App Running feature
  Future<bool> _showKeepAliveExplanation() async {
    final l10n = AppLocalizations.of(context)!;
    return await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return _enlarged(AlertDialog(
          title: Text(l10n.keepAliveDialogTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.keepAliveWhatDoes,
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                Text(l10n.keepAliveWhatDoesExplanation),
                SizedBox(height: 16),
                Text(
                  l10n.keepAliveWhyNeed,
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                Text(l10n.keepAliveWhyNeedExplanation),
                SizedBox(height: 16),
                Text(
                  l10n.keepAliveWhatHappens,
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                Text(l10n.keepAliveWhatHappensExplanation),
                SizedBox(height: 16),
                Text(
                  l10n.keepAliveDisableAnytime,
                  style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.enable),
            ),
          ],
        ));
      },
    ) ?? false;
  }

  /// Request notification permission (Android 13+)
  Future<bool> _requestNotificationPermission() async {
    final status = await Permission.notification.request();
    return status.isGranted;
  }
  
}
