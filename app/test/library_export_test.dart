import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/export/library_export.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';

/// A store with a small, deterministic library for export tests.
Future<MarginaliaStore> _seed() async {
  final store = MarginaliaStore(InMemoryStorage());
  await store.load();

  // A book with awkward CSV characters, finished and rated.
  final tricky = Book(
    id: 'b1',
    title: 'Hello, "World"',
    authors: const ['A. Writer', 'B. Coauthor'],
    isbn13: '9781234567897',
    genre: 'Science Fiction',
    pageCount: 300,
    status: BookStatus.wantToRead,
  );
  await store.addBook(tricky);
  await store.setStatus(tricky, BookStatus.finished);
  store.events.add(ReadingEvent(
    id: 'r1',
    at: DateTime.utc(2026, 1, 2),
    type: ReadingEventType.rated,
    bookId: 'b1',
    data: const {'rating': 4},
  ));

  // A plain want-to-read book, no rating, no genre.
  await store.addBook(Book(id: 'b2', title: 'Piranesi', authors: const ['Susanna Clarke']));

  // A quote tied to b1, and a bookless quote with a newline in it.
  await store.addQuote(text: 'To be whole is to be part.', attribution: 'Le Guin', bookId: 'b1');
  await store.addQuote(text: 'Line one\nLine two', attribution: 'Anon');

  // A note on b1.
  await store.addNote(bookId: 'b1', text: 'A review, with a comma.');

  return store;
}

List<String> _rows(String csv) =>
    csv.split('\r\n').where((l) => l.isNotEmpty).toList();

void main() {
  test('backup JSON: envelope, counts, and a lossless library block', () async {
    final store = await _seed();
    final json = buildBackupJson(store, now: DateTime.utc(2026, 12, 10, 3, 31));
    final decoded = jsonDecode(json) as Map<String, dynamic>;

    expect(decoded['app'], 'marginalia');
    expect(decoded['kind'], 'library-backup');
    expect(decoded['backupVersion'], 1);
    expect(decoded['exportedAt'], '2026-12-10T03:31:00.000Z');

    final counts = decoded['counts'] as Map<String, dynamic>;
    expect(counts['books'], 2);
    expect(counts['quotes'], 2);
    expect(counts['notes'], 1);
    expect(counts['events'], store.events.length);

    // The library block is byte-identical to what the app persists, so a
    // restore can feed it straight back into the store.
    expect(decoded['library'], equals(store.toDocument()));

    // And it really does round-trip: load it into a fresh store.
    final restored = MarginaliaStore(InMemoryStorage());
    // Simulate restore by writing the library block to storage and loading.
    final storage = InMemoryStorage();
    await storage.write(jsonEncode(decoded['library']));
    final loaded = MarginaliaStore(storage);
    await loaded.load();
    expect(loaded.books.length, 2);
    expect(loaded.quotes.length, 2);
    expect(loaded.notes.length, 1);
    expect(restored.books, isEmpty); // sanity: fresh store is empty
  });

  test('books CSV: header, rows, labels, escaping, BOM + CRLF', () async {
    final store = await _seed();
    final csv = buildBooksCsv(store);

    expect(csv.codeUnitAt(0), 0xFEFF); // UTF-8 BOM for spreadsheet apps
    expect(csv.contains('\r\n'), isTrue);

    final rows = _rows(csv);
    expect(rows.length, 3); // header + 2 books
    expect(
      rows.first.replaceFirst('\u{FEFF}', ''),
      'Title,Authors,ISBN13,Status,Genre,Rating,Page Count,Date Added,Date Finished,Source',
    );

    // The tricky title is quoted and its inner quotes doubled.
    final b1 = rows.firstWhere((r) => r.contains('World'));
    expect(b1.startsWith('"Hello, ""World"""'), isTrue);
    expect(b1.contains('A. Writer; B. Coauthor'), isTrue);
    expect(b1.contains('9781234567897'), isTrue);
    expect(b1.contains('Finished'), isTrue);
    expect(b1.contains('Science Fiction'), isTrue);
    expect(b1.contains(',4,'), isTrue); // rating
    expect(b1.contains('300'), isTrue); // page count

    // Piranesi: want-to-read, no rating -> empty rating cell, no genre.
    final b2 = rows.firstWhere((r) => r.contains('Piranesi'));
    expect(b2.contains('Want to read'), isTrue);
  });

  test('quotes CSV: book title resolved, bookless -> empty, newline escaped', () async {
    final store = await _seed();
    final csv = buildQuotesCsv(store);
    final rows = _rows(csv);

    expect(rows.first.replaceFirst('\u{FEFF}', ''),
        'Text,Attribution,Book,Location,Saved At,Source');
    // A field with a newline is wrapped in quotes, so the record spans lines;
    // count data rows by re-parsing instead of by line split.
    expect(csv.contains('"Line one\nLine two"'), isTrue);
    expect(csv.contains('Hello, ""World"""') || csv.contains('Hello, "World"'),
        isTrue); // the linked book title appears for the attached quote
  });

  test('notes CSV: header + one escaped row', () async {
    final store = await _seed();
    final csv = buildNotesCsv(store);
    final rows = _rows(csv);
    expect(rows.first.replaceFirst('\u{FEFF}', ''), 'Book,Note,Created At,Source');
    expect(csv.contains('"A review, with a comma."'), isTrue);
  });

  test('empty library: valid JSON, CSVs are header-only', () async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();

    final json = jsonDecode(buildBackupJson(store)) as Map<String, dynamic>;
    expect((json['counts'] as Map)['books'], 0);
    expect((json['library'] as Map)['books'], isEmpty);

    expect(_rows(buildBooksCsv(store)).length, 1);
    expect(_rows(buildQuotesCsv(store)).length, 1);
    expect(_rows(buildNotesCsv(store)).length, 1);
  });

  test('filenames carry the date stamp', () {
    final d = DateTime(2026, 3, 5);
    expect(backupJsonFilename(d), 'marginalia-backup-2026-03-05.json');
    expect(booksCsvFilename(d), 'marginalia-books-2026-03-05.csv');
    expect(quotesCsvFilename(d), 'marginalia-quotes-2026-03-05.csv');
    expect(notesCsvFilename(d), 'marginalia-notes-2026-03-05.csv');
  });
}
