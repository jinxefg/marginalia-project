import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../catalog/genres.dart';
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
    // Repair any finished books that never got a finished event, then write
    // the fix back so the star and the count stick.
    if (reconcileFinishedStars()) {
      await _persist();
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
      // Her own Goodreads shelves ("fantasy", "sci-fi", …) are the genre — far
      // better than a catalog guess, and it works offline for the whole
      // library at once. Only ever fills a blank; a genre she set stays hers.
      final shelfGenre = genreFromShelves(g.shelves);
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
          genre: shelfGenre,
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

      // Backfill genre onto an already-imported book that never got one — this
      // is how a re-import finally categorizes the library she synced blank.
      if (book.genre == null && shelfGenre != null) {
        book.genre = shelfGenre;
        book.updatedAt = DateTime.now().toUtc();
        if (!changed) updated++;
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

  /// This book's rating (1..5), or 0 if unrated — latest `rated` event wins.
  /// Derived from the log, like every other stat.
  int ratingOf(String bookId) {
    var rating = 0;
    DateTime? at;
    for (final e in events) {
      if (e.type != ReadingEventType.rated || e.bookId != bookId) continue;
      if (at == null || !e.at.isBefore(at)) {
        at = e.at;
        rating = (e.data['rating'] as num?)?.toInt() ?? rating;
      }
    }
    return rating;
  }

  /// Set (or change) this book's star rating, 0..5. A `rated` event is
  /// appended — rating is derived from the log and already syncs, so this
  /// needs no schema change. 0 clears it (latest-wins makes `ratingOf`
  /// read back 0). A no-op if the rating is unchanged.
  Future<void> rateBook(Book book, int rating) async {
    final next = rating.clamp(0, 5);
    if (ratingOf(book.id) == next) return;
    _record(ReadingEventType.rated, bookId: book.id, data: {'rating': next});
    await _persist();
    notifyListeners();
  }

  /// This book's quick review, or '' if none — latest `reviewed` event wins,
  /// derived from the log exactly like [ratingOf].
  String reviewOf(String bookId) {
    var review = '';
    DateTime? at;
    for (final e in events) {
      if (e.type != ReadingEventType.reviewed || e.bookId != bookId) continue;
      if (at == null || !e.at.isBefore(at)) {
        at = e.at;
        review = (e.data['review'] as String?) ?? review;
      }
    }
    return review;
  }

  /// Set (or change) this book's quick review. Appends a `reviewed` event —
  /// same event-log/sync path as rating, no schema change. An empty string
  /// clears it. A no-op if the text is unchanged.
  Future<void> setReview(Book book, String text) async {
    final next = text.trim();
    if (reviewOf(book.id) == next) return;
    _record(ReadingEventType.reviewed, bookId: book.id, data: {'review': next});
    await _persist();
    notifyListeners();
  }

  /// When this book was most recently finished, or null if it never was —
  /// the sort key for "recently read". Latest `finished` event wins.
  DateTime? finishedAtOf(String bookId) {
    DateTime? at;
    for (final e in events) {
      if (e.type != ReadingEventType.finished || e.bookId != bookId) continue;
      if (at == null || e.at.isAfter(at)) at = e.at;
    }
    return at;
  }

  /// When this book was added, or null — the sort key for "date added".
  DateTime? addedAtOf(String bookId) {
    for (final e in events) {
      if (e.type == ReadingEventType.bookAdded && e.bookId == bookId) {
        return e.at;
      }
    }
    return null;
  }

  /// Self-heal for the sky counter. Every finished book is meant to be a
  /// star, but a book can reach `finished` status with no `finished` event
  /// behind it — an early Goodreads import that predated finish-events, or a
  /// book whose finished *status* arrived via sync (books are last-write-win)
  /// on a device that never received the event. Those books show on the Read
  /// shelf yet never light the sky, so the count reads far below the shelf
  /// (Allysa, 2026-07-12: counter 130 vs Read shelf 492). Give each a
  /// finished event with a deterministic id, dated at the book's add date
  /// (the best proxy we keep) so the star appears and the counter matches the
  /// shelf. The id is derived from the book so two devices backfilling the
  /// same book converge to one event when they sync (events union by id) —
  /// no phantom reread. Returns true if anything was backfilled.
  ///
  /// Runs at load AND after every sync merge: a finished book can arrive from
  /// a peer (book status is last-write-win) without its finished event ever
  /// existing — a device on a pre-heal build, say. That book would drop the
  /// counter below the Read shelf again (Allysa, 2026-07-12: "counter and
  /// record went back to being wrong" after a Goodreads sync). Healing after
  /// the merge, with the events then pushed, converges every device.
  bool reconcileFinishedStars() {
    final finished = <String>{
      for (final e in events)
        if (e.type == ReadingEventType.finished && e.bookId != null)
          e.bookId!,
    };
    final addedAt = <String, DateTime>{
      for (final e in events)
        if (e.type == ReadingEventType.bookAdded && e.bookId != null)
          e.bookId!: e.at,
    };
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    var added = 0;
    for (final b in books) {
      if (b.status != BookStatus.finished || finished.contains(b.id)) continue;
      final at = addedAt[b.id] ??
          (b.updatedAt.isAfter(epoch) ? b.updatedAt : DateTime.now());
      events.add(ReadingEvent(
        id: 'finished-backfill-${b.id}',
        at: at,
        type: ReadingEventType.finished,
        bookId: b.id,
      ));
      added++;
    }
    if (added > 0) events.sort((a, b) => a.at.compareTo(b.at));
    return added > 0;
  }
}
