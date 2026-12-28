import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/domain/models/photo_order.dart';

PhotoEntry photo(
  String path, {
  int fileYear = 2020,
  int? takenYear,
  (double, double)? at,
}) => PhotoEntry(
  file: File(path),
  date: DateTime(fileYear),
  sizeBytes: 1,
)..setExifMetadata(
  captureDate: takenYear == null ? null : DateTime(takenYear),
  latitude: at?.$1,
  longitude: at?.$2,
);

List<String> sortedPaths(
  List<PhotoEntry> photos,
  PhotoOrder order, {
  bool reverse = false,
}) => [
  for (final photo in sortPhotos(photos, order, reverse: reverse))
    photo.file.path,
];

void main() {
  test('by date taken, or else by the date of the file', () {
    final photos = [
      photo('/new', takenYear: 2024),
      photo('/undated', fileYear: 2015),
      photo('/old', takenYear: 2001),
    ];
    expect(sortedPaths(photos, PhotoOrder.date), ['/old', '/undated', '/new']);
    expect(sortedPaths(photos, PhotoOrder.date, reverse: true), [
      '/new',
      '/undated',
      '/old',
    ]);
  });

  test('by name, whatever the folder or the case, with numbers in order', () {
    final photos = [
      photo('/a/IMG_10.jpg'),
      photo('/b/img_2.jpg'),
      photo('/z/apple.jpg'),
      photo('/c/IMG_002.jpg'),
    ];
    final expected = [
      '/z/apple.jpg',
      '/b/img_2.jpg',
      '/c/IMG_002.jpg',
      '/a/IMG_10.jpg',
    ];
    expect(sortedPaths(photos, PhotoOrder.name), expected);
    expect(sortedPaths(photos, PhotoOrder.name, reverse: true).first, expected.last);
  });

  test('numbers too long for an integer are compared', () {
    expect(compareNatural('9' * 30, '1${'0' * 30}'), isNegative);
    expect(compareNatural('a0', 'a'), isPositive);
    expect(compareNatural('a00', 'a0'), 0);
  });

  test('photos of a place come together, those without a place last', () {
    const vienna = (48.21, 16.37);
    const nearVienna = (48.25, 16.45);
    const rome = (41.9, 12.5);
    final photos = [
      photo('/no place', takenYear: 1990),
      photo('/vienna late', takenYear: 2023, at: nearVienna),
      photo('/rome', takenYear: 2010, at: rome),
      photo('/vienna early', takenYear: 2005, at: vienna),
    ];
    expect(sortedPaths(photos, PhotoOrder.place), [
      '/vienna early',
      '/vienna late',
      '/rome',
      '/no place',
    ]);
  });

  test('distance from Vienna to Rome', () {
    expect(distanceKm(48.21, 16.37, 41.9, 12.5), closeTo(765, 10));
  });
}
