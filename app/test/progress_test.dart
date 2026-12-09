import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/stats/progress.dart';

ReadingEvent _session(String bookId, int pages) => ReadingEvent(
      id: newId(),
      at: DateTime(2026, 1, 1),
      type: ReadingEventType.sessionLogged,
      bookId: bookId,
      data: {'pages': pages},
    );

void main() {
  test('pagesLoggedForBook sums only this book\'s sessions', () {
    final events = [
      _session('a', 30),
      _session('a', 20),
      _session('b', 100), // different book
      ReadingEvent(
        id: newId(),
        at: DateTime(2026, 1, 2),
        type: ReadingEventType.quoteSaved, // not a session
        bookId: 'a',
      ),
      ReadingEvent(
        id: newId(),
        at: DateTime(2026, 1, 3),
        type: ReadingEventType.started, // not a session
        bookId: 'a',
      ),
    ];
    expect(pagesLoggedForBook(events, 'a'), 50);
    expect(pagesLoggedForBook(events, 'b'), 100);
    expect(pagesLoggedForBook(events, 'c'), 0);
    expect(pagesLoggedForBook(const [], 'a'), 0);
  });

  test('readingProgress: fraction, null when unknowable, clamps over-log', () {
    expect(readingProgress(pageCount: null, pagesLogged: 50), isNull);
    expect(readingProgress(pageCount: 0, pagesLogged: 50), isNull);
    expect(readingProgress(pageCount: 300, pagesLogged: 0), isNull);
    expect(readingProgress(pageCount: 300, pagesLogged: 150), 0.5);
    // over-log never exceeds 100%
    expect(readingProgress(pageCount: 300, pagesLogged: 400), 1.0);
  });

  test('forwardDeltaTo: forward-only, never negative, no-op at/behind', () {
    // move from page 120 → 240 logs 120 pages
    expect(forwardDeltaTo(pagesLogged: 120, targetPage: 240), 120);
    // dragging to exactly where you are logs nothing
    expect(forwardDeltaTo(pagesLogged: 120, targetPage: 120), 0);
    // dragging backward is clamped to 0 (append-only: no negative sessions)
    expect(forwardDeltaTo(pagesLogged: 120, targetPage: 80), 0);
    // from the start
    expect(forwardDeltaTo(pagesLogged: 0, targetPage: 42), 42);
  });
}
