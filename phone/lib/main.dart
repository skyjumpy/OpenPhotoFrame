import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'home_screen.dart';
import 'outbox.dart';
import 'platform.dart' show Platform;
import 'storage.dart';
import 'texts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final platform = Platform();
  final folder = await platform.filesFolder();
  runApp(SendToFrameApp(services: Services(platform, folder)));
}

/// Runs without any screen, started by `SendJobService.kt`.
@pragma('vm:entry-point')
Future<void> sendInBackground() async {
  WidgetsFlutterBinding.ensureInitialized();
  final platform = Platform();
  var isSomethingLeft = true;
  String? notification;
  try {
    final services = Services(platform, await platform.filesFolder());
    final result = await services.outbox.sendAll(services.frames);
    isSomethingLeft = result.isSomethingLeft;
    if (result.arrived > 0) {
      notification = Texts.current.allArrived(result.arrived);
      final problems = services.outbox
          .load()
          .where((item) => !(item.result?.hasArrived ?? false))
          .length;
      if (problems > 0) {
        notification = Texts.current.someArrived(
          result.arrived,
          result.arrived + problems,
        );
      }
    }
  } finally {
    await platform.finishSending(
      isSomethingLeft: isSomethingLeft,
      notification: notification,
    );
  }
}

/// What the screens work with.
class Services {
  Services(this.platform, this.folder)
    : frames = FrameStore(folder),
      outbox = Outbox(folder);

  final Platform platform;
  final Directory folder;
  final FrameStore frames;
  final Outbox outbox;

  /// Copies of shared files that were not sent yet.
  Directory get drafts => Directory('${folder.path}/drafts');
}

class SendToFrameApp extends StatelessWidget {
  const SendToFrameApp({super.key, required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: Texts.current.appName,
    debugShowCheckedModeBanner: false,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en'), Locale('de')],
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    home: HomeScreen(services: services),
  );

  ThemeData _theme(Brightness brightness) {
    final colors = ColorScheme.fromSeed(
      seedColor: const Color(0xFFFFC857),
      brightness: brightness,
    );
    const large = Size(64, 56);
    const label = TextStyle(
      fontFamily: 'Roboto', // Like all other texts in Flutter on Android
      fontSize: 18,
      fontWeight: FontWeight.w500,
    );
    return ThemeData(
      colorScheme: colors,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: large, textStyle: label),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: large, textStyle: label),
      ),
      textTheme: const TextTheme(
        bodyMedium: TextStyle(fontSize: 17),
        bodyLarge: TextStyle(fontSize: 18),
      ),
    );
  }
}
