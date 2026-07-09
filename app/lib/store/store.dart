import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../import/kindle_clippings.dart';
import '../models/models.dart';
import 'storage.dart';

/// App state. Books and quotes are the working set; `events` is the
/// append-only history that stats, streaks, and badges derive from.
class MarginaliaStore extends ChangeNotifier {
  MarginaliaStore(this._storage);

  final Storage _storage;

  final List<Book> books = [];
  final List<Quote> quotes = [];
  final List<ReadingEvent> events = [];

  /// Deleted quote ids → when they were deleted (UTC). Kept so sync can
  /// propagate deletions instead of resurrecting the quote from a peer.
  final Map<String, DateTime> quoteTombstones = {};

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
        events.addAll(
          (doc['events'] as List? ?? const [])
              .map((j) => ReadingEvent.fromJson((j as Map).cast()))
              .whereType<ReadingEvent>(),
        );
        (doc['quoteTombstones'] as Map? ?? const {}).forEach(
          (id, at) => quoteTombstones[id as String] = DateTime.parse(at as String),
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
      'events': [for (final e in events) e.toJson()],
      'quoteTombstones': {
        for (final e in quoteTombstones.entries)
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
        break; // moving back to the shelf isn't a reading event
    }
    await _persist();
    notifyListeners();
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

  Book? bookById(String? id) =>
      id == null ? null : books.where((b) => b.id == id).firstOrNull;
}
