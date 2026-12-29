import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_photo_frame/domain/models/photo_entry.dart';
import 'package:open_photo_frame/infrastructure/services/photo_review.dart';

PhotoEntry _photo(String name, {double aspectRatio = 1.5}) => PhotoEntry(
  file: File('/$name.jpg'),
  date: DateTime(2020),
  sizeBytes: 1,
)..aspectRatio = aspectRatio;

String? _name(PhotoEntry? photo) =>
    photo?.file.path.replaceAll(RegExp(r'^/|\.jpg$'), '');

void main() {
  /// The photos arrived in the order of the list.
  PhotoReview review(List<PhotoEntry> photos) => PhotoReview(
    photos,
    [for (var i = 0; i < photos.length; i++) DateTime(2026, 1, 1, 0, i)],
    readShape: (_) async {},
  );

  test('goes from the latest to the first and back', () {
    final r = review([_photo('a'), _photo('b'), _photo('c')]);
    expect(_name(r.peekNext()), 'c');
    expect([for (var i = 0; i < 4; i++) _name(r.next())], ['c', 'b', 'a', null]);
    expect(
      [for (var i = 0; i < 3; i++) _name(r.previous())],
      ['b', 'c', null],
    );
    expect(_name(r.next()), 'b');
  });

  test('continues with the next photo after one was deleted', () {
    final [a, b, c] = [_photo('a'), _photo('b'), _photo('c')];
    final r = review([a, b, c]);
    r.next();
    r.next();
    r.update([a, c]);
    expect([_name(r.current()), _name(r.current())], ['a', 'a']);

    r.update([c]); // The last one is gone too
    expect(r.next(), isNull);
    expect(_name(r.previous()), 'c');
    expect(r.previous(), isNull);

    r.update([]);
    expect(r.next(), isNull);
    expect(r.previous(), isNull);
  });

  test('puts photos that arrive meanwhile next', () {
    final [a, b, c] = [_photo('a'), _photo('b'), _photo('c')];
    final r = review([a, b]);
    r.next();
    r.update([a, b, c]);
    expect([_name(r.next()), _name(r.next())], ['c', 'a']);
  });

  test('can be limited to the photos of one upload', () {
    final [a, b, c] = [_photo('a'), _photo('b'), _photo('c')];
    final r = PhotoReview(
      [b],
      [DateTime(2026)],
      readShape: (_) async {},
      only: {b.file.path, c.file.path},
    );
    expect(_name(r.next()), 'b');
    r.update([a, b, _photo('d')]);
    expect(r.peekNext(), isNull);
    r.update([a, b, c]); // Of this upload, but found late
    expect(_name(r.next()), 'c');
    expect(r.next(), isNull);
  });

  test('pairs portrait photos nearby, each photo is shown once', () async {
    final r = review([
      _photo('p3', aspectRatio: 0.75),
      _photo('p2', aspectRatio: 0.75),
      _photo('wide'),
      _photo('p1', aspectRatio: 0.75),
    ]);
    // Asked for in advance and again when it is shown
    expect(_name(await r.partnerFor(r.peekNext()!)), 'p2');
    final first = r.next()!;
    expect(_name(first), 'p1');
    expect(_name(await r.partnerFor(first)), 'p2');

    final wide = r.next()!;
    expect(_name(wide), 'wide');
    expect(await r.partnerFor(wide), isNull);
    final last = r.next()!;
    expect(_name(last), 'p3');
    expect(await r.partnerFor(last), isNull);
    expect(r.next(), isNull);
  });

  test('does not pair new photos with old ones', () async {
    final r = PhotoReview(
      [_photo('old', aspectRatio: 0.75), _photo('new', aspectRatio: 0.75)],
      [DateTime(2026, 1, 1), DateTime(2026, 1, 2)],
      readShape: (_) async {},
    );
    expect(await r.partnerFor(r.next()!), isNull);
    expect(_name(r.next()), 'old');
  });

  test('skips photos that cannot be shown', () {
    final [a, b, c] = [_photo('a'), _photo('b'), _photo('c')];
    final r = review([a, b, c]);
    r.next();
    r.next();
    expect(_name(r.replaceUnplayable(b, backwards: false)), 'a');
    expect(_name(r.previous()), 'c');
    expect(_name(r.replaceUnplayable(c, backwards: true)), 'a');
  });

  test('knows when a file arrived, whatever its own date is', () async {
    final folder = Directory.systemTemp.createTempSync('arrival_test_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final before = DateTime.now().subtract(const Duration(seconds: 2));
    // Like Syncthing and the upload: write, set the date, rename
    final part = File('${folder.path}/.part')..writeAsStringSync('x');
    part.setLastModifiedSync(DateTime(2015));
    final file = part.renameSync('${folder.path}/a.jpg');
    expect(file.lastModifiedSync(), DateTime(2015));
    final [arrival] = await readArrivals([file.path]);
    expect(arrival.isAfter(before), isTrue);
  });
}
