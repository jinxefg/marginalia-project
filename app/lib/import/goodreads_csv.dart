/// Parser for the Goodreads library export CSV
/// (goodreads.com → My Books → Import and export → Export Library).
///
/// The export is RFC-4180-ish CSV: quoted fields may contain commas, doubled
/// quotes, and literal newlines (reviews often do). ISBN columns come
/// Excel-armored as `="9780618260300"` (or `=""` when absent). Dates are
/// `YYYY/MM/DD`. The `Exclusive Shelf` column is the read status: every book
/// is on exactly one of `read`, `currently-reading`, `to-read` (custom
/// shelves live in `Bookshelves` and are ignored in v1).
library;

import '../models/models.dart';

class GoodreadsBook {
  const GoodreadsBook({
    required this.title,
    this.authors = const [],
    this.isbn13,
    this.pageCount,
    this.rating = 0,
    this.status = BookStatus.wantToRead,
    this.dateRead,
    this.dateAdded,
    this.review,
    this.privateNotes,
    this.shelves = const [],
  });

  final String title;
  final List<String> authors;
  final String? isbn13;
  final int? pageCount;

  /// The reader's custom shelves from the `Bookshelves` column (the exclusive
  /// read-status shelf is stripped). These are her own tags — the library
  /// mines them for a genre on import. See genreFromShelves.
  final List<String> shelves;

  /// 1..5; 0 = unrated.
  final int rating;
  final BookStatus status;
  final DateTime? dateRead;
  final DateTime? dateAdded;

  /// `My Review` / `Private Notes` columns, cleaned of Goodreads' HTML
  /// line breaks. Both become book notes on import.
  final String? review;
  final String? privateNotes;
}

/// Minimal RFC 4180 reader: handles quoted fields, escaped quotes (""),
/// embedded commas and newlines, CRLF endings, and a leading BOM.
/// Blank records are dropped.
List<List<String>> parseCsv(String raw) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  final s = raw.startsWith('﻿') ? raw.substring(1) : raw;

  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    if (row.length > 1 || row.first.trim().isNotEmpty) rows.add(row);
    row = <String>[];
  }

  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(c);
      }
    } else {
      switch (c) {
        case '"':
          inQuotes = true;
        case ',':
          endField();
        case '\r':
          break; // swallow; the \n (or EOF) ends the row
        case '\n':
          endRow();
        default:
          field.write(c);
      }
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

/// `="9780618260300"` / `"9780618260300"` / `=""` → bare digits or null.
String? _cleanIsbn(String? v) {
  if (v == null) return null;
  final bare = v.replaceAll(RegExp(r'[="\s-]'), '');
  return RegExp(r'^\d{9,13}[\dXx]?$').hasMatch(bare) ? bare : null;
}

DateTime? _parseDate(String? v) {
  if (v == null) return null;
  final m = RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})$').firstMatch(v.trim());
  if (m == null) return null;
  return DateTime(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
  );
}

/// Goodreads encodes line breaks inside review text as `<br/>` (in a few
/// vintages `<br>` or `<br />`); everything else comes through literal.
String? _cleanFreeText(String? v) {
  if (v == null) return null;
  final t = v.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n').trim();
  return t.isEmpty ? null : t;
}

BookStatus _shelfToStatus(String? shelf) => switch (shelf?.trim()) {
      'read' => BookStatus.finished,
      'currently-reading' => BookStatus.reading,
      _ => BookStatus.wantToRead, // to-read and anything unexpected
    };

/// Parse a Goodreads library export. Returns an empty list when the CSV
/// doesn't look like one (no Title + Exclusive Shelf headers), so callers
/// can tell "wrong file" apart from "empty library".
List<GoodreadsBook> parseGoodreadsCsv(String raw) {
  final rows = parseCsv(raw);
  if (rows.isEmpty) return const [];

  final header = [for (final h in rows.first) h.trim().toLowerCase()];
  final col = {for (var i = 0; i < header.length; i++) header[i]: i};
  if (!col.containsKey('title') || !col.containsKey('exclusive shelf')) {
    return const [];
  }

  String? cell(List<String> row, String name) {
    final i = col[name];
    if (i == null || i >= row.length) return null;
    final v = row[i].trim();
    return v.isEmpty ? null : v;
  }

  final out = <GoodreadsBook>[];
  for (final row in rows.skip(1)) {
    final title = cell(row, 'title');
    if (title == null) continue;

    final authors = <String>[
      ?cell(row, 'author'),
      ...?cell(row, 'additional authors')
          ?.split(',')
          .map((a) => a.trim())
          .where((a) => a.isNotEmpty),
    ];

    // ISBN13 preferred; the 10-digit ISBN column is kept only if it happens
    // to hold 13 digits (some exports do) — covers key off ISBN13.
    final isbn13 = _cleanIsbn(cell(row, 'isbn13')) ?? _cleanIsbn(cell(row, 'isbn'));

    // Custom shelves are the reader's own tags. Drop the exclusive read-status
    // shelves — those are status, not genre — and keep the rest for genre
    // inference on import.
    const statusShelves = {'read', 'currently-reading', 'to-read'};
    final shelves = <String>[
      ...?cell(row, 'bookshelves')
          ?.split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty && !statusShelves.contains(s.toLowerCase())),
    ];

    out.add(GoodreadsBook(
      shelves: shelves,
      title: title,
      authors: authors,
      isbn13: (isbn13 != null && isbn13.length == 13) ? isbn13 : null,
      pageCount: int.tryParse(cell(row, 'number of pages') ?? ''),
      rating: int.tryParse(cell(row, 'my rating') ?? '')?.clamp(0, 5) ?? 0,
      status: _shelfToStatus(cell(row, 'exclusive shelf')),
      dateRead: _parseDate(cell(row, 'date read')),
      dateAdded: _parseDate(cell(row, 'date added')),
      review: _cleanFreeText(cell(row, 'my review')),
      privateNotes: _cleanFreeText(cell(row, 'private notes')),
    ));
  }
  return out;
}
