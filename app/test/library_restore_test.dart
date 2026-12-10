import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/export/library_export.dart';
import 'package:marginalia/import/library_restore.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';

final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

/// A store with a small, deterministic library — a finished+rated book, a
/// plain want-to-read, a live quote, a note, and a deleted quote (so there's
/// a tombstone in the backup too).
Future<MarginaliaStore> _seed() async {
  final store = MarginaliaStore(InMemoryStorage());
  await store.load();

  final dune = Book(
    id: 'b1',
    title: 'Dune',
    authors: const ['Frank Herbert'],
    isbn13: '9780441013593',
    genre: 'Science Fiction',
    pageCount: 412,
  );
  await store.addBook(dune);
  await store.setStatus(dune, BookStatus.finished);

  await store.addBook(
      Book(id: 'b2', title: 'Piranesi', authors: const ['Susanna Clarke']));

  await store.addQuote(
      text: 'Fear is the mind-killer.', attribution: 'Herbert', bookId: 'b1');
  final doomed = await store.addQuote(text: 'to be deleted', attribution: 'x');
  await store.deleteQuote(doomed); // leaves a tombstone

  await store.addNote(bookId: 'b1', text: 'A desert epic.');
  return store;
}

String _backupOf(MarginaliaStore store) => buildBackupJson(store);

Future<MarginaliaStore> _empty() async {
  final store = MarginaliaStore(InMemoryStorage());
  await store.load();
  return store;
}

void main() {
  group('restore into an empty library', () {
    test('round-trips every collection and the tombstone', () async {
      final source = await _seed();
      final target = await _empty();
      final r = await restoreBackupJson(target, _backupOf(source));

      expect(r.booksAdded, 2);
      expect(r.quotesAdded, 1); // the live one; the deleted quote stays dead
      expect(r.notesAdded, 1);
      expect(r.eventsAdded, greaterThan(0));
      expect(target.books.map((b) => b.id).toSet(), {'b1', 'b2'});
      expect(target.quotes.single.text, 'Fear is the mind-killer.');
      expect(target.notes.single.text, 'A desert epic.');
      expect(target.quoteTombstones.length, 1);
      expect(target.quotes.any((q) => q.text == 'to be deleted'), isFalse);
    });

    test('persists so a reload sees the restored library', () async {
      final source = await _seed();
      final storage = InMemoryStorage();
      final target = MarginaliaStore(storage);
      await target.load();
      await restoreBackupJson(target, _backupOf(source));

      final reloaded = MarginaliaStore(storage);
      await reloaded.load();
      expect(reloaded.books.length, 2);
      expect(reloaded.quotes.length, 1);
      expect(reloaded.notes.length, 1);
    });

    test('a finished book lights the sky (finished event present)', () async {
      final source = await _seed();
      final target = await _empty();
      await restoreBackupJson(target, _backupOf(source));
      final hasFinished = target.events.any(
        (e) => e.type == ReadingEventType.finished && e.bookId == 'b1',
      );
      expect(hasFinished, isTrue);
    });
  });

  group('idempotence', () {
    test('restoring the same backup twice is a no-op the second time',
        () async {
      final source = await _seed();
      final json = _backupOf(source);
      final target = await _empty();

      await restoreBackupJson(target, json);
      final r2 = await restoreBackupJson(target, json);

      expect(r2.changedAnything, isFalse);
      expect(r2.booksAdded, 0);
      expect(r2.booksUpdated, 0);
      expect(r2.quotesAdded, 0);
      expect(r2.quotesUpdated, 0);
      expect(r2.quotesDeleted, 0);
      expect(r2.notesAdded, 0);
      expect(r2.eventsAdded, 0);
      expect(target.books.length, 2);
      expect(target.quotes.length, 1);
      expect(target.notes.length, 1);
    });

    test('restoring a backup of yourself changes nothing', () async {
      final store = await _seed();
      final json = _backupOf(store);
      final before = store.toDocument().toString();
      final r = await restoreBackupJson(store, json);
      expect(r.changedAnything, isFalse);
      expect(store.toDocument().toString(), before);
    });
  });

  group('merge semantics', () {
    test('newer backup copy wins; older is ignored (LWW)', () async {
      // addBook() bumps updatedAt to now(), so set the books directly to pin
      // the timestamps the merge resolves on.
      final target = await _empty();
      target.books.add(
          Book(id: 'b1', title: 'Old Title', updatedAt: DateTime.utc(2020)));
      await target.persistAfterSync();
      final source = await _empty();
      source.books.add(
          Book(id: 'b1', title: 'New Title', updatedAt: DateTime.utc(2026)));
      await source.persistAfterSync();
      final r1 = await restoreBackupJson(target, _backupOf(source));
      expect(target.books.single.title, 'New Title');
      expect(r1.booksUpdated, 1);

      final target2 = await _empty();
      target2.books.add(
          Book(id: 'b1', title: 'Local Newest', updatedAt: DateTime.utc(2027)));
      await target2.persistAfterSync();
      final old = await _empty();
      old.books.add(
          Book(id: 'b1', title: 'Stale Backup', updatedAt: DateTime.utc(2021)));
      await old.persistAfterSync();
      final r = await restoreBackupJson(target2, _backupOf(old));
      expect(target2.books.single.title, 'Local Newest');
      expect(r.booksUpdated, 0);
    });

    test('merges disjoint libraries without clobbering local-only data',
        () async {
      final target = await _empty();
      await target.addBook(Book(id: 'local1', title: 'Local Only'));
      final source = await _empty();
      await source.addBook(Book(id: 'backup1', title: 'Backup Only'));

      final r = await restoreBackupJson(target, _backupOf(source));
      expect(r.booksAdded, 1);
      expect(target.books.map((b) => b.id).toSet(), {'local1', 'backup1'});
    });

    test('backup tombstone deletes a live local row it postdates', () async {
      final target = await _empty();
      target.quotes.add(Quote(
          id: 'q1', text: 'keep or kill', savedAt: DateTime.utc(2024)));
      await target.persistAfterSync();

      // Backup carries a tombstone for that same id, dated after the save.
      final source = await _empty();
      source.quoteTombstones['q1'] = DateTime.utc(2025);
      await source.persistAfterSync();

      final r = await restoreBackupJson(target, _backupOf(source));
      expect(r.quotesDeleted, 1);
      expect(target.quotes.any((x) => x.id == 'q1'), isFalse);
      expect(target.quoteTombstones.containsKey('q1'), isTrue);
    });

    test('a local edit newer than a backup tombstone survives', () async {
      final target = await _empty();
      target.quotes.add(Quote(
        id: 'q9',
        text: 'edited late',
        savedAt: DateTime.utc(2024),
        updatedAt: DateTime.utc(2026),
      ));
      await target.persistAfterSync();

      final source = await _empty();
      source.quoteTombstones['q9'] = DateTime.utc(2025);
      await source.persistAfterSync();

      final r = await restoreBackupJson(target, _backupOf(source));
      expect(r.quotesDeleted, 0);
      expect(target.quotes.any((x) => x.id == 'q9'), isTrue);
    });

    test('backup row re-saved after a local deletion resurrects it', () async {
      // Local deleted q5 at 2024; backup has it saved/edited at 2026.
      final target = await _empty();
      target.quoteTombstones['q5'] = DateTime.utc(2024);
      await target.persistAfterSync();

      final source = await _empty();
      source.quotes.add(Quote(
        id: 'q5',
        text: 'back from the dead',
        savedAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ));
      await source.persistAfterSync();

      final r = await restoreBackupJson(target, _backupOf(source));
      expect(r.quotesAdded, 1);
      expect(target.quotes.any((x) => x.id == 'q5'), isTrue);
      expect(target.quoteTombstones.containsKey('q5'), isFalse);
    });

    test('events union by id — no duplicates, foreign events pulled in',
        () async {
      final target = await _empty();
      target.events.add(ReadingEvent(
          id: 'shared', at: _epoch, type: ReadingEventType.bookAdded));
      await target.persistAfterSync();

      final source = await _empty();
      source.events.add(ReadingEvent(
          id: 'shared', at: _epoch, type: ReadingEventType.bookAdded));
      source.events.add(ReadingEvent(
          id: 'fresh', at: _epoch, type: ReadingEventType.started));
      await source.persistAfterSync();

      final r = await restoreBackupJson(target, _backupOf(source));
      expect(r.eventsAdded, 1);
      expect(target.events.where((e) => e.id == 'shared').length, 1);
      expect(target.events.any((e) => e.id == 'fresh'), isTrue);
    });
  });

  group('bad input', () {
    test('invalid JSON throws a friendly RestoreException', () async {
      final target = await _empty();
      expect(() => restoreBackupJson(target, 'not json {'),
          throwsA(isA<RestoreException>()));
    });

    test('a backup from another app is rejected', () async {
      final target = await _empty();
      expect(
          () => restoreBackupJson(
              target, '{"app":"someOtherApp","library":{}}'),
          throwsA(isA<RestoreException>()));
    });

    test('a JSON blob with no library data is rejected', () async {
      final target = await _empty();
      expect(() => restoreBackupJson(target, '{"hello":"world"}'),
          throwsA(isA<RestoreException>()));
    });

    test('accepts a bare library document (no envelope)', () async {
      final source = await _seed();
      final bare = jsonEncode(source.toDocument());
      final target = await _empty();
      final r = await restoreBackupJson(target, bare);
      expect(r.booksAdded, 2);
      expect(r.exportedAt, isNull); // no envelope → no timestamp
    });

    test('reads the envelope exportedAt timestamp', () async {
      final source = await _seed();
      final target = await _empty();
      final r = await restoreBackupJson(target, _backupOf(source));
      expect(r.exportedAt, isNotNull);
    });

    test('a bad file leaves the current library untouched', () async {
      final target = await _seed();
      final before = target.toDocument().toString();
      try {
        await restoreBackupJson(target, 'garbage');
      } on RestoreException {
        // expected
      }
      expect(target.toDocument().toString(), before);
    });
  });
}
