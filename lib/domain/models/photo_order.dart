import 'dart:math';

import 'photo_entry.dart';

// Based on the photo order by Michael Taylor (mtayloooor),
// https://github.com/mtayloooor/OpenPhotoFrame, GPL-3.0.

/// The order in which the slideshow goes through the photos.
enum PhotoOrder {
  /// Random. Every photo comes once before any repeats, newer ones rather early.
  shuffle,

  /// By the date a photo was taken (also from its name), or else the date of its
  /// file.
  date,

  /// By file name, with numbers in order (IMG_2 before IMG_10).
  name,

  /// Photos of the same place together, places in the order of their first
  /// photo. Photos without a place come last.
  place;

  /// True if the order can also run backwards.
  bool get hasDirection => this == date || this == name;

  /// True if the order depends on data inside the photo files.
  bool get needsMetadata => this == date || this == place;
}

/// Photos within this distance of a place's center belong to it.
const double placeRadiusKm = 25;

/// Sorts [photos] by [order], which must not be [PhotoOrder.shuffle].
///
/// Photos that are equal in this order are sorted by path, so the result is
/// always the same for the same photos.
List<PhotoEntry> sortPhotos(
  List<PhotoEntry> photos,
  PhotoOrder order, {
  bool reverse = false,
}) {
  switch (order) {
    case PhotoOrder.shuffle:
      throw ArgumentError.value(order, 'order', 'is not sorted');
    case PhotoOrder.date:
      return _sorted<DateTime>(
        photos,
        _dateOf,
        (a, b) => a.compareTo(b),
        reverse: reverse,
      );
    case PhotoOrder.name:
      return _sorted<String>(
        photos,
        (photo) => photo.file.path.split(RegExp(r'[/\\]')).last.toLowerCase(),
        compareNatural,
        reverse: reverse,
      );
    case PhotoOrder.place:
      return _sortedByPlace(photos);
  }
}

DateTime _dateOf(PhotoEntry photo) => photo.captureDate ?? photo.date;

List<PhotoEntry> _sorted<K>(
  List<PhotoEntry> photos,
  K Function(PhotoEntry) keyOf,
  int Function(K, K) compare, {
  bool reverse = false,
}) {
  final keyed = [for (final photo in photos) (keyOf(photo), photo)]
    ..sort((a, b) {
      final result = compare(a.$1, b.$1);
      if (result != 0) return reverse ? -result : result;
      return a.$2.file.path.compareTo(b.$2.file.path);
    });
  return [for (final (_, photo) in keyed) photo];
}

/// Compares runs of digits by their value and everything else by character.
int compareNatural(String a, String b) {
  var i = 0, j = 0;
  while (i < a.length && j < b.length) {
    if (_isDigit(a, i) && _isDigit(b, j)) {
      // Without leading zeros the longer number is the larger one
      while (i < a.length && a[i] == '0') {
        i++;
      }
      while (j < b.length && b[j] == '0') {
        j++;
      }
      final startA = i, startB = j;
      while (i < a.length && _isDigit(a, i)) {
        i++;
      }
      while (j < b.length && _isDigit(b, j)) {
        j++;
      }
      final byLength = (i - startA) - (j - startB);
      if (byLength != 0) return byLength;
      final byValue = a.substring(startA, i).compareTo(b.substring(startB, j));
      if (byValue != 0) return byValue;
    } else {
      final result = a.codeUnitAt(i) - b.codeUnitAt(j);
      if (result != 0) return result;
      i++;
      j++;
    }
  }
  return (a.length - i) - (b.length - j);
}

bool _isDigit(String text, int index) {
  final unit = text.codeUnitAt(index);
  return unit >= 0x30 && unit <= 0x39;
}

class _Place {
  final List<PhotoEntry> photos = [];
  double _latitudeSum = 0;
  double _longitudeSum = 0;

  void add(PhotoEntry photo) {
    photos.add(photo);
    _latitudeSum += photo.latitude!;
    _longitudeSum += photo.longitude!;
  }

  double distanceTo(PhotoEntry photo) => distanceKm(
    _latitudeSum / photos.length,
    _longitudeSum / photos.length,
    photo.latitude!,
    photo.longitude!,
  );
}

List<PhotoEntry> _sortedByPlace(List<PhotoEntry> photos) {
  final places = <_Place>[];
  final withoutPlace = <PhotoEntry>[];
  for (final photo in sortPhotos(photos, PhotoOrder.date)) {
    if (!photo.hasLocation) {
      withoutPlace.add(photo);
      continue;
    }
    _Place? nearest;
    var nearestDistance = double.infinity;
    for (final place in places) {
      final distance = place.distanceTo(photo);
      if (distance < nearestDistance) {
        nearest = place;
        nearestDistance = distance;
      }
    }
    if (nearest == null || nearestDistance > placeRadiusKm) {
      places.add(nearest = _Place());
    }
    nearest.add(photo);
  }
  return [for (final place in places) ...place.photos, ...withoutPlace];
}

/// Great-circle distance in kilometers.
double distanceKm(double lat1, double lon1, double lat2, double lon2) {
  double radians(double degrees) => degrees * pi / 180;
  double squaredSine(double angle) => pow(sin(angle / 2), 2).toDouble();
  final h =
      squaredSine(radians(lat2 - lat1)) +
      cos(radians(lat1)) *
          cos(radians(lat2)) *
          squaredSine(radians(lon2 - lon1));
  return 2 * 6371 * asin(min(1, sqrt(h)));
}
