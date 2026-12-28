import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/interfaces/config_provider.dart';
import 'package:open_photo_frame/domain/interfaces/metadata_provider.dart';
import 'package:open_photo_frame/domain/interfaces/photo_repository.dart';
import 'package:open_photo_frame/domain/interfaces/playlist_strategy.dart';
import 'package:open_photo_frame/domain/interfaces/storage_provider.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/infrastructure/services/json_config_service.dart';
import 'package:open_photo_frame/infrastructure/services/noop_sync_service.dart';
import 'package:open_photo_frame/infrastructure/services/photo_service.dart';
import 'package:open_photo_frame/ui/screens/slideshow_screen.dart';
import 'package:open_photo_frame/ui/widgets/photo_slide.dart';
import 'package:provider/provider.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class _Repository implements PhotoRepository {
  final _controller = StreamController<void>.broadcast();

  @override
  List<PhotoEntry> photos = [];

  @override
  Stream<void> get onPhotosChanged => _controller.stream;

  void update(List<PhotoEntry> newPhotos) {
    photos = newPhotos;
    _controller.add(null);
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<void> reinitialize() async {}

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

class _Metadata implements MetadataProvider {
  @override
  Future<ExifMetadata> getExifMetadata(File file) async => const ExifMetadata();
}

class _FirstPhotoStrategy implements PlaylistStrategy {
  @override
  String get id => 'first';

  @override
  String get name => 'First';

  @override
  PhotoEntry? nextPhoto(List<PhotoEntry> photos) => photos.firstOrNull;
}

void main() {
  testWidgets('new pictures interrupt the shuffle, then it resumes', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('slideshow_test_');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    PhotoEntry photo(String name, int year) {
      final file = File('${tempDir.path}/$name')..writeAsBytesSync(_png);
      return PhotoEntry(file: file, date: DateTime(year), sizeBytes: _png.length);
    }

    final old = photo('old.png', 2026);
    final a = photo('a.png', 2010);
    final b = photo('b.png', 2011);
    final repository = _Repository()..photos = [old];
    final config = JsonConfigService()
      ..syncIntervalMinutes = 0
      ..slideDurationSeconds = 600
      ..transitionDurationMs = 100
      ..blurBorders = false
      ..showClock = false
      ..newPhotoDurationSeconds = 30;

    String? shown() {
      final slides = tester.widgetList<PhotoSlide>(find.byType(PhotoSlide));
      return slides.lastOrNull?.photo.file.uri.pathSegments.last;
    }

    // Lets real file reads and image decoding finish until the slide appears
    Future<void> expectShown(String name) async {
      for (var i = 0; i < 100 && shown() != name; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(shown(), name);
    }

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ConfigProvider>.value(value: config),
          Provider<MetadataProvider>.value(value: _Metadata()),
          ChangeNotifierProvider<PhotoService>(
            create: (_) => PhotoService(
              syncProviderFactory: NoOpSyncService.new,
              playlistStrategy: _FirstPhotoStrategy(),
              repository: repository,
              configProvider: config,
              storageProvider: _Storage(),
            ),
          ),
        ],
        child: const MaterialApp(home: SlideshowScreen()),
      ),
    );
    await expectShown('old.png');

    // Shown right away, although the current slide has minutes left
    repository.update([old, a, b]);
    await expectShown('a.png');

    await tester.pump(const Duration(seconds: 30));
    await expectShown('b.png');

    await tester.pump(const Duration(seconds: 30));
    await expectShown('old.png');

    // Remove the screen and let the background sync loop end
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });
}
