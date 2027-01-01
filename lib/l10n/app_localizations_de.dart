// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get settings => 'Einstellungen';

  @override
  String get backToSlideshow => 'Zurück zur Diashow';

  @override
  String get sectionClockAndPhotoInfo => 'Uhr und Foto-Info';

  @override
  String get sectionDevice => 'Gerät';

  @override
  String get sectionDeviceSummary => 'Start, Updates, Version';

  @override
  String durationPerPhoto(String duration) {
    return '$duration pro Bild';
  }

  @override
  String clockAt(String position) {
    return 'Uhr $position';
  }

  @override
  String get clockOff => 'Uhr aus';

  @override
  String timeRange(String start, String end) {
    return '$start bis $end';
  }

  @override
  String get off => 'Aus';

  @override
  String get less => 'Weniger';

  @override
  String get more => 'Mehr';

  @override
  String get select => 'Auswählen';

  @override
  String get selected => 'Ausgewählt';

  @override
  String get show => 'Anzeigen';

  @override
  String get preview => 'Vorschau mit Beispielbild';

  @override
  String get positionTopLeft => 'oben links';

  @override
  String get positionTopRight => 'oben rechts';

  @override
  String get positionBottomLeft => 'unten links';

  @override
  String get positionBottomRight => 'unten rechts';

  @override
  String get autoUpdateSearch => 'Nach Updates suchen';

  @override
  String get sectionSlideshow => 'Diashow';

  @override
  String get slideDuration => 'Anzeigedauer pro Bild';

  @override
  String get transitionDuration => 'Überblendzeit';

  @override
  String get photoOrder => 'Reihenfolge der Fotos';

  @override
  String get photoOrderShuffle => 'Zufällig';

  @override
  String get photoOrderShuffleSubtitle =>
      'Jedes Foto kommt einmal, bevor sich eines wiederholt, neuere meist früher';

  @override
  String get photoOrderDate => 'Aufnahmedatum';

  @override
  String get photoOrderDateSubtitle =>
      'Fehlt das Aufnahmedatum, zählt das Datum im Dateinamen, sonst das der Datei';

  @override
  String get photoOrderName => 'Dateiname';

  @override
  String get photoOrderNameSubtitle =>
      'Zahlen in richtiger Folge: IMG_2 kommt vor IMG_10';

  @override
  String get photoOrderPlace => 'Ort';

  @override
  String get photoOrderPlaceSubtitle =>
      'Fotos vom selben Ort kommen zusammen, Fotos ohne Ort zum Schluss';

  @override
  String get photoOrderStart => 'Beginnen mit';

  @override
  String get photoOrderOldestFirst => 'Älteste';

  @override
  String get photoOrderNewestFirst => 'Neueste';

  @override
  String get photoOrderAToZ => 'A bis Z';

  @override
  String get photoOrderZToA => 'Z bis A';

  @override
  String get showNewPhotosFirst => 'Neue Fotos sofort zeigen';

  @override
  String get showNewPhotosFirstSubtitle =>
      'Neu angekommene Bilder kommen zuerst, danach geht es in der gewählten Reihenfolge weiter';

  @override
  String get newPhotoDuration => 'Neue Fotos zeigen für je';

  @override
  String get fillLandscapePhotos => 'Querformat-Fotos bildschirmfüllend';

  @override
  String get fillLandscapePhotosSubtitle =>
      'Schneidet die Ränder gleichmäßig ab. Zum Ändern bei einem einzelnen Foto den Finger darauf halten';

  @override
  String get pairPortraitPhotos => 'Hochformat-Fotos zu zweit';

  @override
  String get pairPortraitPhotosSubtitle =>
      'Zeigt zwei Hochformat-Fotos nebeneinander';

  @override
  String get fillScreen => 'Bildschirm füllen';

  @override
  String get showWholePhoto => 'Ganzes Foto zeigen';

  @override
  String get blurBorders => 'Rand unscharf';

  @override
  String get blurBordersSubtitle =>
      'Füllt schwarze Ränder mit dem unscharfen Bild';

  @override
  String get unitMinutes => 'Min';

  @override
  String get unitSeconds => 'Sek';

  @override
  String get sectionClock => 'Uhr';

  @override
  String get showClock => 'Uhr anzeigen';

  @override
  String get size => 'Größe';

  @override
  String get position => 'Position';

  @override
  String get sectionPhotoInfo => 'Foto-Info';

  @override
  String get showPhotoInfo => 'Foto-Info anzeigen';

  @override
  String get showPhotoInfoSubtitle => 'Datum und Ort';

  @override
  String get font => 'Schriftart';

  @override
  String get fontStandard => 'Standard';

  @override
  String get resolveLocationNames => 'Ortsnamen anzeigen';

  @override
  String get resolveLocationNamesSubtitle => 'Fragt OpenStreetMap';

  @override
  String get sectionPhotoSource => 'Fotoquelle';

  @override
  String get localFolder => 'Lokaler Ordner';

  @override
  String get localFolderSubtitle =>
      'Bilder aus einem Ordner deiner Wahl, zum Beispiel DCIM mit Syncthing';

  @override
  String get nextcloud => 'Nextcloud';

  @override
  String get nextcloudSubtitle =>
      'Bilder von einem Nextcloud-Link oder WebDAV-Server laden';

  @override
  String get loading => 'Lädt...';

  @override
  String get load => 'Laden';

  @override
  String get change => 'Ändern';

  @override
  String get reset => 'Zurücksetzen';

  @override
  String get photoPermissionDenied => 'Foto-Berechtigung verweigert';

  @override
  String failedToPickFolder(String error) {
    return 'Ordnerauswahl fehlgeschlagen: $error';
  }

  @override
  String get selectPhotoFolder => 'Foto-Ordner auswählen';

  @override
  String get folderUp => 'Eine Ebene höher';

  @override
  String get folderUse => 'Diesen Ordner verwenden';

  @override
  String get folderUnreadable => 'Dieser Ordner lässt sich nicht lesen.';

  @override
  String folderPhotoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bilder direkt in diesem Ordner',
      one: '1 Bild direkt in diesem Ordner',
      zero: 'Keine Bilder direkt in diesem Ordner',
    );
    return '$_temp0. Bilder in Unterordnern werden auch gezeigt.';
  }

  @override
  String get nextcloudPublicShareUrl => 'Nextcloud öffentlicher Freigabe-Link';

  @override
  String get nextcloudUrlHint => 'https://cloud.example.com/s/abc123';

  @override
  String get webdavAuthPublicShare => 'Öffentliche Freigabe';

  @override
  String get webdavAuthLogin => 'WebDAV-Login';

  @override
  String get webdavUrlLabel => 'WebDAV-URL';

  @override
  String get webdavUrlHint =>
      'https://cloud.example.com/remote.php/dav/files/user/';

  @override
  String get webdavUsername => 'Benutzername';

  @override
  String get webdavPassword => 'Passwort';

  @override
  String get webdavAllowInvalidCertificate =>
      'Ungültiges Zertifikat akzeptieren';

  @override
  String get webdavAllowInvalidCertificateWarning =>
      'Unsicher: nur für selbstsignierte Zertifikate in vertrauenswürdigen Netzwerken.';

  @override
  String get testConnection => 'Verbindung testen';

  @override
  String get testing => 'Teste...';

  @override
  String get connectionSuccessful => 'Verbindung erfolgreich!';

  @override
  String get syncAllNextcloudFolders => 'Alle Ordner';

  @override
  String get syncAllNextcloudFoldersSubtitle =>
      'Bilder aus dem Freigabe-Root und allen Unterordnern synchronisieren';

  @override
  String get syncSelectedNextcloudFolders => 'Ausgewählte Ordner';

  @override
  String get syncSelectedNextcloudFoldersSubtitle =>
      'Wähle die Ordner, deren direkte Bilder verwendet werden sollen';

  @override
  String get loadNextcloudFolders => 'Ordner laden';

  @override
  String get loadingNextcloudFolders => 'Lade Ordner...';

  @override
  String get nextcloudFolderSelectionHint =>
      'Wähle den Freigabe-Root und alle Unterordner aus, die enthalten sein sollen.';

  @override
  String get nextcloudShareRoot => 'Freigabe-Root';

  @override
  String get nextcloudShareRootSubtitle =>
      'Bilder direkt im freigegebenen Root-Ordner';

  @override
  String nextcloudFolderPhotoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bilder',
      one: '1 Bild',
    );
    return '$_temp0';
  }

  @override
  String nextcloudFoldersLoadError(String error) {
    return 'Fehler beim Laden der Ordner: $error';
  }

  @override
  String get autoSyncInterval => 'Auto-Sync-Intervall';

  @override
  String get deleteOrphanedFiles => 'Verwaiste Dateien löschen';

  @override
  String get deleteOrphanedFilesSubtitle =>
      'Lokale Dateien entfernen, die nicht mehr auf dem Server sind';

  @override
  String get syncNow => 'Jetzt synchronisieren';

  @override
  String get syncing => 'Synchronisiere...';

  @override
  String get syncCompletedSuccessfully =>
      'Synchronisation erfolgreich abgeschlossen!';

  @override
  String get syncCancelled => 'Synchronisation abgebrochen.';

  @override
  String syncError(String error) {
    return 'Fehler: $error';
  }

  @override
  String get nextcloudErrorInvalidShareLink =>
      'Der Nextcloud-Freigabelink ist nicht mehr gültig.';

  @override
  String get nextcloudErrorShareInaccessible =>
      'Die Nextcloud-Freigabe ist nicht mehr erreichbar.';

  @override
  String get nextcloudErrorConnectionTimeout =>
      'Die Verbindung zu Nextcloud ist in ein Timeout gelaufen.';

  @override
  String get nextcloudErrorConnectionFailed =>
      'Verbindung zu Nextcloud fehlgeschlagen. Bitte Internetverbindung und Freigabelink prüfen.';

  @override
  String get nextcloudErrorDownloadStalled =>
      'Der Download wurde nach 15 Minuten ohne Datenempfang abgebrochen.';

  @override
  String get nextcloudErrorInvalidUrlEmpty => 'URL ist leer.';

  @override
  String get nextcloudErrorInvalidUrlScheme =>
      'Ungültiges URL-Schema. Bitte http oder https verwenden.';

  @override
  String get nextcloudErrorInvalidUrlNoHost => 'Ungültige URL. Host fehlt.';

  @override
  String nextcloudErrorInvalidUrlFormat(String error) {
    return 'Ungültiges URL-Format: $error';
  }

  @override
  String nextcloudErrorUnknown(String error) {
    return 'Nextcloud-Synchronisation fehlgeschlagen: $error';
  }

  @override
  String get neverSynced => 'Noch nie synchronisiert';

  @override
  String get lastSyncJustNow => 'Letzte Sync: Gerade eben';

  @override
  String lastSyncMinutesAgo(int minutes) {
    return 'Letzte Sync: vor $minutes Min';
  }

  @override
  String lastSyncHoursAgo(int hours) {
    return 'Letzte Sync: vor $hours Stunden';
  }

  @override
  String lastSyncDate(String date) {
    return 'Letzte Sync: $date';
  }

  @override
  String get sectionDisplaySchedule => 'Nachtruhe';

  @override
  String get dayNightSchedule => 'Nachts ausschalten';

  @override
  String get dayNightScheduleSubtitle =>
      'Der Bildschirm wird zu festen Zeiten dunkel';

  @override
  String get dayStartsAt => 'Einschalten um';

  @override
  String get nightStartsAt => 'Ausschalten um';

  @override
  String get differentNightTimeOnFridaysAndSaturdays =>
      'Freitag und Samstag andere Zeit';

  @override
  String get differentNightTimeFridaysAndSaturdays =>
      'Ausschalten am Freitag und Samstag um';

  @override
  String get nativeScreenOff => 'Bildschirm ganz ausschalten';

  @override
  String get deviceAdminExplanation =>
      'Ohne Geräte-Admin-Erlaubnis wird er nur schwarz';

  @override
  String get grantDeviceAdmin => 'Erlauben';

  @override
  String get screenLockWarning =>
      'Wacht nur wieder auf, wenn in Android keine Bildschirmsperre (PIN, Muster, Passwort) eingestellt ist';

  @override
  String get deviceAdminActive => 'Geräte-Admin aktiv';

  @override
  String get deviceAdminUninstallWarning =>
      'Um diese App zu deinstallieren, muss zuerst die Geräte-Admin-Berechtigung in den Android-Einstellungen deaktiviert werden.';

  @override
  String get openDeviceAdminSettings => 'Einstellungen öffnen';

  @override
  String get startOnBoot => 'Beim Einschalten starten';

  @override
  String get startOnBootSubtitle =>
      'Öffnet die Diashow, sobald der Rahmen hochfährt';

  @override
  String get keepAppRunning => 'App am Laufen halten';

  @override
  String get keepAppRunningSubtitle =>
      'Verhindert, dass Android die App bei wenig Speicher beendet';

  @override
  String get notificationPermissionRequired =>
      'Benachrichtigungs-Berechtigung wird für \'App am Laufen halten\' benötigt';

  @override
  String get autoUpdateTitle => 'Automatische Updates';

  @override
  String get autoUpdateSubtitle =>
      'Regelmäßig auf GitHub nach neuen Versionen suchen und sie anbieten';

  @override
  String get autoUpdateFdroidNote =>
      'Nur für Installationen über GitHub. Wenn du die App über F-Droid installiert hast, lass dies aus und aktualisiere über F-Droid.';

  @override
  String get autoUpdateSilentTitle => 'Ohne Rückfrage installieren';

  @override
  String get autoUpdateSilentSubtitle =>
      'Device Owner erkannt: Updates können lautlos im Hintergrund installiert werden.';

  @override
  String get autoUpdateCheckNow => 'Jetzt prüfen';

  @override
  String get autoUpdateUpToDate => 'Du bist auf dem neuesten Stand.';

  @override
  String get updateAvailableTitle => 'Update verfügbar';

  @override
  String updateAvailableMessage(String version) {
    return 'Version $version ist verfügbar. Jetzt herunterladen und installieren?';
  }

  @override
  String get updateDownloading => 'Wird heruntergeladen…';

  @override
  String get updateSkip => 'Überspringen';

  @override
  String get updateDownloadInstall => 'Herunterladen & installieren';

  @override
  String versionLabel(String version) {
    return 'Version $version';
  }

  @override
  String get testVersions => 'Testversionen';

  @override
  String get testVersionsSubtitle =>
      'Änderungen ausprobieren, die noch nicht Teil der App sind';

  @override
  String get testVersionsNone => 'Zurzeit gibt es keine neueren Testversionen.';

  @override
  String get testVersionsExplanation =>
      'Diese Versionen können noch Fehler enthalten. Die nächste normale Version ersetzt sie.';

  @override
  String get testVersionChoose => 'Auswählen';

  @override
  String get updateSearchFailed =>
      'Die Suche nach Updates hat nicht geklappt. Ist der Rahmen online?';

  @override
  String get updateRestartNote =>
      'Android fragt eventuell noch einmal nach. Nach dem Update startet die Diashow wieder.';

  @override
  String get updateChecking => 'Der Download wird geprüft…';

  @override
  String get updateWaitingForAndroid =>
      'Bitte bestätige die Frage von Android.';

  @override
  String get updateInstalling =>
      'Wird installiert. Die App startet gleich neu…';

  @override
  String get updateInstallAsRoot => 'Mit Root installieren';

  @override
  String get updateRootNote =>
      'Falls die Frage von Android nicht erscheint oder nicht funktioniert, kann dieses gerootete Gerät das Update auch ohne sie installieren.';

  @override
  String get updateTryAgain => 'Erneut versuchen';

  @override
  String get updateClose => 'Schließen';

  @override
  String get updateProblemDownload =>
      'Das Herunterladen hat nicht geklappt. Bitte versuche es später noch einmal.';

  @override
  String get updateProblemDamaged =>
      'Die heruntergeladene Datei ist beschädigt und wurde nicht installiert.';

  @override
  String get updateProblemWrongApp =>
      'Die heruntergeladene Datei ist eine andere App und wurde nicht installiert.';

  @override
  String get updateProblemWrongSignature =>
      'Die heruntergeladene Datei stammt nicht vom Hersteller dieser App und wurde nicht installiert.';

  @override
  String get updateProblemNotNewer =>
      'Die heruntergeladene Version ist nicht neuer als die installierte.';

  @override
  String get updateProblemCancelled =>
      'Das Update wurde nicht installiert, weil die Frage von Android nicht bestätigt wurde.';

  @override
  String get updateProblemInstall =>
      'Android konnte das Update nicht installieren.';

  @override
  String get keepAliveDialogTitle => 'App am Laufen halten';

  @override
  String get keepAliveWhatDoes => 'Was macht diese Funktion?';

  @override
  String get keepAliveWhatDoesExplanation =>
      'Diese Funktion hält die Bilderrahmen-App dauerhaft am Laufen, auch wenn das Gerät wenig Arbeitsspeicher hat.';

  @override
  String get keepAliveWhyNeed => 'Wofür brauche ich das?';

  @override
  String get keepAliveWhyNeedExplanation =>
      'Auf älteren Geräten mit wenig RAM kann Android die App beenden, um Speicher freizugeben. Dies verhindert das, indem die App als Vordergrunddienst läuft.';

  @override
  String get keepAliveWhatHappens => 'Was passiert dann?';

  @override
  String get keepAliveWhatHappensExplanation =>
      '• Eine kleine Benachrichtigung erscheint in der Statusleiste\n• Die App wird weniger wahrscheinlich von Android beendet\n• Ab Android 13 musst du die Benachrichtigungs-Berechtigung erteilen';

  @override
  String get keepAliveDisableAnytime =>
      'Du kannst dies jederzeit in den Einstellungen deaktivieren.';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get enable => 'Aktivieren';

  @override
  String get about => 'Über';

  @override
  String aboutSubtitle(String version) {
    return 'Open Photo Frame v$version';
  }

  @override
  String get noPhotosFound => 'Keine Fotos gefunden';

  @override
  String get tapCenterToOpenSettings =>
      'Tippe auf die Bildschirmmitte um Einstellungen zu öffnen';

  @override
  String get screenOrientation => 'Bildschirmausrichtung';

  @override
  String get screenOrientationAuto => 'Automatisch';

  @override
  String get screenOrientationPortraitUp => 'Hoch';

  @override
  String get screenOrientationPortraitDown => 'Hoch gedreht';

  @override
  String get screenOrientationLandscapeLeft => 'Quer';

  @override
  String get screenOrientationLandscapeRight => 'Quer gedreht';

  @override
  String get deletePhoto => 'Foto löschen';

  @override
  String get deletePhotoTitle => 'Dieses Foto löschen?';

  @override
  String get deletePhotoText =>
      'Es wird endgültig von diesem Rahmen gelöscht. Wird der Ordner synchronisiert, zum Beispiel mit Syncthing, verschwindet es auch auf den anderen Geräten.';

  @override
  String get deletePhotoConfirm => 'Löschen';

  @override
  String get deletePhotoFailed =>
      'Das Foto konnte nicht gelöscht werden. Möglicherweise darf die App in diesem Ordner nichts ändern.';

  @override
  String get reviewNewPhotos => 'Neue Fotos durchsehen';

  @override
  String reviewArrived(String time) {
    return 'Angekommen: $time';
  }

  @override
  String get reviewSwipeSideways => 'Seitlich wischen: nächstes Foto';

  @override
  String get reviewLastPhoto => 'Das ist das letzte Foto';

  @override
  String get reviewSwipeUpDown =>
      'Hoch oder runter wischen: Ausschnitt verschieben';

  @override
  String get reviewDone => 'Fertig';

  @override
  String get addPhotos => 'Fotos hinzufügen';

  @override
  String get addPhotosTitle => 'Fotos vom Handy senden';

  @override
  String get addPhotosSubtitle =>
      'QR-Code scannen und Fotos auswählen, ohne App und ohne Konto';

  @override
  String get addPhotosShowCode => 'QR-Code zeigen';

  @override
  String get addPhotosStepWifi =>
      'Verbinde das Handy mit demselben WLAN wie diesen Rahmen.';

  @override
  String get addPhotosStepScan =>
      'Richte die Kamera des Handys auf den Code und öffne den Link.';

  @override
  String get addPhotosStepChoose => 'Wähle am Handy Fotos und Videos aus.';

  @override
  String get addPhotosReceiving => 'Wird empfangen…';

  @override
  String addPhotosSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count neue Dateien sind angekommen',
      one: '1 neue Datei ist angekommen',
    );
    return '$_temp0';
  }

  @override
  String addPhotosDuplicates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count waren schon hier',
      one: '1 war schon hier',
    );
    return '$_temp0';
  }

  @override
  String get addPhotosNoWifi =>
      'Der Rahmen ist nicht mit dem WLAN verbunden. Sobald er es ist, erscheint hier der Code.';

  @override
  String get addPhotosNotWritable =>
      'Die App darf im Fotoordner nichts speichern. Wähle in den Einstellungen einen anderen Ordner oder erlaube der App den Zugriff auf den Speicher.';

  @override
  String get addPhotosAppHint =>
      'Auf Android-Handys geht es noch einfacher mit der App „An Rahmen senden“. Die Seite hinter dem Code hilft beim Einrichten.';

  @override
  String get phoneApp => 'App „An Rahmen senden“';

  @override
  String get phoneAppSubtitle =>
      'Verbundene Handys können jederzeit Fotos senden. Trennen gilt für alle Handys.';

  @override
  String get phoneAppDisconnect => 'Alle trennen';

  @override
  String get allow => 'Erlauben';

  @override
  String get openByItself => 'Von selbst öffnen';

  @override
  String get openByItselfSubtitle =>
      'Das blockiert Android bisher. Die Diashow braucht es, um nach dem Einschalten, am Morgen und nach Updates zu starten. Android nennt es „Über anderen Apps einblenden“.';

  @override
  String get fileAccess => 'Fotos empfangen und löschen';

  @override
  String get fileAccessSubtitle =>
      'Android lässt die App die Fotos bisher nur ansehen. Erlaube den Zugriff auf alle Dateien.';

  @override
  String get permissionPageMissing =>
      'Dieses Gerät hat dafür keine Einstellungsseite. Die Erlaubnis lässt sich am Computer mit ADB erteilen, siehe README auf GitHub.';

  @override
  String get updateProblemRefused =>
      'Der Hersteller dieses Geräts sperrt die Installation von Apps, auch mit Root. Dieses Update lässt sich nur am Computer installieren.';

  @override
  String get fileAccessStillMissing =>
      'Die App kann im Fotoordner noch nichts ändern. Starte den Rahmen neu. Falls das nicht hilft, siehe README auf GitHub.';
}
