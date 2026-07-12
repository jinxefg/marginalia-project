import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/library/shelf_browse.dart';
import 'package:marginalia/models/models.dart';

BrowseEntry entry(
  String title, {
  List<String> authors = const [],
  String? genre,
  int rating = 0,
  DateTime? finishedAt,
  DateTime? addedAt,
}) =>
    BrowseEntry(
      Book(
        id: title,
        title: title,
        authors: authors,
        genre: genre,
        status: BookStatus.finished,
      ),
      rating: rating,
      finishedAt: finishedAt,
      addedAt: addedAt,
    );

List<String> titles(List<Book> books) => [for (final b in books) b.title];

void main() {
  group('search', () {
    final shelf = [
      entry('The Left Hand of Darkness', authors: ['Ursula K. Le Guin']),
      entry('Piranesi', authors: ['Susanna Clarke']),
      entry('Jane Eyre', authors: ['Charlotte Brontë']),
    ];

    test('matches title substring, case-insensitively', () {
      expect(titles(browseShelf(shelf, query: 'piran')), ['Piranesi']);
      expect(titles(browseShelf(shelf, query: 'DARKNESS')),
          ['The Left Hand of Darkness']);
    });

    test('matches author', () {
      expect(titles(browseShelf(shelf, query: 'clarke')), ['Piranesi']);
    });

    test('folds accents so ascii finds the diacritic', () {
      expect(titles(browseShelf(shelf, query: 'bronte')), ['Jane Eyre']);
    });

    test('empty query returns the whole shelf', () {
      expect(browseShelf(shelf).length, 3);
    });

    test('no match returns empty', () {
      expect(browseShelf(shelf, query: 'zzzz'), isEmpty);
    });
  });

  group('genre filter', () {
    final shelf = [
      entry('A', genre: 'Fantasy'),
      entry('B', genre: 'Fantasy'),
      entry('C', genre: 'History'),
      entry('D'), // uncategorized
    ];

    test('filters to one genre', () {
      expect(titles(browseShelf(shelf, genre: 'Fantasy')), ['A', 'B']);
    });

    test('null genre keeps everything', () {
      expect(browseShelf(shelf).length, 4);
    });

    test('uncategorized books filter under the Uncategorized bucket', () {
      expect(titles(browseShelf(shelf, genre: 'Uncategorized')), ['D']);
    });

    test('shelfGenres lists genres present, uncategorized last', () {
      final gs = shelfGenres([for (final e in shelf) e.book]);
      expect(gs.last, 'Uncategorized');
      expect(gs.toSet(), {'Fantasy', 'History', 'Uncategorized'});
    });
  });

  group('sort', () {
    test('title A–Z', () {
      final shelf = [entry('Beta'), entry('alpha'), entry('Gamma')];
      expect(titles(browseShelf(shelf, sort: ShelfSort.titleAsc)),
          ['alpha', 'Beta', 'Gamma']);
    });

    test('author A–Z', () {
      final shelf = [
        entry('X', authors: ['Zadie Smith']),
        entry('Y', authors: ['Ada Palmer']),
      ];
      expect(titles(browseShelf(shelf, sort: ShelfSort.authorAsc)), ['Y', 'X']);
    });

    test('rating high→low, unrated last, ties by title', () {
      final shelf = [
        entry('Three', rating: 3),
        entry('Unrated'),
        entry('Five', rating: 5),
        entry('AlsoFive', rating: 5),
      ];
      expect(titles(browseShelf(shelf, sort: ShelfSort.ratingDesc)),
          ['AlsoFive', 'Five', 'Three', 'Unrated']);
    });

    test('recently read, never-finished last', () {
      final shelf = [
        entry('Old', finishedAt: DateTime(2020, 1, 1)),
        entry('Never'),
        entry('New', finishedAt: DateTime(2024, 6, 1)),
      ];
      expect(titles(browseShelf(shelf, sort: ShelfSort.dateReadDesc)),
          ['New', 'Old', 'Never']);
    });

    test('recently added, no-date last', () {
      final shelf = [
        entry('First', addedAt: DateTime(2019, 1, 1)),
        entry('Missing'),
        entry('Latest', addedAt: DateTime(2023, 1, 1)),
      ];
      expect(titles(browseShelf(shelf, sort: ShelfSort.dateAddedDesc)),
          ['Latest', 'First', 'Missing']);
    });
  });

  test('search + filter + sort compose', () {
    final shelf = [
      entry('Dune', authors: ['Frank Herbert'], genre: 'Fantasy', rating: 5),
      entry('Dune Messiah', authors: ['Frank Herbert'], genre: 'Fantasy', rating: 3),
      entry('Dubliners', authors: ['James Joyce'], genre: 'Fiction', rating: 4),
    ];
    final r = browseShelf(shelf,
        query: 'du', genre: 'Fantasy', sort: ShelfSort.ratingDesc);
    expect(titles(r), ['Dune', 'Dune Messiah']);
  });
}
