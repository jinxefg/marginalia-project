import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../import/goodreads_csv.dart';
import '../import/kindle_clippings.dart';
import '../models/models.dart';
import '../stats/goal.dart';
import 'storage.dart';

/// App state. Books and quotes are the working set; `events` is the
/// append-only history that stats, streaks, and badges derive from.
class MarginaliaStore extends ChangeNotifier {
  MarginaliaStore(this._storage);

  final Storage _storage;

  final List<Book> books = [];
  final List<Quote> quotes = [];
  final List<Note> notes = [];
  final List<ReadingEvent> events = [];

  /// Deleted quote ids → when they were deleted (UTC). Kept so sync can
  /// propagate deletions instead of resurrecting the quote from a peer.
  final Map<String, DateTime> quoteTombstones = {};

  /// Same contract as [quoteTombstones], for notes.
  final Map<String, DateTime> noteTombstones = {};

  bool _loaded = false;
  bool get loaded => _loaded;

  Future<void> load() async {
    final raw = await _storage.read();
    if (raw != null) {
      try {
        final doc = jsonDecode(raw) as Map<String, dynamic>;
        books.addAll(
          (doc['books'] as List? ?? const [])
              .map((j) => Book.fromJson((j as Map).cast())),
        );
        quotes.addAll(
          (doc['quotes'] as List? ?? const [])
              .map((j) => Quote.fromJson((j as Map).cast())),
        );
        notes.addAll(
          (doc['notes'] as List? ?? const [])
              .map((j) => Note.fromJson((j as Map).cast())),
        );
        events.addAll(
          (doc['events'] as List? ?? const [])
              .map((j) => ReadingEvent.fromJson((j as Map).cast()))
              .whereType<ReadingEvent>(),
        );
        (doc['quoteTombstones'] as Map? ?? const {}).forEach(
          (id, at) => quoteTombstones[id as String] = DateTime.parse(at as String),
        );
        (doc['noteTombstones'] as Map? ?? const {}).forEach(
          (id, at) => noteTombstones[id as String] = DateTime.parse(at as String),
        );
      } catch (e) {
        // A corrupt document shouldn't brick the app; start empty and the
        // next save rewrites it. The old file survives until then.
        debugPrint('marginalia: failed to load store: $e');
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    await _storage.write(jsonEncode({
      'version': 1,
      'books': [for (final b in books) b.toJson()],
      'quotes': [for (final q in quotes) q.toJson()],
      'notes': [for (final n in notes) n.toJson()],
      'events': [for (final e in events) e.toJson()],
      'quoteTombstones': {
        for (final e in quoteTombstones.entries)
          e.key: e.value.toUtc().toIso8601String(),
      },
      'noteTombstones': {
        for (final e in noteTombstones.entries)
          e.key: e.value.toUtc().toIso8601String(),
      },
    }));
  }

  /// For the sync engine: it mutates books/quotes/events/tombstones directly
  /// after a merge, then calls this to write the result and repaint the UI.
  Future<void> persistAfterSync() async {
    await _persist();
    notifyListeners();
  }

  void _record(ReadingEventType type, {String? bookId, Map<String, dynamic> data = const {}, DateTime? at}) {
    events.add(ReadingEvent(
      id: newId(),
      at: at ?? DateTime.now(),
      type: type,
      bookId: bookId,
      data: data,
    ));
  }

  Future<Book> addBook(Book book) async {
    book.updatedAt = DateTime.now().toUtc();
    books.add(book);
    _record(ReadingEventType.bookAdded, bookId: book.id);
    await _persist();
    notifyListeners();
    return book;
  }

  Future<void> setStatus(Book book, BookStatus status) async {
    if (book.status == status) return;
    book.status = status;
    book.updatedAt = DateTime.now().toUtc();
    switch (status) {
      case BookStatus.reading:
        _record(ReadingEventType.started, bookId: book.id);
      case BookStatus.finished:
        _record(ReadingEventType.finished, bookId: book.id);
      case BookStatus.wantToRead:
      case BookStatus.dnf:
        break; // reshelving/abandoning isn't a reading event
    }
    await _persist();
    notifyListeners();
  }

  /// Reshelve a book under a genre (null = uncategorized). Not a reading
  /// event — organizing the shelf isn't reading activity.
  Future<void> setGenre(Book book, String? genre) async {
    final g = genre?.trim();
    final next = (g == null || g.isEmpty) ? null : g;
    if (book.genre == next) return;
    book.genre = next;
    book.updatedAt = DateTime.now().toUtc();
    await _persist();
    notifyListeners();
  }

  /// Fill missing metadata (cover / page count / genre) found by
  /// enrichment. Never overwrites a field the book already has — a cover
  /// or genre she chose stays hers. Returns true if anything changed.
  Future<bool> fillMeta(
    Book book, {
    String? coverUrl,
    int? pageCount,
    String? genre,
  }) async {
    var changed = false;
    if (book.coverUrl == null && coverUrl != null) {
      book.coverUrl = coverUrl;
      changed = true;
    }
    if (book.pageCount == null && pageCount != null && pageCount > 0) {
      book.pageCount = pageCount;
      changed = true;
    }
    if (book.genre == null && genre != null && genre.trim().isNotEmpty) {
      book.genre = genre.trim();
      changed = true;
    }
    if (!changed) return false;
    book.updatedAt = DateTime.now().toUtc();
    await _persist();
    notifyListeners();
    return true;
  }

  /// Set (or change) the yearly reading goal. Appends a `goalSet` event —
  /// the goal is derived from the log like every other stat, and events
  /// already sync. [target] of 0 clears the goal (see [clearGoal]).
  Future<void> setGoal(int year, {required GoalUnit unit, required int target}) async {
    _record(
      ReadingEventType.goalSet,
      data: {'year': year, 'unit': unit.name, 'target': target},
    );
    await _persist();
    notifyListeners();
  }

  Future<void> clearGoal(int year) async {
    // Unit is irrelevant at target 0; books is just a stable placeholder.
    await setGoal(year, unit: GoalUnit.books, target: 0);
  }

  Future<void> logSession(Book book, int pages) async {
    _record(
      ReadingEventType.sessionLogged,
      bookId: book.id,
      data: {'pages': pages},
    );
    await _persist();
    notifyListeners();
  }

  Future<Quote> addQuote({
    required String text,
    String attribution = '',
    String? bookId,
    String? location,
    String source = Sources.manual,
    DateTime? savedAt,
  }) async {
    final q = Quote(
      id: newId(),
      text: text,
      attribution: attribution,
      bookId: bookId,
      location: location,
      savedAt: savedAt ?? DateTime.now(),
      source: source,
    );
    quotes.insert(0, q);
    _record(
      ReadingEventType.quoteSaved,
      bookId: bookId,
      data: {'quoteId': q.id},
      // Imported highlights keep their original date so lifetime stats and
      // streak history reflect when you actually read, not when you imported.
      at: savedAt,
    );
    await _persist();
    notifyListeners();
    return q;
  }

  Future<void> deleteQuote(Quote q) async {
    quotes.remove(q);
    // The quoteSaved event stays: history is append-only. The tombstone
    // lets sync delete the quote on other devices instead of pulling it back.
    quoteTombstones[q.id] = DateTime.now().toUtc();
    await _persist();
    notifyListeners();
  }

  /// Notes on a book, newest first.
  List<Note> notesForBook(String bookId) =>
      notes.where((n) => n.bookId == bookId).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  Future<Note> addNote({
    required String bookId,
    required String text,
    String source = Sources.manual,
    DateTime? createdAt,
  }) async {
    final n = Note(
      id: newId(),
      bookId: bookId,
      text: text,
      createdAt: createdAt ?? DateTime.now(),
      source: source,
    );
    notes.add(n);
    _record(
      ReadingEventType.noteAdded,
      bookId: bookId,
      data: {'noteId': n.id},
      // Imported notes keep their original date, same as imported quotes.
      at: createdAt,
    );
    await _persist();
    notifyListeners();
    return n;
  }

  Future<void> updateNote(Note n, String text) async {
    n.text = text;
    n.updatedAt = DateTime.now().toUtc();
    await _persist();
    notifyListeners();
  }

  Future<void> deleteNote(Note n) async {
    notes.remove(n);
    // Same as quotes: the noteAdded event stays, the tombstone travels.
    noteTombstones[n.id] = DateTime.now().toUtc();
    await _persist();
    notifyListeners();
  }

  /// Import parsed Kindle clippings. Highlights become quotes; books are
  /// matched by title (case-insensitive) or created as kindle-sourced
  /// entries. Quotes already imported (same book + text) are skipped, so
  /// re-importing a growing My Clippings.txt is safe and idempotent.
  /// Returns (quotesAdded, booksAdded).
  Future<(int, int)> importKindleClippings(List<KindleClipping> clippings) async {
    final highlights =
        dedupeHighlights(clippings).where((c) => c.type == ClippingType.highlight);
    var quotesAdded = 0, booksAdded = 0;

    for (final c in highlights) {
      var book = books.where(
        (b) => b.title.toLowerCase() == c.title.toLowerCase(),
      ).firstOrNull;
      if (book == null) {
        book = Book(
          id: newId(),
          title: c.title,
          authors: c.author.isEmpty ? const [] : [c.author],
          source: Sources.kindle,
        );
        books.add(book);
        _record(ReadingEventType.bookAdded, bookId: book.id, at: c.addedAt);
        booksAdded++;
      }

      final exists = quotes.any(
        (q) => q.bookId == book!.id && q.text == c.text,
      );
      if (exists) continue;

      final attribution = [
        if (c.author.isNotEmpty) c.author,
        c.title,
      ].join(', ');
      final q = Quote(
        id: newId(),
        text: c.text,
        attribution: attribution,
        bookId: book.id,
        location: c.locationLabel.isEmpty ? null : c.locationLabel,
        savedAt: c.addedAt ?? DateTime.now(),
        source: Sources.kindle,
      );
      quotes.insert(0, q);
      _record(
        ReadingEventType.quoteSaved,
        bookId: book.id,
        data: {'quoteId': q.id},
        at: c.addedAt,
      );
      quotesAdded++;
    }

    if (quotesAdded > 0 || booksAdded > 0) {
      quotes.sort((a, b) => b.savedAt.compareTo(a.savedAt));
      await _persist();
      notifyListeners();
    }
    return (quotesAdded, booksAdded);
  }

  /// Import a Goodreads library export. Books match by ISBN13 first, then
  /// title (case-insensitive); new ones are created goodreads-sourced with
  /// events at their original Goodreads dates, so streak history and
  /// lifetime stats reflect when you actually read. Matched books only move
  /// forward (to read → reading → finished) and a rating is only recorded
  /// once per book — re-importing the same CSV is a no-op. Reviews and
  /// private notes become book notes (skipped when an identical note is
  /// already on the book, so re-import stays a no-op).
  /// Returns (booksAdded, booksUpdated, notesAdded).
  Future<(int, int, int)> importGoodreadsBooks(List<GoodreadsBook> items) async {
    int rank(BookStatus s) => switch (s) {
          BookStatus.wantToRead => 0,
          BookStatus.reading => 1,
          BookStatus.finished => 2,
          // Goodreads has no DNF; a deliberate local DNF outranks any
          // imported status so a re-import never un-abandons a book.
          BookStatus.dnf => 3,
        };
    var added = 0, updated = 0, notesAdded = 0;

    for (final g in items) {
      var book = (g.isbn13 == null
              ? null
              : books.where((b) => b.isbn13 == g.isbn13).firstOrNull) ??
          books
              .where((b) => b.title.toLowerCase() == g.title.toLowerCase())
              .firstOrNull;
      final finishedAt = g.dateRead ?? g.dateAdded;
      var changed = false;

      if (book == null) {
        book = Book(
          id: newId(),
          title: g.title,
          authors: g.authors,
          isbn13: g.isbn13,
          // Open Library serves covers straight off an ISBN; ?default=false
          // 404s on a miss so the UI falls back to its placeholder.
          coverUrl: g.isbn13 == null
              ? null
              : 'https://covers.openlibrary.org/b/isbn/${g.isbn13}-M.jpg?default=false',
          pageCount: g.pageCount,
          source: Sources.goodreads,
          status: g.status,
        )..updatedAt = DateTime.now().toUtc();
        books.add(book);
        _record(ReadingEventType.bookAdded, bookId: book.id, at: g.dateAdded);
        if (g.status == BookStatus.reading) {
          _record(ReadingEventType.started, bookId: book.id, at: g.dateAdded);
        }
        if (g.status == BookStatus.finished) {
          _record(ReadingEventType.finished, bookId: book.id, at: finishedAt);
        }
        added++;
        changed = true;
      } else if (rank(g.status) > rank(book.status)) {
        book.status = g.status;
        book.updatedAt = DateTime.now().toUtc();
        _record(
          g.status == BookStatus.finished
              ? ReadingEventType.finished
              : ReadingEventType.started,
          bookId: book.id,
          at: g.status == BookStatus.finished ? finishedAt : g.dateAdded,
        );
        updated++;
        changed = true;
      }

      final hasRating = events.any(
        (e) => e.type == ReadingEventType.rated && e.bookId == book!.id,
      );
      if (g.rating > 0 && !hasRating) {
        _record(
          ReadingEventType.rated,
          bookId: book.id,
          data: {'rating': g.rating},
          at: finishedAt,
        );
        if (!changed) updated++;
        changed = true;
      }

      // Review + private notes → book notes, dated when the book was read.
      for (final text in [g.review, g.privateNotes]) {
        if (text == null) continue;
        final exists = notes.any((n) => n.bookId == book!.id && n.text == text);
        if (exists) continue;
        final n = Note(
          id: newId(),
          bookId: book.id,
          text: text,
          createdAt: finishedAt ?? DateTime.now(),
          source: Sources.goodreads,
        );
        notes.add(n);
        _record(
          ReadingEventType.noteAdded,
          bookId: book.id,
          data: {'noteId': n.id},
          at: finishedAt,
        );
        notesAdded++;
      }
    }

    if (added > 0 || updated > 0 || notesAdded > 0) {
      await _persist();
      notifyListeners();
    }
    return (added, updated, notesAdded);
  }

  Book? bookById(String? id) =>
      id == null ? null : books.where((b) => b.id == id).firstOrNull;
}
