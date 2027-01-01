import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/app_version.dart';
import 'package:open_photo_frame/infrastructure/services/update_service.dart';
import 'package:open_photo_frame/l10n/app_localizations.dart';
import 'package:open_photo_frame/ui/dialogs/update_dialog.dart';

import '../../update_fakes.dart';
import '../screens/screen_test_harness.dart';

/// Shows a fixed state and records what the dialog asks for.
class _FakeUpdateService extends UpdateService {
  _FakeUpdateService(FakeNativeUpdater native)
    : super(configProvider: MemoryConfig(), native: native);

  UpdatePhase shownPhase = UpdatePhase.idle;
  UpdateProblem? shownProblem;
  final installs = <bool>[];

  void show(UpdatePhase phase, [UpdateProblem? problem]) {
    shownPhase = phase;
    shownProblem = problem;
    notifyListeners();
  }

  @override
  UpdatePhase get phase => shownPhase;

  @override
  UpdateProblem? get problem => shownProblem;

  @override
  String? get problemDetails => 'INSTALL_FAILED_INSUFFICIENT_STORAGE';

  @override
  Future<void> downloadAndInstall(UpdateInfo info, {bool asRoot = false}) async {
    installs.add(asRoot);
  }
}

UpdateInfo _info(String version, {String? test}) => UpdateInfo(
  version: AppVersion.tryParse(version)!,
  downloadUrl: 'https://example.com',
  testTitle: test,
);

void main() {
  setUp(setUpScreenTest);

  late FakeNativeUpdater native;
  late _FakeUpdateService service;

  setUp(() {
    native = FakeNativeUpdater();
    service = _FakeUpdateService(native);
  });

  Future<void> open(
    WidgetTester tester,
    void Function(BuildContext) show, {
    Size size = const Size(1920, 1080),
    String language = 'en',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => show(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('offers root only when Android is the obstacle', (tester) async {
    native.rooted = true;
    await open(
      tester,
      (c) => showUpdateDialog(c, _info('1.12.1-dev.23'), service),
    );
    final root = find.text('Install as root');
    expect(root, findsNothing);
    await tester.tap(find.text('Download & install'));
    expect(service.installs, [false]);

    service.show(UpdatePhase.idle, UpdateProblem.wrongSignature);
    await tester.pump();
    expect(root, findsNothing);

    service.show(UpdatePhase.waitingForAndroid);
    await tester.pump();
    await tester.tap(root);
    expect(service.installs, [false, true]);
  });

  testWidgets('does not mention root on other devices', (tester) async {
    await open(
      tester,
      (c) => showUpdateDialog(c, _info('1.12.1-dev.23'), service),
    );
    service.show(UpdatePhase.idle, UpdateProblem.install);
    await tester.pump();
    expect(find.text('Install as root'), findsNothing);
    expect(find.textContaining('INSUFFICIENT_STORAGE'), findsOneWidget);
  });

  testWidgets('says so if the manufacturer refuses all apps', (tester) async {
    native.rooted = true;
    await open(
      tester,
      (c) => showUpdateDialog(c, _info('1.12.1-dev.23'), service),
    );
    service.show(UpdatePhase.idle, UpdateProblem.refused);
    await tester.pump();
    expect(find.textContaining('manufacturer'), findsOneWidget);
    expect(find.text('Install as root'), findsNothing);
  });

  testWidgets('returns the chosen test version', (tester) async {
    UpdateInfo? picked;
    await open(tester, (c) async {
      picked = await pickTestVersion(c, [
        _info('1.12.1-dev.26', test: 'Portrait pairs'),
        _info('1.12.1-dev.25', test: 'Less memory'),
      ]);
    });
    await tester.tap(find.text('Choose').last);
    await tester.pumpAndSettle();
    expect(picked!.testTitle, 'Less memory');
  });

  for (final size in const [Size(1920, 1080), Size(390, 844), Size(844, 390)]) {
    testWidgets('every state fits on $size', (tester) async {
      native.rooted = true;
      await open(
        tester,
        (c) => showUpdateDialog(
          c,
          _info('1.12.1-dev.23'),
          service,
          canSkip: true,
        ),
        size: size,
        language: 'de',
      );
      for (final phase in UpdatePhase.values) {
        service.show(phase);
        await tester.pump();
      }
      for (final problem in UpdateProblem.values) {
        service.show(UpdatePhase.idle, problem);
        await tester.pump();
      }
    });
  }
}
