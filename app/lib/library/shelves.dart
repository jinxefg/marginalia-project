/// Shelf grouping/ordering rules. Pure Dart so the ordering contract is
/// unit-testable: genres sort by how many books the shelf holds in each,
/// descending (most-read first, per Allysa 2026-07-10 — explicitly not
/// alphabetical), ties alphabetical, Uncategorized always last.
library;

import '../models/models.dart';

const uncategorized = 'Uncategorized';

class GenreSection {
  const GenreSection(this.genre, this.books);
  final String genre;
  final List<Book> books;
}

/// Group a shelf's books into genre sections in display order.
/// Books inside a section sort by title.
List<GenreSection> genreSections(Iterable<Book> shelfBooks) {
  final byGenre = <String, List<Book>>{};
  for (final b in shelfBooks) {
    byGenre.putIfAbsent(b.genre ?? uncategorized, () => []).add(b);
  }
  final genres = byGenre.keys.toList()
    ..sort((a, b) {
      if (a == uncategorized) return 1;
      if (b == uncategorized) return -1;
      final byCount = byGenre[b]!.length.compareTo(byGenre[a]!.length);
      if (byCount != 0) return byCount;
      return a.toLowerCase().compareTo(b.toLowerCase());
    });
  return [
    for (final g in genres)
      GenreSection(
        g,
        byGenre[g]!..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase())),
      ),
  ];
}
