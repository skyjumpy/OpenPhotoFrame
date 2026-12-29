import 'package:flutter/widgets.dart';

/// The texts of the app, in the language of the phone.
abstract class Texts {
  const Texts();

  static Texts get current =>
      WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'de'
      ? const _German()
      : const _English();

  String get appName;
  String get defaultFrameName;

  // Start page
  String get noFrameTitle;
  List<String> get connectSteps;
  String get howToSendTitle;
  List<String> get sendSteps;
  String get recent;
  String get connectAnother;
  String get rename;
  String get disconnect;
  String disconnectQuestion(String name);
  String get cancel;
  String get save;
  String waiting(int count);
  String get show;

  // Connecting
  String get connected;
  String get connectFailed;
  String get nameQuestion;
  String get permissionTitle;
  String get permissionText;
  String get next;

  // Choosing
  String get to;
  String photoOf(int index, int count);
  String get loading;
  String get unreadable;
  String get noPreview;
  String get moveHint;
  String get fill;
  String get showWhole;
  String get secondPhoto;
  String get comment;
  String get commentHint;
  String get leaveOut;
  String get hasLocation;
  String get locationMissing;
  String get allow;
  String send(int count);
  String get notConnected;

  // Sending
  String sending(int index, int count);
  String allArrived(int count);
  String someArrived(int count, int total);
  String get mayLeave;
  String get frameNotFound;
  String get done;
  String get closeApp;
  String get tryAgain;
  String get discard;
  String discardQuestion(int count);
  String get statusWaiting;
  String get statusSaved;
  String get statusDuplicate;
  String get statusUnsupported;
  String get statusTooLarge;
  String get statusNoSpace;
  String get statusFailed;

  // Recent photos
  String get recentEmpty;
  String get recentNotFound;
  String get saved;
  String get photoGone;
  String get saveFailed;
}

class _German extends Texts {
  const _German();

  @override
  String get appName => 'An Rahmen senden';
  @override
  String get defaultFrameName => 'Fotorahmen';
  @override
  String get noFrameTitle => 'Mit dem Fotorahmen verbinden';
  @override
  List<String> get connectSteps => const [
    'Verbinde das Handy mit demselben WLAN wie den Rahmen.',
    'Drücke am Rahmen lange auf ein Foto und wähle „Fotos hinzufügen“.',
    'Richte die Kamera des Handys auf den Code und öffne den Link.',
    'Tippe auf der Seite auf „Mit diesem Rahmen verbinden“.',
  ];
  @override
  String get howToSendTitle => 'So sendest du Fotos';
  @override
  List<String> get sendSteps => const [
    'Öffne die Galerie und wähle ein oder mehrere Fotos aus.',
    'Tippe auf „Teilen“ und dann auf „An Rahmen senden“.',
  ];
  @override
  String get recent => 'Zuletzt angekommen';
  @override
  String get connectAnother => 'Weiteren Rahmen verbinden';
  @override
  String get rename => 'Umbenennen';
  @override
  String get disconnect => 'Trennen';
  @override
  String disconnectQuestion(String name) =>
      '„$name“ aus der App entfernen? Die Fotos auf dem Rahmen bleiben dort.';
  @override
  String get cancel => 'Abbrechen';
  @override
  String get save => 'Speichern';
  @override
  String waiting(int count) => count == 1
      ? '1 Foto ist noch nicht angekommen.'
      : '$count Fotos sind noch nicht angekommen.';
  @override
  String get show => 'Ansehen';
  @override
  String get connected => 'Verbunden';
  @override
  String get connectFailed =>
      'Der Rahmen antwortet nicht. Ist das Handy im selben WLAN? Scanne den Code am Rahmen dann noch einmal.';
  @override
  String get nameQuestion => 'Wie soll der Rahmen heißen?';
  @override
  String get permissionTitle => 'Aufnahmeort mitsenden';
  @override
  String get permissionText =>
      'Damit der Rahmen zeigen kann, wo ein Foto entstanden ist, braucht die App Zugriff auf deine Fotos. Wähle bei der nächsten Frage „Alle zulassen“. Die App sendet nur, was du teilst.\n\nMitteilungen sagen dir, wenn Fotos angekommen sind.';
  @override
  String get next => 'Weiter';
  @override
  String get to => 'An';
  @override
  String photoOf(int index, int count) => '$index von $count';
  @override
  String get loading => 'Wird geladen…';
  @override
  String get unreadable => 'Diese Datei lässt sich nicht öffnen.';
  @override
  String get noPreview => 'Keine Vorschau möglich';
  @override
  String get moveHint => 'Wische hoch oder runter, um das Foto zu verschieben.';
  @override
  String get fill => 'Bildschirm füllen';
  @override
  String get showWhole => 'Ganzes Foto zeigen';
  @override
  String get secondPhoto => 'Platz für ein zweites Foto';
  @override
  String get comment => 'Kommentar';
  @override
  String get commentHint => 'Freiwillig, erscheint auf dem Rahmen';
  @override
  String get leaveOut => 'Nicht senden';
  @override
  String get hasLocation => 'Mit Aufnahmeort';
  @override
  String get locationMissing => 'Der Aufnahmeort wird nicht mitgesendet.';
  @override
  String get allow => 'Erlauben';
  @override
  String send(int count) => count == 1 ? 'Senden' : 'Alle $count senden';
  @override
  String get notConnected =>
      'Verbinde die App zuerst mit deinem Fotorahmen. Teile die Fotos danach noch einmal.';
  @override
  String sending(int index, int count) => '$index von $count wird gesendet';
  @override
  String allArrived(int count) => count == 1
      ? 'Das Foto ist angekommen'
      : 'Alle $count Fotos sind angekommen';
  @override
  String someArrived(int count, int total) =>
      '$count von $total Fotos sind angekommen';
  @override
  String get mayLeave =>
      'Du kannst die App schließen, das Senden läuft weiter.';
  @override
  String get frameNotFound =>
      'Der Rahmen ist gerade nicht erreichbar. Ist er eingeschaltet und das Handy zu Hause im WLAN? Die App sendet die Fotos von selbst, sobald es geht.';
  @override
  String get done => 'Fertig';
  @override
  String get closeApp => 'App schließen';
  @override
  String get tryAgain => 'Noch einmal versuchen';
  @override
  String get discard => 'Nicht mehr senden';
  @override
  String discardQuestion(int count) => count == 1
      ? 'Das Foto nicht mehr senden? Auf dem Handy bleibt es.'
      : 'Die $count Fotos nicht mehr senden? Auf dem Handy bleiben sie.';
  @override
  String get statusWaiting => 'Wartet';
  @override
  String get statusSaved => 'Angekommen';
  @override
  String get statusDuplicate => 'War schon auf dem Rahmen';
  @override
  String get statusUnsupported => 'Diese Art von Datei kann der Rahmen nicht zeigen';
  @override
  String get statusTooLarge => 'Zu groß für den Rahmen';
  @override
  String get statusNoSpace => 'Kein Speicherplatz mehr auf dem Rahmen';
  @override
  String get statusFailed => 'Der Rahmen konnte die Datei nicht speichern';
  @override
  String get recentEmpty => 'Auf dem Rahmen sind noch keine Fotos.';
  @override
  String get recentNotFound =>
      'Der Rahmen ist gerade nicht erreichbar. Ist er eingeschaltet und das Handy zu Hause im WLAN?';
  @override
  String get saved => 'Gespeichert';
  @override
  String get photoGone => 'Dieses Foto ist nicht mehr auf dem Rahmen.';
  @override
  String get saveFailed => 'Nicht gespeichert, der Rahmen antwortet nicht.';
}

class _English extends Texts {
  const _English();

  @override
  String get appName => 'Send to frame';
  @override
  String get defaultFrameName => 'Photo frame';
  @override
  String get noFrameTitle => 'Connect with the photo frame';
  @override
  List<String> get connectSteps => const [
    'Connect the phone to the same Wi-Fi as the frame.',
    'On the frame, hold a finger on a photo and choose “Add photos”.',
    'Point the phone\'s camera at the code and open the link.',
    'On that page, tap “Connect it with this frame”.',
  ];
  @override
  String get howToSendTitle => 'How to send photos';
  @override
  List<String> get sendSteps => const [
    'Open the gallery and select one or more photos.',
    'Tap “Share” and then “Send to frame”.',
  ];
  @override
  String get recent => 'Latest arrivals';
  @override
  String get connectAnother => 'Connect another frame';
  @override
  String get rename => 'Rename';
  @override
  String get disconnect => 'Disconnect';
  @override
  String disconnectQuestion(String name) =>
      'Remove “$name” from the app? The photos on the frame stay there.';
  @override
  String get cancel => 'Cancel';
  @override
  String get save => 'Save';
  @override
  String waiting(int count) => count == 1
      ? '1 photo has not arrived yet.'
      : '$count photos have not arrived yet.';
  @override
  String get show => 'View';
  @override
  String get connected => 'Connected';
  @override
  String get connectFailed =>
      'The frame does not answer. Is the phone on the same Wi-Fi? Then scan the code on the frame again.';
  @override
  String get nameQuestion => 'What should the frame be called?';
  @override
  String get permissionTitle => 'Send the location too';
  @override
  String get permissionText =>
      'To let the frame show where a photo was taken, the app needs access to your photos. Choose “Allow all” in the next question. The app only sends what you share.\n\nNotifications tell you when photos have arrived.';
  @override
  String get next => 'Continue';
  @override
  String get to => 'To';
  @override
  String photoOf(int index, int count) => '$index of $count';
  @override
  String get loading => 'Loading…';
  @override
  String get unreadable => 'This file can\'t be opened.';
  @override
  String get noPreview => 'No preview available';
  @override
  String get moveHint => 'Swipe up or down to move the photo.';
  @override
  String get fill => 'Fill the screen';
  @override
  String get showWhole => 'Show whole photo';
  @override
  String get secondPhoto => 'Space for a second photo';
  @override
  String get comment => 'Comment';
  @override
  String get commentHint => 'Optional, appears on the frame';
  @override
  String get leaveOut => 'Don\'t send';
  @override
  String get hasLocation => 'With location';
  @override
  String get locationMissing => 'The location is not sent.';
  @override
  String get allow => 'Allow';
  @override
  String send(int count) => count == 1 ? 'Send' : 'Send all $count';
  @override
  String get notConnected =>
      'Connect the app with your photo frame first. Then share the photos again.';
  @override
  String sending(int index, int count) => 'Sending $index of $count';
  @override
  String allArrived(int count) =>
      count == 1 ? 'The photo has arrived' : 'All $count photos have arrived';
  @override
  String someArrived(int count, int total) =>
      '$count of $total photos have arrived';
  @override
  String get mayLeave => 'You can close the app, sending continues.';
  @override
  String get frameNotFound =>
      'The frame can\'t be reached now. Is it switched on, and the phone on your Wi-Fi at home? The app sends the photos by itself as soon as possible.';
  @override
  String get done => 'Done';
  @override
  String get closeApp => 'Close app';
  @override
  String get tryAgain => 'Try again';
  @override
  String get discard => 'Don\'t send anymore';
  @override
  String discardQuestion(int count) => count == 1
      ? 'Don\'t send this photo anymore? It stays on the phone.'
      : 'Don\'t send these $count photos anymore? They stay on the phone.';
  @override
  String get statusWaiting => 'Waiting';
  @override
  String get statusSaved => 'Arrived';
  @override
  String get statusDuplicate => 'Was already on the frame';
  @override
  String get statusUnsupported => 'The frame can\'t show this kind of file';
  @override
  String get statusTooLarge => 'Too large for the frame';
  @override
  String get statusNoSpace => 'No more storage on the frame';
  @override
  String get statusFailed => 'The frame could not save the file';
  @override
  String get recentEmpty => 'There are no photos on the frame yet.';
  @override
  String get recentNotFound =>
      'The frame can\'t be reached now. Is it switched on, and the phone on your Wi-Fi at home?';
  @override
  String get saved => 'Saved';
  @override
  String get photoGone => 'This photo is no longer on the frame.';
  @override
  String get saveFailed => 'Not saved, the frame does not answer.';
}
