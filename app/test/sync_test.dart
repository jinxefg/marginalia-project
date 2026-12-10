import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';
import 'package:marginalia/sync/engine.dart';
import 'package:marginalia/sync/remote.dart';

/// In-memory stand-in for Supabase: same semantics as the real tables
/// (upsert by id, insert-ignore for events), plus call counting so tests
/// can assert a no-op sync really is a no-op.
class FakeRemote implements SyncRemote {
  final books = <String, RemoteRow>{};
  final quotes = <String, RemoteRow>{};
  final notes = <String, RemoteRow>{};
  final events = <String, RemoteRow>{};
  int writes = 0;

  /// Simulates a backend whose schema predates the notes migration.
  bool notesTableExists = true;

  @override
  Future<List<RemoteRow>> fetchBooks() async => books.values.toList();
  @override
  Future<List<RemoteRow>> fetchQuotes() async => quotes.values.toList();
  @override
  Future<List<RemoteRow>> fetchNotes() async {
    if (!notesTableExists) throw const MissingCollectionException('notes');
    return notes.values.toList();
  }

  @override
  Future<List<RemoteRow>> fetchEvents() async => events.values.toList();

  @override
  Future<void> upsertBooks(List<RemoteRow> rows) async {
    writes++;
    for (final r in rows) {
      books[r.id] = r;
    }
  }

  @override
  Future<void> upsertQuotes(List<RemoteRow> rows) async {
    writes++;
    for (final r in rows) {
      quotes[r.id] = r;
    }
  }

  @override
  Future<void> upsertNotes(List<RemoteRow> rows) async {
    if (!notesTableExists) throw const MissingCollectionException('notes');
    writes++;
    for (final r in rows) {
      notes[r.id] = r;
    }
  }

  @override
  Future<void> insertEvents(List<RemoteRow> rows) async {
    writes++;
    for (final r in rows) {
      events.putIfAbsent(r.id, () => r);
    }
  }
}

Future<MarginaliaStore> freshStore() async {
  final store = MarginaliaStore(InMemoryStorage());
  await store.load();
  return store;
}

void main() {
  test('first sync pushes the whole local library', () async {
    final store = await freshStore();
    final remote = FakeRemote();
    final book = await store.addBook(Book(id: 'b1', title: 'Piranesi'));
    await store.setStatus(book, BookStatus.reading);
    await store.addQuote(text: 'The Beauty of the House', bookId: 'b1');

    final report = await SyncEngine(store, remote).sync();

    expect(remote.books.length, 1);
    expect(remote.quotes.length, 1);
    // bookAdded + started + quoteSaved
    expect(remote.events.length, 3);
    expect(report.pulled, 0);
    expect(report.pushed, 5);
  });

  test('rating + quick review ride the event path to another device', () async {
    final a = await freshStore();
    final remote = FakeRemote();
    final book = await a.addBook(Book(id: 'b1', title: 'Piranesi'));
    await a.rateBook(book, 5);
    await a.setReview(book, 'A house made of statues and tides.');
    await SyncEngine(a, remote).sync();

    // They land as generic event rows — no new table, no schema change.
    expect(remote.events.length, 3); // bookAdded + rated + reviewed

    final b = await freshStore();
    await SyncEngine(b, remote).sync();
    expect(b.ratingOf('b1'), 5);
    expect(b.reviewOf('b1'), 'A house made of statues and tides.');
  });

  test('second device pulls everything, then a re-sync is a no-op', () async {
    final a = await freshStore();
    final remote = FakeRemote();
    final book = await a.addBook(Book(id: 'b1', title: 'Piranesi'));
    await a.setStatus(book, BookStatus.reading);
    await a.addQuote(text: 'The Beauty of the House', bookId: 'b1');
    await SyncEngine(a, remote).sync();

    final b = await freshStore();
    final pull = await SyncEngine(b, remote).sync();
    expect(b.books.single.title, 'Piranesi');
    expect(b.books.single.status, BookStatus.reading);
    expect(b.quotes.single.text, 'The Beauty of the House');
    expect(b.events.length, 3);
    expect(pull.pulled, 5);
    expect(pull.pushed, 0);

    final before = remote.writes;
    final again = await SyncEngine(b, remote).sync();
    expect(again.changedAnything, false);
    expect(remote.writes, before, reason: 'no-op sync must not write');
  });

  test('book status conflict: newest write wins on both devices', () async {
    final a = await freshStore();
    final b = await freshStore();
    final remote = FakeRemote();
    await a.addBook(Book(id: 'b1', title: 'Piranesi'));
    await SyncEngine(a, remote).sync();
    await SyncEngine(b, remote).sync();

    // A marks reading, then B marks finished (later). Deterministic times,
    // in the future so they beat the wall-clock stamps from the setup syncs.
    await a.setStatus(a.books.single, BookStatus.reading);
    a.books.single.updatedAt = DateTime.utc(2100, 1, 1);
    await b.setStatus(b.books.single, BookStatus.finished);
    b.books.single.updatedAt = DateTime.utc(2100, 1, 2);

    await SyncEngine(a, remote).sync(); // A pushes reading
    await SyncEngine(b, remote).sync(); // B sees older remote, pushes finished
    await SyncEngine(a, remote).sync(); // A pulls B's win

    expect(a.books.single.status, BookStatus.finished);
    expect(b.books.single.status, BookStatus.finished);
    expect(remote.books['b1']!.data['status'], 'finished');
  });

  test('quote deletion propagates via tombstone', () async {
    final a = await freshStore();
    final b = await freshStore();
    final remote = FakeRemote();
    await a.addQuote(text: 'doomed quote');
    await SyncEngine(a, remote).sync();
    await SyncEngine(b, remote).sync();
    expect(b.quotes.length, 1);

    await a.deleteQuote(a.quotes.single);
    await SyncEngine(a, remote).sync();
    expect(remote.quotes.values.single.deleted, true);

    await SyncEngine(b, remote).sync();
    expect(b.quotes, isEmpty);
    expect(b.quoteTombstones, isNotEmpty);
  });

  test('quote deleted before ever syncing still deletes the peer copy', () async {
    final a = await freshStore();
    final b = await freshStore();
    final remote = FakeRemote();

    // Both devices hold the same quote (e.g. from a shared Kindle import
    // that predates sync) — simulate by seeding identical docs.
    final q = await a.addQuote(text: 'shared highlight');
    b.quotes.add(Quote.fromJson(q.toJson()));

    // A deletes it while offline, THEN syncs for the first time.
    await a.deleteQuote(a.quotes.single);
    await SyncEngine(a, remote).sync();

    await SyncEngine(b, remote).sync();
    expect(b.quotes, isEmpty);
  });

  test('re-saving on another device after deletion resurrects the quote', () async {
    final a = await freshStore();
    final b = await freshStore();
    final remote = FakeRemote();
    await a.addQuote(text: 'phoenix');
    await SyncEngine(a, remote).sync();
    await SyncEngine(b, remote).sync();

    final id = a.quotes.single.id;
    await a.deleteQuote(a.quotes.single);
    a.quoteTombstones[id] = DateTime.utc(2100, 1, 1);
    await SyncEngine(a, remote).sync();

    // B edits/re-saves the same quote id AFTER the deletion.
    final old = b.quotes.single;
    b.quotes[0] = Quote(
      id: old.id,
      text: 'phoenix, risen',
      savedAt: old.savedAt,
      updatedAt: DateTime.utc(2100, 1, 2),
    );
    await SyncEngine(b, remote).sync();

    await SyncEngine(a, remote).sync();
    expect(a.quotes.single.text, 'phoenix, risen');
    expect(a.quoteTombstones, isEmpty);
  });

  test('events union without duplicates and stay chronological', () async {
    final a = await freshStore();
    final b = await freshStore();
    final remote = FakeRemote();
    await a.addQuote(text: 'from A', savedAt: DateTime.utc(2026, 1, 2));
    await b.addQuote(text: 'from B', savedAt: DateTime.utc(2026, 1, 1));

    await SyncEngine(a, remote).sync();
    await SyncEngine(b, remote).sync();
    await SyncEngine(a, remote).sync();

    expect(a.events.length, 2);
    expect(b.events.length, 2);
    expect(remote.events.length, 2);
    expect(a.events.first.at.isBefore(a.events.last.at), true);
  });

  test('pre-sync documents (no updatedAt) lose to any synced copy', () async {
    final j = Book(id: 'b1', title: 'Old').toJson()..remove('updatedAt');
    final old = Book.fromJson(j);
    expect(old.updatedAt.millisecondsSinceEpoch, 0);
  });

  test('notes sync across devices: push, pull, edit LWW, tombstone', () async {
    final a = await freshStore();
    final b = await freshStore();
    final remote = FakeRemote();
    final book = await a.addBook(Book(id: 'b1', title: 'Piranesi'));
    final note = await a.addNote(bookId: book.id, text: 'the House is kind');

    await SyncEngine(a, remote).sync();
    await SyncEngine(b, remote).sync();
    expect(b.notes.single.text, 'the House is kind');
    expect(
      b.events.any((e) => e.type == ReadingEventType.noteAdded),
      isTrue,
    );

    // Edit on A wins on B (newer updatedAt).
    await a.updateNote(note, 'the House is kind to those it loves');
    a.notes.single.updatedAt = DateTime.utc(2100, 1, 1);
    await SyncEngine(a, remote).sync();
    await SyncEngine(b, remote).sync();
    expect(b.notes.single.text, 'the House is kind to those it loves');

    // Delete on B propagates back to A.
    await b.deleteNote(b.notes.single);
    b.noteTombstones[note.id] = DateTime.utc(2100, 1, 2);
    await SyncEngine(b, remote).sync();
    await SyncEngine(a, remote).sync();
    expect(a.notes, isEmpty);
    expect(remote.notes.values.single.deleted, true);
  });

  test('backend without the notes table: notes skipped, everything else syncs', () async {
    final a = await freshStore();
    final remote = FakeRemote()..notesTableExists = false;
    final book = await a.addBook(Book(id: 'b1', title: 'Piranesi'));
    await a.addNote(bookId: book.id, text: 'local-only for now');
    await a.addQuote(text: 'The Beauty of the House', bookId: 'b1');

    final report = await SyncEngine(a, remote).sync();
    expect(report.notesSkipped, true);
    expect(remote.books.length, 1);
    expect(remote.quotes.length, 1);
    expect(remote.notes, isEmpty);
    expect(a.notes.single.text, 'local-only for now'); // untouched locally

    // Migration runs → next round pushes the note and clears the flag.
    remote.notesTableExists = true;
    final after = await SyncEngine(a, remote).sync();
    expect(after.notesSkipped, false);
    expect(remote.notes.length, 1);
  });

  test('finished book synced without its event is healed and pushed', () async {
    // A peer (e.g. a device on a pre-heal build) pushed a finished book but
    // never had a finished event to push. The counter would read below the
    // Read shelf until this device heals it — and the heal must propagate so
    // every device converges, not just the one that ran it.
    final remote = FakeRemote();
    final orphan = Book(
      id: 'b1',
      title: 'Orphaned Finish',
      status: BookStatus.finished,
    )..updatedAt = DateTime.utc(2022, 5, 1);
    remote.books['b1'] = RemoteRow(
      id: 'b1',
      data: orphan.toJson(),
      updatedAt: orphan.updatedAt,
    );
    remote.events['e1'] = RemoteRow(
      id: 'e1',
      data: ReadingEvent(
        id: 'e1',
        at: DateTime.utc(2022, 4, 1),
        type: ReadingEventType.bookAdded,
        bookId: 'b1',
      ).toJson(),
      updatedAt: DateTime.utc(2022, 4, 1),
    );

    final b = await freshStore();
    await SyncEngine(b, remote).sync();

    // Local: exactly one finished event, deterministic id, dated at the add.
    final finished = b.events
        .where((e) => e.type == ReadingEventType.finished && e.bookId == 'b1');
    expect(finished, hasLength(1));
    expect(finished.single.id, 'finished-backfill-b1');
    // Remote got the healed event too, so the peer converges on next sync.
    expect(remote.events.containsKey('finished-backfill-b1'), true);

    // And it's idempotent: a second round adds nothing and writes nothing.
    final before = remote.writes;
    final again = await SyncEngine(b, remote).sync();
    expect(again.changedAnything, false);
    expect(remote.writes, before);
  });
}
