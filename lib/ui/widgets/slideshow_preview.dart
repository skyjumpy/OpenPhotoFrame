import 'dart:io';

import 'package:flutter/material.dart';

import '../../domain/models/photo_entry.dart';
import '../../domain/models/photo_info_font.dart';
import 'clock_overlay.dart';
import 'photo_info_overlay.dart';
import 'settings_controls.dart';

/// Small picture of the slideshow with the real clock and photo info overlays,
/// so that the preview always matches what the frame will show.
class SlideshowPreview extends StatelessWidget {
  const SlideshowPreview({
    super.key,
    required this.semanticLabel,
    this.clockSize,
    this.clockPosition = 'bottomRight',
    this.photoInfoSize,
    this.photoInfoPosition = 'bottomLeft',
    this.showLocation = false,
    this.photoInfoFont = PhotoInfoFont.standard,
  });

  final String semanticLabel;

  /// Null hides the clock.
  final String? clockSize;
  final String clockPosition;

  /// Null hides the photo info.
  final String? photoInfoSize;
  final String photoInfoPosition;
  final bool showLocation;
  final PhotoInfoFont photoInfoFont;

  static final _samplePhoto = PhotoEntry(
    file: File(''),
    date: DateTime(2025, 7, 14),
    sizeBytes: 0,
  )..setExifMetadata(captureDate: DateTime(2025, 7, 14));

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.of(context);
    return Semantics(
      image: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(maxWidth: 640 * s, maxHeight: 360 * s),
        padding: EdgeInsets.all(8 * s),
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: SettingsColors.control, width: 8 * s),
          borderRadius: BorderRadius.circular(16 * s),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8 * s),
          child: FittedBox(
            child: SizedBox.fromSize(
              size: MediaQuery.sizeOf(context),
              child: CustomPaint(
                painter: const _LandscapePainter(),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (photoInfoSize != null)
                      PhotoInfoOverlay(
                        photo: _samplePhoto,
                        position: photoInfoPosition,
                        size: photoInfoSize!,
                        locationName: showLocation ? 'Hallstatt' : null,
                        font: photoInfoFont,
                      ),
                    if (clockSize != null)
                      ClockOverlay(size: clockSize!, position: clockPosition),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LandscapePainter extends CustomPainter {
  const _LandscapePainter();

  static const _far = [
    Offset(0, .64), Offset(.2, .3), Offset(.34, .51), Offset(.52, .19),
    Offset(.73, .57), Offset(.85, .42), Offset(1, .63),
  ];
  static const _near = [
    Offset(0, .79), Offset(.25, .6), Offset(.5, .75), Offset(.75, .63),
    Offset(1, .78),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF7BA7C2),
    );
    canvas.drawCircle(
      Offset(size.width * .67, size.height * .29),
      size.shortestSide * .095,
      Paint()..color = const Color(0xFFFFE2A0),
    );
    _drawRidge(canvas, size, _far, const Color(0xFF486B80));
    _drawRidge(canvas, size, _near, const Color(0xFF274552));
  }

  void _drawRidge(Canvas canvas, Size size, List<Offset> points, Color color) {
    canvas.drawPath(
      Path()..addPolygon([
        for (final p in points) Offset(p.dx * size.width, p.dy * size.height),
        size.bottomRight(Offset.zero),
        size.bottomLeft(Offset.zero),
      ], true),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_LandscapePainter oldDelegate) => false;
}
