/// Genre inference — turns the messy subject/category strings the catalog
/// APIs return ("Fiction / Fantasy / Epic", "Detective and mystery stories",
/// "Juvenile Fiction") into one clean shelf genre. Pure Dart, no network.
library;

/// The canonical shelves, in the order pickers display them. A book's genre
/// isn't limited to this list — Allysa can type her own — but inference only
/// ever produces one of these.
const List<String> kGenres = [
  'Fantasy',
  'Science Fiction',
  'Romance',
  'Mystery',
  'Thriller & Suspense',
  'Horror',
  'Historical Fiction',
  'Young Adult',
  "Children's",
  'Classics',
  'Short Stories',
  'Poetry',
  'Graphic Novels',
  'Fiction',
  'Biography & Memoir',
  'True Crime',
  'History',
  'Science & Nature',
  'Self-Help',
  'Business',
  'Nonfiction',
];

/// Matching rules, most specific first — the first hit wins across ALL
/// subject strings before the next rule is tried, so a strong signal in any
/// subject ("science fiction") beats a weak one in the first ("fiction").
const List<(String, List<String>)> _rules = [
  ('Graphic Novels', ['graphic novel', 'comics', 'manga']),
  ('Science Fiction', ['science fiction', 'sci-fi', 'sci fi', 'scifi', 'dystopia', 'time travel']),
  ('Romance', ['romance', 'love stories']),
  ('Fantasy', ['fantasy', 'magic', 'fairy tales', 'mythology', 'dragons']),
  ('Mystery', ['mystery', 'detective', 'crime fiction', 'whodunit']),
  ('Thriller & Suspense', ['thriller', 'suspense', 'espionage', 'spy stories']),
  ('Horror', ['horror', 'ghost stories', 'occult fiction']),
  ('True Crime', ['true crime']),
  ('Historical Fiction', ['historical fiction', 'historical romance', 'civil war fiction']),
  ("Children's", ['picture book', 'juvenile fiction', 'children\'s stories', 'children\'s books']),
  ('Young Adult', ['young adult', 'teen fiction', 'coming of age']),
  ('Poetry', ['poetry', 'poems']),
  ('Short Stories', ['short stories', 'short story']),
  ('Classics', ['classic literature', 'classics']),
  ('Biography & Memoir', ['biography', 'autobiography', 'memoir', 'diaries']),
  ('Self-Help', ['self-help', 'self help', 'self-improvement', 'personal growth', 'motivational']),
  ('Business', ['business', 'economics', 'finance', 'management', 'entrepreneur']),
  ('Science & Nature', ['science', 'nature', 'physics', 'biology', 'astronomy', 'technology', 'mathematics']),
  ('History', ['history']),
  // Nonfiction sits above the generic Fiction rule so "non-fiction" isn't
  // swallowed by the 'fiction' substring.
  ('Nonfiction', ['nonfiction', 'non-fiction', 'non fiction', 'essays', 'philosophy', 'psychology', 'religion', 'travel', 'cooking', 'health', 'true story', 'reference']),
  ('Fiction', ['fiction', 'literature', 'novel', 'stories']),
];

/// Best canonical genre for a set of raw subject strings, or null when
/// nothing recognizable shows up (the book stays uncategorized).
String? genreFromSubjects(Iterable<String> subjects) {
  final haystacks = [for (final s in subjects) s.toLowerCase()];
  if (haystacks.isEmpty) return null;
  for (final (genre, needles) in _rules) {
    for (final h in haystacks) {
      for (final n in needles) {
        if (h.contains(n)) return genre;
      }
    }
  }
  return null;
}

/// Best canonical genre from a reader's own shelf names ("sci-fi",
/// "historical-fiction", "favorites"). A Goodreads shelf is the reader's OWN
/// categorization, so it's a strong genre signal — much better than guessing
/// from a catalog API. Organizational shelves ("favorites", "owned", "tbr",
/// the read-status shelves) simply match nothing and yield null. Separators
/// (`-` `_` `/`) become spaces so "young-adult" reads as "young adult" before
/// the same rules that classify catalog subjects.
String? genreFromShelves(Iterable<String> shelves) => genreFromSubjects(
      [for (final s in shelves) s.replaceAll(RegExp(r'[-_/]+'), ' ')],
    );
