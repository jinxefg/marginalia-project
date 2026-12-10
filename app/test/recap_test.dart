import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/stats/recap.dart';

ReadingEvent ev(ReadingEventType type, DateTime at,
        {String? bookId, Map<String, dynamic> data = const {}}) =>
    ReadingEvent(id: newId(), at: at, type: type, bookId: bookId, data: data);

Book book(String id, String title,
        {String? genre, int? pageCount, List<String> authors = const []}) =>
    Book(id: id, title: title, authors: authors, genre: genre, pageCount: pageCount);

void main() {
  group('recapFor', () {
    test('empty year renders an empty recap, not a throw', () {
      final r = recapFor(const [], const [], 2026);
      expect(r.isEmpty, isTrue);
      expect(r.booksFinished, 0);
      expect(r.topGenre, isNull);
      expect(r.favorite, isNull);
      expect(r.busiestMonthCount, 0);
      expect(r.newStars, 0);
    });

    test('counts books, pages, quotes, and reading days within the year only', () {
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 2, 1), bookId: 'a'),
        ev(ReadingEventType.finished, DateTime(2026, 3, 1), bookId: 'b'),
        ev(ReadingEventType.sessionLogged, DateTime(2026, 2, 2), data: {'pages': 120}),
        ev(ReadingEventType.quoteSaved, DateTime(2026, 2, 3)),
        // Out of year — must not leak in.
        ev(ReadingEventType.finished, DateTime(2025, 12, 31), bookId: 'c'),
        ev(ReadingEventType.sessionLogged, DateTime(2027, 1, 1), data: {'pages': 999}),
      ];
      final r = recapFor(events, const [], 2026);
      expect(r.booksFinished, 2);
      expect(r.pagesRead, 120);
      expect(r.quotesSaved, 1);
      expect(r.readingDays, 3); // Feb 1, 2, 3
      expect(r.isEmpty, isFalse);
    });

    test('top genre is the most-finished genre, by distinct book', () {
      final books = [
        book('a', 'A', genre: 'Fantasy'),
        book('b', 'B', genre: 'Fantasy'),
        book('c', 'C', genre: 'Horror'),
      ];
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 1, 5), bookId: 'a'),
        ev(ReadingEventType.finished, DateTime(2026, 2, 5), bookId: 'b'),
        ev(ReadingEventType.finished, DateTime(2026, 3, 5), bookId: 'c'),
      ];
      final r = recapFor(events, books, 2026);
      expect(r.topGenre, 'Fantasy');
      expect(r.topGenreCount, 2);
    });

    test('favorite is the highest-rated book finished that year', () {
      final books = [book('a', 'Piranesi'), book('b', 'Dune')];
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 1, 5), bookId: 'a'),
        ev(ReadingEventType.rated, DateTime(2026, 1, 5), bookId: 'a', data: {'rating': 5}),
        ev(ReadingEventType.finished, DateTime(2026, 2, 5), bookId: 'b'),
        ev(ReadingEventType.rated, DateTime(2026, 2, 5), bookId: 'b', data: {'rating': 3}),
      ];
      final r = recapFor(events, books, 2026);
      expect(r.favorite?.title, 'Piranesi');
      expect(r.favorite?.rating, 5);
    });

    test('longest is the book with the most pages finished that year', () {
      final books = [
        book('a', 'Short', pageCount: 180),
        book('b', 'Epic', pageCount: 900),
      ];
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 1, 5), bookId: 'a'),
        ev(ReadingEventType.finished, DateTime(2026, 2, 5), bookId: 'b'),
      ];
      final r = recapFor(events, books, 2026);
      expect(r.longest?.title, 'Epic');
      expect(r.longest?.pageCount, 900);
    });

    test('first and last track finish order within the year', () {
      final books = [book('a', 'First'), book('b', 'Last')];
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 11, 20), bookId: 'b'),
        ev(ReadingEventType.finished, DateTime(2026, 1, 3), bookId: 'a'),
      ];
      final r = recapFor(events, books, 2026);
      expect(r.first?.title, 'First');
      expect(r.last?.title, 'Last');
    });

    test('busiest month is the month with the most finishes', () {
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 7, 1), bookId: 'a'),
        ev(ReadingEventType.finished, DateTime(2026, 7, 15), bookId: 'b'),
        ev(ReadingEventType.finished, DateTime(2026, 3, 2), bookId: 'c'),
      ];
      final r = recapFor(events, const [], 2026);
      expect(r.busiestMonth, 7);
      expect(r.busiestMonthCount, 2);
      expect(monthName(r.busiestMonth), 'July');
    });

    test('new stars counts only books first finished this year', () {
      final events = [
        // 'a' first finished last year, reread this year → not a new star.
        ev(ReadingEventType.finished, DateTime(2025, 6, 1), bookId: 'a'),
        ev(ReadingEventType.finished, DateTime(2026, 6, 1), bookId: 'a'),
        // 'b' brand new this year → a new star.
        ev(ReadingEventType.finished, DateTime(2026, 8, 1), bookId: 'b'),
      ];
      final r = recapFor(events, const [], 2026);
      expect(r.newStars, 1);
    });

    test('longest streak counts only days within the year', () {
      final events = [
        // A 3-day run that straddles the new year — only Jan 1 is in 2026.
        ev(ReadingEventType.sessionLogged, DateTime(2025, 12, 30), data: {'pages': 10}),
        ev(ReadingEventType.sessionLogged, DateTime(2025, 12, 31), data: {'pages': 10}),
        ev(ReadingEventType.sessionLogged, DateTime(2026, 1, 1), data: {'pages': 10}),
        // A clean 2-day run inside the year.
        ev(ReadingEventType.sessionLogged, DateTime(2026, 5, 4), data: {'pages': 10}),
        ev(ReadingEventType.sessionLogged, DateTime(2026, 5, 5), data: {'pages': 10}),
      ];
      final r = recapFor(events, const [], 2026);
      expect(r.longestStreak, 2);
    });

    test('goal met reflects the year goal and progress', () {
      final events = [
        ev(ReadingEventType.goalSet, DateTime(2026, 1, 1),
            data: {'year': 2026, 'unit': 'books', 'target': 2}),
        ev(ReadingEventType.finished, DateTime(2026, 2, 1), bookId: 'a'),
        ev(ReadingEventType.finished, DateTime(2026, 3, 1), bookId: 'b'),
      ];
      final r = recapFor(events, const [], 2026);
      expect(r.hasGoal, isTrue);
      expect(r.goalTarget, 2);
      expect(r.goalUnit, 'books');
      expect(r.goalMet, isTrue);
    });

    test('unmet pages goal reports hasGoal but not met', () {
      final events = [
        ev(ReadingEventType.goalSet, DateTime(2026, 1, 1),
            data: {'year': 2026, 'unit': 'pages', 'target': 1000}),
        ev(ReadingEventType.sessionLogged, DateTime(2026, 2, 1), data: {'pages': 300}),
      ];
      final r = recapFor(events, const [], 2026);
      expect(r.hasGoal, isTrue);
      expect(r.goalUnit, 'pages');
      expect(r.goalMet, isFalse);
    });
  });
}
