// Based on FilenameDate by Simon Séhier (saimonn),
// https://github.com/saimonn/LibrePhotoFrame, GPL-3.0.

/// `YYYYMMDD`, possibly followed by `HHMM` or `HHMMSS` (and milliseconds).
final _compact = RegExp(
  r'(?<!\d)(\d{4})(\d{2})(\d{2})(?:[ _\-T]?(\d{2})(\d{2})(\d{2})?\d*)?(?!\d)',
);

/// `YYYY-MM-DD`, possibly followed by `HH-MM` or `HH-MM-SS`. The time can also
/// be written with dots and after "at" (WhatsApp on a computer).
final _separated = RegExp(
  r'(?<!\d)(\d{4})[-_.](\d{1,2})[-_.](\d{1,2})'
  r'(?:(?:[ _\-T]| at )(\d{1,2})[-_.:](\d{2})(?:[-_.:](\d{2}))?)?(?!\d)',
);

/// The date in the file name of [path], or null if there is none.
///
/// Messengers remove the data inside a photo, so its name is often all that is
/// left, for example `IMG-20241225-WA0001.jpg` from WhatsApp or
/// `IMG_20241225_143000.jpg` from many cameras. Without a time it is midnight.
DateTime? dateFromFileName(String path) {
  final name = path
      .split(RegExp(r'[/\\]'))
      .last
      // Syncthing adds the date of the conflict, not of the photo
      .replaceFirst(RegExp(r'\.sync-conflict-.*'), '');
  for (final pattern in [_compact, _separated]) {
    for (final match in pattern.allMatches(name)) {
      final date = _toDate([
        for (var i = 1; i <= 6; i++) int.parse(match.group(i) ?? '0'),
      ]);
      if (date != null) return date;
    }
  }
  return null;
}

DateTime? _toDate(List<int> parts) {
  final [year, month, day, hour, minute, second] = parts;
  final date = DateTime(year, month, day);
  // Any other number can look like a date. DateTime turns February 30 into
  // March 1 or 2, so compare.
  if (date.month != month || date.day != day) return null;
  if (year < 1900 ||
      date.isAfter(DateTime.now().add(const Duration(days: 1)))) {
    return null;
  }
  final hasTime = hour < 24 && minute < 60 && second < 60;
  return hasTime ? DateTime(year, month, day, hour, minute, second) : date;
}
