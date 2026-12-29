import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/ui/widgets/photo_info_overlay.dart';

void main() {
  setUpAll(initializeDateFormatting);

  Future<void> show(WidgetTester tester, {required bool showDetails}) =>
      tester.pumpWidget(
        MaterialApp(
          home: PhotoInfoOverlay(
            photo: PhotoEntry(
              file: File('a.jpg'),
              date: DateTime(2026),
              sizeBytes: 1,
            )..setExifMetadata(captureDate: DateTime(2025, 7, 14)),
            position: 'bottomRight',
            locationName: 'Hallstatt',
            comment: 'Unser Ausflug',
            showDetails: showDetails,
          ),
        ),
      );

  testWidgets('shows the comment above the date and the location', (tester) async {
    await show(tester, showDetails: true);
    final texts = tester.widgetList<Text>(find.byType(Text)).toList();
    expect(texts, hasLength(3));
    expect(texts.first.data, 'Unser Ausflug');
    expect(texts.last.data, 'Hallstatt');
  });

  testWidgets('shows only the comment if the photo info is off', (tester) async {
    await show(tester, showDetails: false);
    expect(tester.widget<Text>(find.byType(Text)).data, 'Unser Ausflug');
  });
}
