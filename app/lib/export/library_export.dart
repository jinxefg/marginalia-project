/// Backup / export of the whole library.
///
/// Two shapes, one source of truth:
///   • JSON  — the complete library ([MarginaliaStore.toDocument]) wrapped in a
///             small metadata header. Lossless and re-importable: the `library`
///             block is byte-identical to what the app persists, so a future
///             restore can feed it straight back through the store's loader.
///   • CSV   — human-friendly spreadsheets of the tabular parts (books, quotes,
///             notes). CSV can't hold the whole heterogeneous library in one
///             sheet, so each type gets its own; the JSON is the full backup.
///
/// Everything here is pure Dart over the store's public collections — no
/// Flutter, no platform I/O — so it unit-tests without a widget or a browser.
/// The actual file write lives behind `export/download.dart`.
library;

import 'dart:convert';

import '../models/models.dart';
import '../store/store.dart';

/// MIME types for the saved files.
const String kJsonMime = 'application/json';
const String kCsvMime = 'text/csv';

/// A date stamp (`YYYY-MM-DD`) for filenames, from local time.
String _stamp(DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${now.year}-${two(now.month)}-${two(now.day)}';
}

String backupJsonFilename([DateTime? now]) =>
    'marginalia-backup-${_stamp(now ?? DateTime.now())}.json';
String booksCsvFilename([DateTime? now]) =>
    'marginalia-books-${_stamp(now ?? DateTime.now())}.csv';
String quotesCsvFilename([DateTime? now]) =>
    'marginalia-quotes-${_stamp(now ?? DateTime.now())}.csv';
String notesCsvFilename([DateTime? now]) =>
    'marginalia-notes-${_stamp(now ?? DateTime.now())}.csv';

/// Full, lossless backup: the library document plus a metadata header.
/// Pretty-printed so a human (or Allysa, peering at it) can read the file.
String buildBackupJson(MarginaliaStore store, {DateTime? now}) {
  final when = (now ?? DateTime.now()).toUtc();
  final doc = {
    'app': 'marginalia',
    'kind': 'library-backup',
    // Backup envelope version (distinct from the inner library schema).
    'backupVersion': 1,
    'exportedAt': when.toIso8601String(),
    'counts': {
      'books': store.books.length,
      'quotes': store.quotes.length,
      'notes': store.notes.length,
      'events': store.events.length,
    },
    'library': store.toDocument(),
  };
  return const JsonEncoder.withIndent('  ').convert(doc);
}

const _statusLabels = {
  BookStatus.wantToRead: 'Want to read',
  BookStatus.reading: 'Reading',
  BookStatus.finished: 'Finished',
  BookStatus.dnf: 'Did not finish',
};

/// `YYYY-MM-DD`, or empty for null. Dates are emitted date-only (local) — a
/// backup spreadsheet wants a reading date, not a timestamp.
String _csvDate(DateTime? d) => d == null ? '' : _stamp(d.toLocal());

/// Books as a spreadsheet, one row per book, newest-added first.
String buildBooksCsv(MarginaliaStore store) {
  final rows = <List<String>>[
    [
      'Title',
      'Authors',
      'ISBN13',
      'Status',
      'Genre',
      'Rating',
      'Page Count',
      'Date Added',
      'Date Finished',
      'Source',
    ],
  ];
  final books = [...store.books]..sort((a, b) {
      final aa = store.addedAtOf(a.id);
      final bb = store.addedAtOf(b.id);
      if (aa == null && bb == null) return a.title.compareTo(b.title);
      if (aa == null) return 1;
      if (bb == null) return -1;
      return bb.compareTo(aa); // newest first
    });
  for (final b in books) {
    final rating = store.ratingOf(b.id);
    rows.add([
      b.title,
      b.authors.join('; '),
      b.isbn13 ?? '',
      _statusLabels[b.status] ?? b.status.name,
      b.genre ?? '',
      rating > 0 ? '$rating' : '',
      b.pageCount != null ? '${b.pageCount}' : '',
      _csvDate(store.addedAtOf(b.id)),
      _csvDate(store.finishedAtOf(b.id)),
      b.source,
    ]);
  }
  return _toCsv(rows);
}

/// Quotes as a spreadsheet, newest-saved first.
String buildQuotesCsv(MarginaliaStore store) {
  final rows = <List<String>>[
    ['Text', 'Attribution', 'Book', 'Location', 'Saved At', 'Source'],
  ];
  final quotes = [...store.quotes]
    ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
  for (final q in quotes) {
    rows.add([
      q.text,
      q.attribution,
      store.bookById(q.bookId)?.title ?? '',
      q.location ?? '',
      q.savedAt.toUtc().toIso8601String(),
      q.source,
    ]);
  }
  return _toCsv(rows);
}

/// Notes (your marginalia) as a spreadsheet, newest-created first.
String buildNotesCsv(MarginaliaStore store) {
  final rows = <List<String>>[
    ['Book', 'Note', 'Created At', 'Source'],
  ];
  final notes = [...store.notes]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  for (final n in notes) {
    rows.add([
      store.bookById(n.bookId)?.title ?? '',
      n.text,
      n.createdAt.toUtc().toIso8601String(),
      n.source,
    ]);
  }
  return _toCsv(rows);
}

/// RFC-4180 CSV: quote a field when it holds a comma, quote, CR or LF, and
/// double any inner quote. CRLF line endings — the format's default and what
/// Excel/Numbers expect. A leading BOM so those apps read UTF-8 (accents,
/// curly quotes) instead of mojibake.
String _toCsv(List<List<String>> rows) {
  final buf = StringBuffer('\u{FEFF}');
  for (final row in rows) {
    buf.write(row.map(_csvField).join(','));
    buf.write('\r\n');
  }
  return buf.toString();
}

String _csvField(String value) {
  final needsQuoting =
      value.contains(',') || value.contains('"') || value.contains('\n') || value.contains('\r');
  if (!needsQuoting) return value;
  return '"${value.replaceAll('"', '""')}"';
}
