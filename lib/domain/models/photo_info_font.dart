import 'dart:ui' show FontFeature;

/// The fonts offered for the photo info. All of them are stored in the app.
enum PhotoInfoFont {
  standard(null, null),
  rougeScript('RougeScript', 'Rouge Script'),
  // Style set 1 replaces the looped school t, which is hard to read in names
  // like Hallstatt, with a t that has a plain crossbar
  playwriteAustria(
    'PlaywriteAT',
    'Playwrite Österreich',
    features: [FontFeature.enable('ss01')],
  ),
  courgette('Courgette', 'Courgette'),
  playwriteGrundschrift('PlaywriteDEGrund', 'Playwrite Grundschrift');

  const PhotoInfoFont(this.family, this.displayName, {this.features});

  /// Font family in pubspec.yaml, or null for the font of the app.
  final String? family;

  /// Name shown in the settings, or null for the font of the app.
  final String? displayName;

  final List<FontFeature>? features;
}
