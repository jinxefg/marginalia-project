/// Search, filter, and sort within a single shelf (Allysa, 2026-07-12:
/// "search / filter / sort within shelves — title, author, genre, date read,
/// rating"). Pure Dart so the contract is unit-testable: the UI hands it the
/// shelf's books plus accessors for the two facts that live in the event log
/// (rating and finish date), and gets back the ordered, filtered result.
library;

import '../models/models.dart';
import 'shelves.dart';

/// How a browsed shelf is ordered. Date-read and rating only carry meaning on
/// the Read shelf, but they degrade gracefully elsewhere (missing → sorts last).
enum ShelfSort {
  titleAsc,
  authorAsc,
  ratingDesc,
  dateReadDesc,
  dateAddedDesc,
}

extension ShelfSortLabel on ShelfSort {
  String get label => switch (this) {
        ShelfSort.titleAsc => 'Title A–Z',
        ShelfSort.authorAsc => 'Author A–Z',
        ShelfSort.ratingDesc => 'Highest rated',
        ShelfSort.dateReadDesc => 'Recently read',
        ShelfSort.dateAddedDesc => 'Recently added',
      };
}

/// A book plus the derived facts a browse view needs, so sorting never has to
/// reach back into the store mid-comparison.
class BrowseEntry {
  const BrowseEntry(this.book, {required this.rating, this.finishedAt, this.addedAt});
  final Book book;
  final int rating; // 0 = unrated
  final DateTime? finishedAt;
  final DateTime? addedAt;
}

/// Case/diacritic-tolerant enough for a personal library: lowercase, and fold
/// the handful of accents that show up in author names so "bronte" finds
/// "Brontë".
String normalizeForSearch(String s) {
  const map = {
    'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
    'ñ': 'n', 'ç': 'c',
  };
  final lower = s.toLowerCase();
  final buf = StringBuffer();
  for (final ch in lower.split('')) {
    buf.write(map[ch] ?? ch);
  }
  return buf.toString();
}

/// The genres present on a shelf, in the library's own display order
/// (most-read first, Uncategorized last), for the filter control.
List<String> shelfGenres(Iterable<Book> shelfBooks) =>
    [for (final s in genreSections(shelfBooks)) s.genre];

/// Filter by free-text query (title + author) and an optional genre, then
/// sort. [query] matches as a substring across title and every author.
/// [genre] of null means "all genres". Ties fall back to title A–Z so the
/// order is always total and stable.
List<Book> browseShelf(
  Iterable<BrowseEntry> entries, {
  String query = '',
  String? genre,
  ShelfSort sort = ShelfSort.titleAsc,
}) {
  final q = normalizeForSearch(query.trim());
  final matched = <BrowseEntry>[];
  for (final e in entries) {
    if (genre != null && (e.book.genre ?? uncategorized) != genre) continue;
    if (q.isNotEmpty) {
      final hay = normalizeForSearch('${e.book.title} ${e.book.authors.join(' ')}');
      if (!hay.contains(q)) continue;
    }
    matched.add(e);
  }

  int byTitle(BrowseEntry a, BrowseEntry b) =>
      a.book.title.toLowerCase().compareTo(b.book.title.toLowerCase());

  // Nulls (unrated / never-finished / no add date) always sort to the end,
  // whichever direction the primary key runs.
  int desc<T extends Comparable<T>>(T? a, T? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return b.compareTo(a);
  }

  matched.sort((a, b) {
    final primary = switch (sort) {
      ShelfSort.titleAsc => byTitle(a, b),
      ShelfSort.authorAsc =>
        a.book.authorLine.toLowerCase().compareTo(b.book.authorLine.toLowerCase()),
      ShelfSort.ratingDesc => desc(
          a.rating == 0 ? null : a.rating, b.rating == 0 ? null : b.rating),
      ShelfSort.dateReadDesc => desc(a.finishedAt, b.finishedAt),
      ShelfSort.dateAddedDesc => desc(a.addedAt, b.addedAt),
    };
    return primary != 0 ? primary : byTitle(a, b);
  });

  return [for (final e in matched) e.book];
}
