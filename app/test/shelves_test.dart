import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/library/shelves.dart';
import 'package:marginalia/models/models.dart';

Book _book(String title, {String? genre}) =>
    Book(id: newId(), title: title, genre: genre);

void main() {
  group('genreSections', () {
    test('orders genres by book count descending, not alphabetically', () {
      final sections = genreSections([
        _book('A', genre: 'Children\'s'),
        _book('B', genre: 'Sci-Fi'),
        _book('C', genre: 'Sci-Fi'),
        _book('D', genre: 'Sci-Fi'),
        _book('E', genre: 'Romance'),
        _book('F', genre: 'Romance'),
      ]);
      expect(
        [for (final s in sections) s.genre],
        ['Sci-Fi', 'Romance', 'Children\'s'],
      );
    });

    test('breaks count ties alphabetically', () {
      final sections = genreSections([
        _book('A', genre: 'Zebra Studies'),
        _book('B', genre: 'Astronomy'),
      ]);
      expect([for (final s in sections) s.genre], ['Astronomy', 'Zebra Studies']);
    });

    test('Uncategorized sorts last even when it is the biggest shelf', () {
      final sections = genreSections([
        _book('A'),
        _book('B'),
        _book('C'),
        _book('D', genre: 'Fantasy'),
      ]);
      expect([for (final s in sections) s.genre], ['Fantasy', uncategorized]);
      expect(sections.last.books, hasLength(3));
    });

    test('books inside a section sort by title, case-insensitive', () {
      final sections = genreSections([
        _book('zenith', genre: 'Fantasy'),
        _book('Aurora', genre: 'Fantasy'),
        _book('Meridian', genre: 'Fantasy'),
      ]);
      expect(
        [for (final b in sections.single.books) b.title],
        ['Aurora', 'Meridian', 'zenith'],
      );
    });

    test('empty input yields no sections', () {
      expect(genreSections(const []), isEmpty);
    });
  });
}
