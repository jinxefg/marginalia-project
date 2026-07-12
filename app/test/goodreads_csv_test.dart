import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/import/goodreads_csv.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';

// A realistic slice of a Goodreads export: Excel-armored ISBNs, a quoted
// title with a comma, a multi-line review with embedded quotes, all three
// exclusive shelves, an unrated book, and a book with no ISBN.
const goodreadsCsv =
    'Book Id,Title,Author,Author l-f,Additional Authors,ISBN,ISBN13,My Rating,'
    'Average Rating,Publisher,Binding,Number of Pages,Year Published,'
    'Original Publication Year,Date Read,Date Added,Bookshelves,'
    'Bookshelves with positions,Exclusive Shelf,My Review,Spoiler,'
    'Private Notes,Read Count,Owned Copies\r\n'
    '13651,The Dispossessed,Ursula K. Le Guin,"Le Guin, Ursula K.",,'
    '="0061054887",="9780061054884",5,4.25,Harper,Paperback,387,1994,1974,'
    '2024/03/04,2024/02/01,favorites,favorites (#1),read,'
    '"A masterpiece.\nAnnares is ""home"" now.",,,1,0\r\n'
    '89717,"Slouching Towards Bethlehem: Essays, Annotated",Joan Didion,'
    '"Didion, Joan","Jane Smith, John Doe",="",="9780374531386",0,4.21,FSG,'
    'Paperback,238,2008,1968,,2026/06/15,,,currently-reading,,,'
    '"Lent to Sam<br/>get it back",1,0\r\n'
    '999,Day Zero Draft,Allysa,,,="",="",0,0,,,,,,,2026/07/01,,,to-read,,,,0,0\r\n';

void main() {
  group('parseCsv', () {
    test('handles quoted fields, embedded commas, newlines, and "" escapes', () {
      final rows = parseCsv('a,"b,c","d\ne","f""g"\r\nh,,i,');
      expect(rows, [
        ['a', 'b,c', 'd\ne', 'f"g'],
        ['h', '', 'i', ''],
      ]);
    });

    test('drops blank records and survives a BOM + missing trailing newline', () {
      final rows = parseCsv('\u{FEFF}x,y\n\n\nz,w');
      expect(rows, [
        ['x', 'y'],
        ['z', 'w'],
      ]);
    });
  });

  group('parseGoodreadsCsv', () {
    test('maps rows: shelves, ratings, dates, ISBN armor, extra authors', () {
      final books = parseGoodreadsCsv(goodreadsCsv);
      expect(books.length, 3);

      final disp = books[0];
      expect(disp.title, 'The Dispossessed');
      expect(disp.authors, ['Ursula K. Le Guin']);
      expect(disp.isbn13, '9780061054884');
      expect(disp.pageCount, 387);
      expect(disp.rating, 5);
      expect(disp.status, BookStatus.finished);
      expect(disp.dateRead, DateTime(2024, 3, 4));
      expect(disp.dateAdded, DateTime(2024, 2, 1));

      final slouching = books[1];
      expect(slouching.title, 'Slouching Towards Bethlehem: Essays, Annotated');
      expect(slouching.authors, ['Joan Didion', 'Jane Smith', 'John Doe']);
      expect(slouching.status, BookStatus.reading);
      expect(slouching.rating, 0);
      expect(slouching.dateRead, isNull);
      expect(slouching.review, isNull);
      // Goodreads' <br/> line breaks come out as real newlines.
      expect(slouching.privateNotes, 'Lent to Sam\nget it back');

      final draft = books[2];
      expect(draft.isbn13, isNull);
      expect(draft.status, BookStatus.wantToRead);
    });

    test('returns empty for a CSV that is not a Goodreads export', () {
      expect(parseGoodreadsCsv('name,email\nAllysa,a@b.c\n'), isEmpty);
      expect(parseGoodreadsCsv(''), isEmpty);
    });
  });

  group('importGoodreadsBooks', () {
    test('creates books with events at their original Goodreads dates', () async {
      final store = MarginaliaStore(InMemoryStorage());
      await store.load();

      final (added, updated, notesAdded) =
          await store.importGoodreadsBooks(parseGoodreadsCsv(goodreadsCsv));
      expect(added, 3);
      expect(updated, 0);
      expect(notesAdded, 2); // Dispossessed review + Slouching private note

      final disp = store.books.firstWhere((b) => b.isbn13 == '9780061054884');
      expect(disp.source, Sources.goodreads);
      expect(disp.status, BookStatus.finished);
      expect(disp.coverUrl, contains('covers.openlibrary.org/b/isbn/9780061054884'));

      final finished = store.events
          .firstWhere((e) => e.type == ReadingEventType.finished && e.bookId == disp.id);
      expect(finished.at, DateTime(2024, 3, 4)); // Date Read, not import time

      final rated = store.events
          .firstWhere((e) => e.type == ReadingEventType.rated && e.bookId == disp.id);
      expect(rated.data['rating'], 5);

      final reading = store.books.firstWhere((b) => b.isbn13 == '9780374531386');
      expect(
        store.events.any((e) => e.type == ReadingEventType.started && e.bookId == reading.id),
        isTrue,
      );
    });

    test('categorizes books from their Goodreads shelves', () async {
      // Header + two rows: a fantasy read and a book with only an
      // organizational shelf (stays uncategorized).
      const csv =
          'Title,Author,ISBN,ISBN13,My Rating,Number of Pages,Date Read,'
          'Date Added,Bookshelves,Exclusive Shelf,My Review,Private Notes\r\n'
          'The Name of the Wind,Patrick Rothfuss,="",="9780756404741",5,662,'
          '2023/01/01,2022/12/01,"fantasy, favorites",read,,\r\n'
          'Some Memoir,A. Writer,="",="9780000000001",4,200,2023/02/01,'
          '2023/01/15,"owned, tbr",read,,\r\n';

      final books = parseGoodreadsCsv(csv);
      expect(books.first.shelves, ['fantasy', 'favorites']);

      final store = MarginaliaStore(InMemoryStorage());
      await store.load();
      await store.importGoodreadsBooks(books);

      final wind = store.books.firstWhere((b) => b.title == 'The Name of the Wind');
      expect(wind.genre, 'Fantasy');
      final memoir = store.books.firstWhere((b) => b.title == 'Some Memoir');
      expect(memoir.genre, isNull); // only organizational shelves
    });

    test('re-import backfills genre onto a book imported blank', () async {
      final store = MarginaliaStore(InMemoryStorage());
      await store.load();
      // First pass: no Bookshelves column at all → book lands uncategorized.
      const bare =
          'Title,ISBN13,Exclusive Shelf\r\nDune,="9780441013593",read\r\n';
      await store.importGoodreadsBooks(parseGoodreadsCsv(bare));
      expect(store.books.single.genre, isNull);

      // She reshelved on Goodreads and re-synced: now it carries a genre.
      const tagged =
          'Title,ISBN13,Bookshelves,Exclusive Shelf\r\n'
          'Dune,="9780441013593","science-fiction",read\r\n';
      final (added, updated, _) =
          await store.importGoodreadsBooks(parseGoodreadsCsv(tagged));
      expect(added, 0);
      expect(updated, 1); // genre backfill counts as an update
      expect(store.books.single.genre, 'Science Fiction');
    });

    test('re-importing the same export is a no-op', () async {
      final store = MarginaliaStore(InMemoryStorage());
      await store.load();
      await store.importGoodreadsBooks(parseGoodreadsCsv(goodreadsCsv));
      final eventCount = store.events.length;

      final (added, updated, notesAdded) =
          await store.importGoodreadsBooks(parseGoodreadsCsv(goodreadsCsv));
      expect(added, 0);
      expect(updated, 0);
      expect(notesAdded, 0);
      expect(store.events.length, eventCount);
      expect(store.books.length, 3);
      expect(store.notes.length, 2);
    });

    test('matches existing books by title and only upgrades their status', () async {
      final store = MarginaliaStore(InMemoryStorage());
      await store.load();
      // Same title as the CSV's finished book, added manually as to-read.
      await store.addBook(Book(id: newId(), title: 'the dispossessed'));

      final (added, updated, _) =
          await store.importGoodreadsBooks(parseGoodreadsCsv(goodreadsCsv));
      expect(added, 2); // the other two rows
      expect(updated, 1);

      final book = store.books.firstWhere((b) => b.title == 'the dispossessed');
      expect(book.status, BookStatus.finished);
      expect(book.source, Sources.manual); // matched, not recreated

      // Rating landed on the matched book, and a second import changes nothing.
      expect(
        store.events.any((e) => e.type == ReadingEventType.rated && e.bookId == book.id),
        isTrue,
      );
      final (a2, u2, n2) = await store.importGoodreadsBooks(parseGoodreadsCsv(goodreadsCsv));
      expect((a2, u2, n2), (0, 0, 0));
    });

    test('never downgrades a finished book back to the shelf', () async {
      final store = MarginaliaStore(InMemoryStorage());
      await store.load();
      final book = await store.addBook(Book(id: newId(), title: 'Day Zero Draft'));
      await store.setStatus(book, BookStatus.finished);

      await store.importGoodreadsBooks(parseGoodreadsCsv(goodreadsCsv));
      expect(book.status, BookStatus.finished); // CSV says to-read; local wins
    });

    test('reviews and private notes become book notes at original dates', () async {
      final store = MarginaliaStore(InMemoryStorage());
      await store.load();
      await store.importGoodreadsBooks(parseGoodreadsCsv(goodreadsCsv));

      final disp = store.books.firstWhere((b) => b.isbn13 == '9780061054884');
      final review = store.notesForBook(disp.id).single;
      expect(review.text, 'A masterpiece.\nAnnares is "home" now.');
      expect(review.source, Sources.goodreads);
      expect(review.createdAt, DateTime(2024, 3, 4)); // Date Read, not import time

      final slouching = store.books.firstWhere((b) => b.isbn13 == '9780374531386');
      final note = store.notesForBook(slouching.id).single;
      expect(note.text, 'Lent to Sam\nget it back');
      expect(note.createdAt, DateTime(2026, 6, 15)); // no Date Read → Date Added

      // Each note carries a noteAdded event at the same original date.
      final noteEvents =
          store.events.where((e) => e.type == ReadingEventType.noteAdded).toList();
      expect(noteEvents.length, 2);
      expect(noteEvents.every((e) => e.data['noteId'] != null), isTrue);
    });
  });
}
