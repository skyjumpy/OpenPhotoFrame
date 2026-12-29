import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/display_controller.dart';
import 'package:open_photo_frame/domain/interfaces/photo_repository.dart';
import 'package:open_photo_frame/domain/interfaces/playlist_strategy.dart';
import 'package:open_photo_frame/domain/interfaces/storage_provider.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/infrastructure/services/noop_sync_service.dart';
import 'package:open_photo_frame/infrastructure/services/photo_service.dart';
import 'package:open_photo_frame/ui/screens/slideshow_screen.dart';
import 'package:open_photo_frame/ui/widgets/photo_slide.dart';
import 'package:open_photo_frame/ui/widgets/photo_zoom_layer.dart';
import 'package:open_photo_frame/ui/widgets/slide_video.dart';
import 'package:provider/provider.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'screen_test_harness.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// Stands in for Android's video player. Time only passes with [advance].
class _FakePlayers extends VideoPlayerPlatform {
  final log = <String>[];
  final _events = <int, StreamController<VideoEvent>>{};
  final _names = <int, String>{};
  final _positions = <int, Duration>{};
  int open = 0;
  int maxOpen = 0;
  bool opens = true;

  @override
  Future<void> init() async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = _events.length + 1;
    final name = _names[id] = options.dataSource.uri!.split('/').last;
    log.add('open $name');
    open++;
    if (open > maxOpen) maxOpen = open;
    _events[id] = StreamController<VideoEvent>(onCancel: () async {});
    _positions[id] = Duration.zero;
    if (opens) {
      _events[id]!.add(VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 20),
        size: const Size(1920, 1080),
      ));
    }
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> setVolume(int id, double volume) async => log.add('volume $volume');

  @override
  Future<void> setLooping(int id, bool looping) async {}

  @override
  Future<void> setPlaybackSpeed(int id, double speed) async {}

  @override
  Future<void> play(int id) async => log.add('play ${_names[id]}');

  @override
  Future<void> pause(int id) async => log.add('pause ${_names[id]}');

  @override
  Future<void> seekTo(int id, Duration position) async =>
      _positions[id] = position;

  @override
  Future<Duration> getPosition(int id) async => _positions[id]!;

  @override
  Future<void> dispose(int id) async {
    log.add('close ${_names[id]}');
    open--;
  }

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand(key: ValueKey('video picture'));

  int get _last => _events.length;
  void advance(Duration by) => _positions[_last] = _positions[_last]! + by;
  void complete() =>
      _events[_last]!.add(VideoEvent(eventType: VideoEventType.completed));
  void fail() => _events[_last]!
      .addError(PlatformException(code: 'VideoError', message: 'broken'));
}

class _Repository implements PhotoRepository {
  _Repository(this.photos);

  final _controller = StreamController<void>.broadcast();

  @override
  List<PhotoEntry> photos;

  @override
  Stream<void> get onPhotosChanged => _controller.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> refresh() async {}

  @override
  Future<void> reinitialize() async {}

  @override
  Future<bool> deletePhoto(PhotoEntry photo) async => false;

  @override
  void dispose() => _controller.close();
}

class _Storage implements StorageProvider {
  @override
  Future<Directory> getPhotoDirectory() async => Directory.systemTemp;

  @override
  bool get isReadOnly => true;

  @override
  Stream<void> get onDirectoryChanged => const Stream.empty();
}

class _Display extends Fake implements DisplayController {
  @override
  Future<DisplayControlResult> setMode(DisplayMode mode) async =>
      const DisplayControlResult.success();
}

/// Shows the files in turn, longest not shown first.
class _InTurn implements PlaylistStrategy {
  final _shown = <PhotoEntry>[];

  @override
  String get id => 'turn';

  @override
  String get name => 'Turn';

  @override
  PhotoEntry? nextPhoto(List<PhotoEntry> photos) {
    if (photos.isEmpty) return null;
    final next = photos.reduce(
      (a, b) => _shown.lastIndexOf(b) < _shown.lastIndexOf(a) ? b : a,
    );
    _shown.add(next);
    return next;
  }
}

void main() {
  late _FakePlayers players;
  late Directory tempDir;
  late Set<String> undecodable;
  final services = <PhotoService>[];

  setUp(() {
    setUpScreenTest();
    VideoPlayerPlatform.instance = players = _FakePlayers();
    tempDir = Directory.systemTemp.createTempSync('video_test_');
    undecodable = {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('io.github.micw.openphotoframe/media'),
          (call) async {
            final name = (call.arguments['path'] as String).split('/').last;
            if (undecodable.contains(name)) {
              throw PlatformException(code: 'CANNOT_SHOW');
            }
            return _png;
          },
        );
  });
  tearDown(() => tempDir.deleteSync(recursive: true));

  Future<PhotoService> start(
    WidgetTester tester,
    List<String> names, {
    MemoryConfig? config,
  }) async {
    config = (config ?? MemoryConfig())
      ..syncIntervalMinutes = 0
      ..slideDurationSeconds = 10
      ..transitionDurationMs = 100
      ..showClock = false;
    final service = PhotoService(
      syncProviderFactory: NoOpSyncService.new,
      playlistStrategy: _InTurn(),
      repository: _Repository([
        for (final name in names)
          PhotoEntry(
            file: File('${tempDir.path}/$name')..writeAsBytesSync(_png),
            date: DateTime(2026),
            sizeBytes: _png.length,
          ),
      ]),
      configProvider: config,
      storageProvider: _Storage(),
    );
    await tester.pumpWidget(
      Provider<DisplayController>.value(
        value: _Display(),
        child: testApp(config, service, const SlideshowScreen()),
      ),
    );
    services.add(service);
    return service;
  }

  // Every test has to end with this, or timers are left over
  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    services.removeLast().dispose();
    await tester.pump(const Duration(minutes: 2));
  }

  String? shown(WidgetTester tester) => tester
      .widgetList<PhotoSlide>(find.byType(PhotoSlide))
      .lastOrNull
      ?.photo
      .file
      .uri
      .pathSegments
      .last;

  // Lets real file reads and image decoding finish, then the transition
  Future<void> expectShown(WidgetTester tester, String name) async {
    for (var i = 0; i < 100 && shown(tester) != name; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(shown(tester), name);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  final picture = find.byKey(const ValueKey('video picture'));

  Future<void> playTo(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      players.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('a video plays once without sound, then photos follow', (tester) async {
    await start(tester, ['a.mp4', 'b.png']);
    await expectShown(tester, 'a.mp4');
    expect(players.log, containsAllInOrder(['open a.mp4', 'volume 0.0', 'play a.mp4']));
    expect(picture, findsOneWidget);

    // Longer than a photo is shown
    await playTo(tester, 19);
    expect(shown(tester), 'a.mp4');

    players.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    await expectShown(tester, 'b.png');
    expect(players.open, 0);
    expect(picture, findsNothing);

    // The photo stays as long as always
    await tester.pump(const Duration(seconds: 9));
    expect(shown(tester), 'b.png');
    await tester.pump(const Duration(seconds: 1));
    await expectShown(tester, 'a.mp4');
    await stop(tester);
  });

  testWidgets('never opens two videos at once', (tester) async {
    await start(tester, ['a.mp4', 'b.mp4']);
    await expectShown(tester, 'a.mp4');
    players.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    await expectShown(tester, 'b.mp4');
    expect(players.log.last, 'play b.mp4');
    expect(players.maxOpen, 1);
    await stop(tester);
  });

  testWidgets('a single video starts over', (tester) async {
    await start(tester, ['a.mp4']);
    await expectShown(tester, 'a.mp4');
    players.complete();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(players.log.where((e) => e == 'open a.mp4').length, 2);
    expect(players.maxOpen, 1);
    await stop(tester);
  });

  testWidgets('files the device cannot show are left out', (tester) async {
    undecodable = {'a.mp4', 'c.heic'};
    final service = await start(tester, ['a.mp4', 'b.png', 'c.heic', 'd.heic']);
    await expectShown(tester, 'b.png');
    expect(players.log, isEmpty);
    await tester.pump(const Duration(seconds: 10));
    await expectShown(tester, 'd.heic');
    expect([for (var i = 0; i < 4; i++) service.nextPhoto()!.file.uri.pathSegments.last],
        ['b.png', 'd.heic', 'b.png', 'd.heic']);
    await stop(tester);
  });

  testWidgets('only files it cannot show give the empty screen', (tester) async {
    undecodable = {'a.mp4', 'b.mp4'};
    await start(tester, ['a.mp4', 'b.mp4']);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(find.byType(PhotoSlide), findsNothing);
    expect(find.byType(Text), findsWidgets);
    await stop(tester);
  });

  testWidgets('goes on if a video breaks while it plays', (tester) async {
    await start(tester, ['a.mp4', 'b.png']);
    await expectShown(tester, 'a.mp4');
    await playTo(tester, 3);
    players.fail();
    await tester.pump();
    await expectShown(tester, 'b.png');
    expect(players.open, 0);
    await stop(tester);
  });

  testWidgets('goes on if a video hangs', (tester) async {
    await start(tester, ['a.mp4', 'b.png']);
    await expectShown(tester, 'a.mp4');
    await playTo(tester, 3);
    await tester.pump(SlideVideo.stallTimeout);
    await expectShown(tester, 'b.png');
    await stop(tester);
  });

  testWidgets('goes on if a video never opens', (tester) async {
    players.opens = false;
    await start(tester, ['a.mp4', 'b.png']);
    await expectShown(tester, 'a.mp4');
    expect(picture, findsNothing);
    await tester.pump(SlideVideo.stallTimeout);
    await expectShown(tester, 'b.png');
    expect(players.open, 0);
    await stop(tester);
  });

  testWidgets('pauses under the menu', (tester) async {
    await start(tester, ['a.mp4', 'b.png']);
    await expectShown(tester, 'a.mp4');
    await tester.longPress(find.byType(PhotoZoomLayer));
    await tester.pump(const Duration(milliseconds: 500));
    expect(players.log.last, 'pause a.mp4');
    await tester.pump(const Duration(seconds: 15)); // No standstill
    expect(shown(tester), 'a.mp4');

    await tester.pump(const Duration(seconds: 15)); // Menu closes by itself
    await tester.pump(const Duration(seconds: 1));
    expect(players.log.last, 'play a.mp4');
    await stop(tester);
  });

  testWidgets('closes the video in the background, and starts it again', (tester) async {
    await start(tester, ['a.mp4', 'b.png']);
    await expectShown(tester, 'a.mp4');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(milliseconds: 10));
    expect(players.open, 0);
    await tester.pump(const Duration(hours: 1));
    expect(shown(tester), 'a.mp4');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(players.open, 1);
    expect(players.log.last, 'play a.mp4');
    await stop(tester);
  });

  testWidgets('closes the video at night, and starts it again', (tester) async {
    final hour = (DateTime.now().hour + 12) % 24;
    final config = MemoryConfig()
      ..dayStartHour = hour
      ..dayStartMinute = 0
      ..nightStartHour = hour
      ..nightStartMinute = 1;
    await start(tester, ['a.mp4', 'b.png'], config: config);
    await expectShown(tester, 'a.mp4');

    config
      ..scheduleEnabled = true
      ..notifyListeners();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(const Duration(milliseconds: 10));
    expect(players.open, 0);
    await tester.pump(const Duration(hours: 1));
    expect(players.open, 0);
    expect(shown(tester), 'a.mp4');

    config
      ..scheduleEnabled = false
      ..notifyListeners();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(players.open, 1);
    expect(players.log.last, 'play a.mp4');
    await stop(tester);
  });

  testWidgets('cannot be zoomed', (tester) async {
    await start(tester, ['a.mp4', 'b.png']);
    await expectShown(tester, 'a.mp4');
    final center = tester.getCenter(find.byType(PhotoZoomLayer));
    final left = await tester.startGesture(center - const Offset(50, 0));
    final right = await tester.startGesture(center + const Offset(50, 0));
    for (var i = 0; i < 5; i++) {
      await left.moveBy(const Offset(-20, 0));
      await right.moveBy(const Offset(20, 0));
    }
    await left.up();
    await right.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(players.log.last, 'play a.mp4');
    expect(shown(tester), 'a.mp4');
    await stop(tester);
  });
}
