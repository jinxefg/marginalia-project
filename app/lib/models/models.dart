/// Core domain types. Pure Dart — no Flutter imports — so everything here
/// is trivially unit-testable and reusable if a backend appears later.
library;

/// Where a record came from.
abstract final class Sources {
  static const manual = 'manual';
  static const catalog = 'catalog'; // Open Library / Google Books
  static const kindle = 'kindle'; // My Clippings.txt import
  static const goodreads = 'goodreads'; // CSV import (future)
}

/// `dnf` = did-not-finish; its shelf is flat (never genre-grouped).
enum BookStatus { wantToRead, reading, finished, dnf }

class Book {
  Book({
    required this.id,
    required this.title,
    this.authors = const [],
    this.isbn13,
    this.coverUrl,
    this.pageCount,
    this.source = Sources.manual,
    this.status = BookStatus.wantToRead,
    this.genre,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  final String id;
  final String title;
  final List<String> authors;
  final String? isbn13;

  /// Cover and page count are mutable so metadata enrichment can fill
  /// them in after import (Goodreads CSVs carry neither).
  String? coverUrl;
  int? pageCount;
  final String source;
  BookStatus status;

  /// Shelf genre ("Fantasy", "Biography & Memoir", …). One per book — the
  /// library groups each status shelf by this. Null = uncategorized.
  String? genre;

  /// Last local mutation, UTC. Sync resolves conflicts last-write-wins on
  /// this, so the store bumps it on every change it makes to the book.
  DateTime updatedAt;

  String get authorLine => authors.isEmpty ? 'Unknown author' : authors.join(', ');

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'authors': authors,
        if (isbn13 != null) 'isbn13': isbn13,
        if (coverUrl != null) 'coverUrl': coverUrl,
        if (pageCount != null) 'pageCount': pageCount,
        'source': source,
        'status': status.name,
        if (genre != null) 'genre': genre,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  static Book fromJson(Map<String, dynamic> j) => Book(
        id: j['id'] as String,
        title: j['title'] as String,
        authors: (j['authors'] as List? ?? const []).cast<String>(),
        isbn13: j['isbn13'] as String?,
        coverUrl: j['coverUrl'] as String?,
        pageCount: j['pageCount'] as int?,
        source: j['source'] as String? ?? Sources.manual,
        status: BookStatus.values.asNameMap()[j['status']] ?? BookStatus.wantToRead,
        genre: j['genre'] as String?,
        // Pre-sync documents have no updatedAt: epoch, so any synced copy wins.
        updatedAt: j['updatedAt'] != null ? DateTime.parse(j['updatedAt'] as String) : null,
      );
}

class Quote {
  Quote({
    required this.id,
    required this.text,
    required this.savedAt,
    this.bookId,
    this.attribution = '',
    this.location,
    this.source = Sources.manual,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? savedAt;

  final String id;
  final String text;

  /// Who/what it's from, as displayed ("Ursula K. Le Guin, The Dispossessed").
  final String attribution;

  /// Optional link to a book in the library.
  final String? bookId;

  /// Kindle page/location string ("page 84" / "location 1204-1210").
  final String? location;

  final DateTime savedAt;
  final String source;

  /// Last local mutation, UTC (defaults to savedAt). Sync compares this
  /// against tombstones and remote copies, last-write-wins.
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'attribution': attribution,
        if (bookId != null) 'bookId': bookId,
        if (location != null) 'location': location,
        'savedAt': savedAt.toIso8601String(),
        'source': source,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  static Quote fromJson(Map<String, dynamic> j) => Quote(
        id: j['id'] as String,
        text: j['text'] as String,
        attribution: j['attribution'] as String? ?? '',
        bookId: j['bookId'] as String?,
        location: j['location'] as String?,
        savedAt: DateTime.parse(j['savedAt'] as String),
        source: j['source'] as String? ?? Sources.manual,
        updatedAt: j['updatedAt'] != null ? DateTime.parse(j['updatedAt'] as String) : null,
      );
}

/// A note attached to a book — the literal marginalia. Reviews, reactions,
/// private thoughts. Unlike quotes (someone else's words, attributable,
/// optionally bookless), a note is YOUR text and always belongs to a book.
class Note {
  Note({
    required this.id,
    required this.bookId,
    required this.text,
    required this.createdAt,
    this.source = Sources.manual,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  final String id;
  final String bookId;
  String text;

  /// When the note was written (imports keep the original date).
  final DateTime createdAt;
  final String source;

  /// Last local mutation, UTC. Sync compares this against tombstones and
  /// remote copies, last-write-wins — same contract as Quote.
  DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'bookId': bookId,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
        'source': source,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  static Note fromJson(Map<String, dynamic> j) => Note(
        id: j['id'] as String,
        bookId: j['bookId'] as String,
        text: j['text'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        source: j['source'] as String? ?? Sources.manual,
        updatedAt: j['updatedAt'] != null ? DateTime.parse(j['updatedAt'] as String) : null,
      );
}

/// Every meaningful action is an event. Streaks, yearly + lifetime stats,
/// and badges are all pure functions over this log — one source of truth,
/// so a stat can never disagree with the history that produced it.
enum ReadingEventType {
  bookAdded,
  started,
  sessionLogged, // data: {'pages': int}
  finished,
  quoteSaved, // data: {'quoteId': String}
  rated, // data: {'rating': int 1..5}
  reviewed, // data: {'review': String} — a book's quick review, latest wins
  noteAdded, // data: {'noteId': String}
  goalSet, // data: {'year': int, 'unit': 'books'|'pages', 'target': int}
}

class ReadingEvent {
  const ReadingEvent({
    required this.id,
    required this.at,
    required this.type,
    this.bookId,
    this.data = const {},
  });

  final String id;
  final DateTime at;
  final ReadingEventType type;
  final String? bookId;
  final Map<String, dynamic> data;

  int get pages => (data['pages'] as num?)?.toInt() ?? 0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'at': at.toIso8601String(),
        'type': type.name,
        if (bookId != null) 'bookId': bookId,
        if (data.isNotEmpty) 'data': data,
      };

  static ReadingEvent? fromJson(Map<String, dynamic> j) {
    final type = ReadingEventType.values.asNameMap()[j['type']];
    if (type == null) return null; // forward-compat: skip unknown event types
    return ReadingEvent(
      id: j['id'] as String,
      at: DateTime.parse(j['at'] as String),
      type: type,
      bookId: j['bookId'] as String?,
      data: (j['data'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }
}

/// Monotonic-ish unique id without a uuid dependency.
String newId() {
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = (DateTime.now().hashCode ^ Object().hashCode).toUnsigned(20).toRadixString(36);
  return '$t-$r';
}
