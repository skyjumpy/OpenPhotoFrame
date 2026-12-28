/// A version of this app, such as "1.12.1" or the test build "1.12.1-dev.21".
class AppVersion implements Comparable<AppVersion> {
  const AppVersion._(this.name, this._numbers, this._build);

  final String name;
  final List<int> _numbers;

  /// Number of a test build, or null for a release.
  final int? _build;

  static final _pattern = RegExp(
    r'^(\d{1,9})\.(\d{1,9})\.(\d{1,9})(?:-dev\.(\d{1,9}))?$',
  );

  /// Returns null if [name] is not a version of this app.
  static AppVersion? tryParse(String name) {
    final match = _pattern.firstMatch(name);
    if (match == null) return null;
    final build = match.group(4);
    return AppVersion._(name, [
      for (var i = 1; i <= 3; i++) int.parse(match.group(i)!),
    ], build == null ? null : int.parse(build));
  }

  /// A release is newer than the test builds that led to it.
  @override
  int compareTo(AppVersion other) {
    for (var i = 0; i < _numbers.length; i++) {
      final order = _numbers[i].compareTo(other._numbers[i]);
      if (order != 0) return order;
    }
    if (_build == other._build) return 0;
    if (_build == null) return 1;
    if (other._build == null) return -1;
    return _build.compareTo(other._build);
  }

  bool operator >(AppVersion other) => compareTo(other) > 0;

  @override
  String toString() => name;
}
