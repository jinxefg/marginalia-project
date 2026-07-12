import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/catalog/genres.dart';
import 'package:marginalia/models/models.dart';

void main() {
  group('genreFromSubjects', () {
    test('maps Google Books BISAC-style categories', () {
      expect(genreFromSubjects(['Fiction / Fantasy / Epic']), 'Fantasy');
      expect(genreFromSubjects(['Fiction / Science Fiction / Space Opera']),
          'Science Fiction');
      expect(genreFromSubjects(['Biography & Autobiography / Literary Figures']),
          'Biography & Memoir');
      expect(genreFromSubjects(['Self-Help / Personal Growth']), 'Self-Help');
      expect(genreFromSubjects(['Young Adult Fiction / Fantasy']), 'Fantasy');
    });

    test('maps Open Library subject soup', () {
      expect(
        genreFromSubjects(['Fantasy fiction', 'Magic', 'English literature']),
        'Fantasy',
      );
      expect(
        genreFromSubjects(['Detective and mystery stories', 'Fiction']),
        'Mystery',
      );
      expect(genreFromSubjects(['Ghost stories']), 'Horror');
      expect(genreFromSubjects(['Love stories']), 'Romance');
    });

    test('a strong signal anywhere beats a weak one first', () {
      expect(
        genreFromSubjects(['Fiction', 'American literature', 'Science fiction']),
        'Science Fiction',
      );
    });

    test('World War as a history subject is History, not Historical Fiction', () {
      expect(
        genreFromSubjects(['World War, 1939-1945', 'History']),
        'History',
      );
    });

    test('generic fiction stays generic; unknown stays null', () {
      expect(genreFromSubjects(['Fiction']), 'Fiction');
      expect(genreFromSubjects(['Zeitschrift']), null);
      expect(genreFromSubjects([]), null);
    });

    test('juvenile fiction shelves as Children\'s before Young Adult', () {
      expect(genreFromSubjects(['Juvenile Fiction / Animals']), "Children's");
      expect(genreFromSubjects(['Young adult fiction']), 'Young Adult');
    });
  });

  group('genreFromShelves', () {
    test('maps hyphenated Goodreads shelf names', () {
      expect(genreFromShelves(['science-fiction']), 'Science Fiction');
      expect(genreFromShelves(['sci-fi']), 'Science Fiction');
      expect(genreFromShelves(['historical-fiction']), 'Historical Fiction');
      expect(genreFromShelves(['young-adult']), 'Young Adult');
      expect(genreFromShelves(['graphic-novels']), 'Graphic Novels');
      expect(genreFromShelves(['non-fiction']), 'Nonfiction');
      expect(genreFromShelves(['self-help']), 'Self-Help');
    });

    test('a genre shelf wins over organizational ones', () {
      expect(genreFromShelves(['favorites', 'owned', 'fantasy']), 'Fantasy');
    });

    test('organizational-only shelves stay uncategorized', () {
      expect(genreFromShelves(['favorites', 'owned', 'tbr', '2024-reads']), null);
      expect(genreFromShelves([]), null);
    });
  });

  group('Book.genre', () {
    test('round-trips through json and defaults null', () {
      final b = Book(id: 'b1', title: 'Piranesi', genre: 'Fantasy');
      final back = Book.fromJson(b.toJson());
      expect(back.genre, 'Fantasy');

      final legacy = Book.fromJson(
        Book(id: 'b2', title: 'Old Doc').toJson(),
      );
      expect(legacy.genre, isNull);
      // Pre-genre documents (build ≤5) simply lack the key.
      expect(Book(id: 'b3', title: 'X').toJson().containsKey('genre'), isFalse);
    });
  });
}
