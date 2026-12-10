import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/import/kindle_clippings.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';

const clippingsFile = '''
The Dispossessed (Ursula K. Le Guin)
- Your Highlight on page 42 | location 640-642 | Added on Sunday, March 3, 2024 11:15:32 PM

You cannot buy the revolution.
==========
The Dispossessed (Ursula K. Le Guin)
- Your Highlight on page 90 | location 1301-1305 | Added on Monday, March 4, 2024 8:10:00 AM

To be whole is to be part.
==========
Piranesi (Clarke, Susanna)
- Your Bookmark on page 77 | location 1100 | Added on Sunday, March 3, 2024 9:01:02 AM

==========
''';

void main() {
  test('addBook records an event and persists a loadable document', () async {
    final storage = InMemoryStorage();
    final store = MarginaliaStore(storage);
    await store.load();

    await store.addBook(Book(id: newId(), title: 'Piranesi', authors: const ['Susanna Clarke']));
    expect(store.events.single.type, ReadingEventType.bookAdded);

    final reloaded = MarginaliaStore(storage);
    await reloaded.load();
    expect(reloaded.books.single.title, 'Piranesi');
    expect(reloaded.events.single.type, ReadingEventType.bookAdded);
  });

  test('notes: add/edit/delete round-trip through persistence', () async {
    final storage = InMemoryStorage();
    final store = MarginaliaStore(storage);
    await store.load();
    final book = await store.addBook(Book(id: newId(), title: 'Piranesi'));

    final note = await store.addNote(bookId: book.id, text: 'first thought');
    expect(
      store.events.last.type == ReadingEventType.noteAdded &&
          store.events.last.data['noteId'] == note.id,
      isTrue,
    );

    await store.updateNote(note, 'second thought');
    final other = await store.addNote(bookId: book.id, text: 'doomed');
    await store.deleteNote(other);

    final reloaded = MarginaliaStore(storage);
    await reloaded.load();
    expect(reloaded.notesForBook(book.id).single.text, 'second thought');
    expect(reloaded.noteTombstones.keys, [other.id]);
    // Deleting the note keeps its history: the event log is append-only.
    expect(
      reloaded.events.where((e) => e.type == ReadingEventType.noteAdded).length,
      2,
    );
  });

  test('status changes log started/finished events, but not back-to-shelf', () async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    final book = await store.addBook(Book(id: newId(), title: 'B'));

    await store.setStatus(book, BookStatus.reading);
    await store.setStatus(book, BookStatus.finished);
    await store.setStatus(book, BookStatus.wantToRead);

    final types = store.events.map((e) => e.type).toList();
    expect(types, [
      ReadingEventType.bookAdded,
      ReadingEventType.started,
      ReadingEventType.finished,
    ]);
  });

  test('rateBook: records a rated event, latest wins, 0 clears', () async {
    final storage = InMemoryStorage();
    final store = MarginaliaStore(storage);
    await store.load();
    final book = await store.addBook(Book(id: 'b1', title: 'B'));

    expect(store.ratingOf('b1'), 0); // unrated to start

    await store.rateBook(book, 4);
    expect(store.ratingOf('b1'), 4);

    await store.rateBook(book, 2); // change of heart — latest wins
    expect(store.ratingOf('b1'), 2);

    // Same value again is a no-op (no second event).
    final before = store.events.length;
    await store.rateBook(book, 2);
    expect(store.events.length, before);

    await store.rateBook(book, 0); // clear
    expect(store.ratingOf('b1'), 0);

    // Out-of-range is clamped.
    await store.rateBook(book, 9);
    expect(store.ratingOf('b1'), 5);

    // Survives a reload — it's in the log.
    final reloaded = MarginaliaStore(storage);
    await reloaded.load();
    expect(reloaded.ratingOf('b1'), 5);
    expect(
      reloaded.events.where((e) => e.type == ReadingEventType.rated),
      isNotEmpty,
    );
  });

  test('setReview: single free-text review, latest wins, empty clears', () async {
    final storage = InMemoryStorage();
    final store = MarginaliaStore(storage);
    await store.load();
    final book = await store.addBook(Book(id: 'b1', title: 'B'));

    expect(store.reviewOf('b1'), '');

    await store.setReview(book, '  Luminous and strange.  '); // trimmed
    expect(store.reviewOf('b1'), 'Luminous and strange.');

    await store.setReview(book, 'Still thinking about it.'); // replaces
    expect(store.reviewOf('b1'), 'Still thinking about it.');

    final before = store.events.length;
    await store.setReview(book, 'Still thinking about it.'); // no-op
    expect(store.events.length, before);

    await store.setReview(book, '   '); // clears
    expect(store.reviewOf('b1'), '');

    final reloaded = MarginaliaStore(storage);
    await reloaded.load();
    expect(reloaded.reviewOf('b1'), '');
  });

  test('kindle import creates books + quotes with original dates', () async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();

    final (quotesAdded, booksAdded) =
        await store.importKindleClippings(parseMyClippings(clippingsFile));

    expect(quotesAdded, 2); // bookmark ignored
    expect(booksAdded, 1); // both highlights are the same book
    expect(store.books.single.title, 'The Dispossessed');
    expect(store.books.single.source, Sources.kindle);

    final quote = store.quotes.firstWhere((q) => q.text.contains('revolution'));
    expect(quote.attribution, 'Ursula K. Le Guin, The Dispossessed');
    expect(quote.location, 'page 42 · loc 640-642');
    expect(quote.savedAt, DateTime(2024, 3, 3, 23, 15, 32));
    expect(quote.source, Sources.kindle);

    // Events carry the highlight's original date → history feeds stats.
    final saveEvents =
        store.events.where((e) => e.type == ReadingEventType.quoteSaved);
    expect(saveEvents.map((e) => e.at.year), everyElement(2024));
  });

  test('re-importing the same file is a no-op (idempotent)', () async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    final clippings = parseMyClippings(clippingsFile);

    await store.importKindleClippings(clippings);
    final (again, booksAgain) = await store.importKindleClippings(clippings);

    expect(again, 0);
    expect(booksAgain, 0);
    expect(store.quotes, hasLength(2));
    expect(store.books, hasLength(1));
  });

  test('import matches existing books case-insensitively', () async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    final existing = await store.addBook(
      Book(id: newId(), title: 'the dispossessed', authors: const ['Ursula K. Le Guin']),
    );

    final (_, booksAdded) =
        await store.importKindleClippings(parseMyClippings(clippingsFile));
    expect(booksAdded, 0);
    expect(store.quotes.first.bookId, existing.id);
  });

  test('corrupt persisted document loads as empty instead of crashing', () async {
    final storage = InMemoryStorage();
    await storage.write('{definitely not json');
    final store = MarginaliaStore(storage);
    await store.load();
    expect(store.loaded, isTrue);
    expect(store.books, isEmpty);
  });

  test('deleting a quote keeps its history event', () async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    final q = await store.addQuote(text: 'Keep me honest.');
    await store.deleteQuote(q);
    expect(store.quotes, isEmpty);
    expect(
      store.events.where((e) => e.type == ReadingEventType.quoteSaved),
      hasLength(1),
    );
  });

  group('finished-star backfill', () {
    // A stored document where a finished book never got its finished event
    // (the early-import / synced-status case). One properly-evented finished
    // book and one to-read book are alongside, to prove they're left alone.
    const doc = '''
{"version":1,
 "books":[
   {"id":"orphan","title":"Orphaned Finish","authors":["A"],"source":"goodreads","status":"finished","updatedAt":"2022-05-01T00:00:00.000Z"},
   {"id":"proper","title":"Has Event","authors":["B"],"source":"manual","status":"finished","updatedAt":"2023-01-01T00:00:00.000Z"},
   {"id":"pending","title":"Still To Read","authors":["C"],"source":"manual","status":"wantToRead","updatedAt":"2023-01-01T00:00:00.000Z"}
 ],
 "events":[
   {"id":"e1","at":"2022-04-01T00:00:00.000Z","type":"bookAdded","bookId":"orphan"},
   {"id":"e2","at":"2023-01-01T00:00:00.000Z","type":"finished","bookId":"proper"}
 ]}''';

    test('backfills a finished event for the orphaned book, leaves others',
        () async {
      final storage = InMemoryStorage();
      await storage.write(doc);
      final store = MarginaliaStore(storage);
      await store.load();

      final finished = store.events
          .where((e) => e.type == ReadingEventType.finished)
          .map((e) => e.bookId)
          .toSet();
      // Both finished books are now stars; the to-read book is not.
      expect(finished, {'orphan', 'proper'});

      final backfilled = store.events.firstWhere((e) => e.bookId == 'orphan' &&
          e.type == ReadingEventType.finished);
      // Deterministic id (so two devices converge) and dated at the add event.
      expect(backfilled.id, 'finished-backfill-orphan');
      expect(backfilled.at, DateTime.parse('2022-04-01T00:00:00.000Z'));
    });

    test('is idempotent — reloading does not add a second event', () async {
      final storage = InMemoryStorage();
      await storage.write(doc);

      await MarginaliaStore(storage).load(); // first load persists the backfill
      final reloaded = MarginaliaStore(storage);
      await reloaded.load(); // reads the persisted doc, must not re-add

      expect(
        reloaded.events.where((e) =>
            e.type == ReadingEventType.finished && e.bookId == 'orphan'),
        hasLength(1),
      );
    });
  });
}
