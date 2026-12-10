import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/stats/reading_log.dart';

ReadingEvent ev(
  ReadingEventType type,
  DateTime at, {
  String? bookId,
  Map<String, dynamic> data = const {},
}) =>
    ReadingEvent(id: newId(), at: at, type: type, bookId: bookId, data: data);

Book book(String id, {String title = 'A Book', String? genre}) =>
    Book(id: id, title: title, genre: genre, status: BookStatus.finished);

void main() {
  group('buildReadingLog', () {
    test('empty log for no events', () {
      expect(buildReadingLog(const [], bookById: (_) => null), isEmpty);
    });

    test('groups finishes by month, newest month first', () {
      final books = {
        'a': book('a', title: 'January Book'),
        'b': book('b', title: 'March Book'),
        'c': book('c', title: 'Another March'),
      };
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 1, 10), bookId: 'a'),
        ev(ReadingEventType.finished, DateTime(2026, 3, 5), bookId: 'b'),
        ev(ReadingEventType.finished, DateTime(2026, 3, 20), bookId: 'c'),
      ];
      final log = buildReadingLog(events, bookById: (id) => books[id]);

      expect(log.length, 2);
      expect(log[0].year, 2026);
      expect(log[0].month, 3);
      expect(log[0].count, 2);
      expect(log[1].month, 1);
      expect(log[1].count, 1);
    });

    test('newest finish first within a month', () {
      final books = {'a': book('a'), 'b': book('b')};
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 3, 5), bookId: 'a'),
        ev(ReadingEventType.finished, DateTime(2026, 3, 20), bookId: 'b'),
      ];
      final log = buildReadingLog(events, bookById: (id) => books[id]);
      expect(log.single.entries.map((e) => e.book.id).toList(), ['b', 'a']);
    });

    test('skips finishes whose book is gone', () {
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 3, 5), bookId: 'ghost'),
      ];
      expect(buildReadingLog(events, bookById: (_) => null), isEmpty);
    });

    test('attaches the latest rating', () {
      final books = {'a': book('a')};
      final events = [
        ev(ReadingEventType.rated, DateTime(2026, 2, 1),
            bookId: 'a', data: {'rating': 3}),
        ev(ReadingEventType.rated, DateTime(2026, 3, 1),
            bookId: 'a', data: {'rating': 5}),
        ev(ReadingEventType.finished, DateTime(2026, 3, 5), bookId: 'a'),
      ];
      final entry = buildReadingLog(events, bookById: (id) => books[id])
          .single
          .entries
          .single;
      expect(entry.rating, 5);
    });

    test('rating defaults to 0 when unrated', () {
      final books = {'a': book('a')};
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 3, 5), bookId: 'a'),
      ];
      final entry = buildReadingLog(events, bookById: (id) => books[id])
          .single
          .entries
          .single;
      expect(entry.rating, 0);
    });

    test('a reread shows twice; the later finish is flagged a reread', () {
      final books = {'a': book('a')};
      final events = [
        ev(ReadingEventType.finished, DateTime(2025, 6, 1), bookId: 'a'),
        ev(ReadingEventType.finished, DateTime(2026, 9, 1), bookId: 'a'),
      ];
      final log = buildReadingLog(events, bookById: (id) => books[id]);
      expect(log.length, 2); // two different months
      // Newest month first: 2026-09 is the reread, 2025-06 the first read.
      expect(log[0].year, 2026);
      expect(log[0].entries.single.isReread, isTrue);
      expect(log[1].year, 2025);
      expect(log[1].entries.single.isReread, isFalse);
    });

    test('ignores non-finished events', () {
      final books = {'a': book('a')};
      final events = [
        ev(ReadingEventType.started, DateTime(2026, 3, 1), bookId: 'a'),
        ev(ReadingEventType.sessionLogged, DateTime(2026, 3, 2),
            bookId: 'a', data: {'pages': 10}),
        ev(ReadingEventType.quoteSaved, DateTime(2026, 3, 3), bookId: 'a'),
      ];
      expect(buildReadingLog(events, bookById: (id) => books[id]), isEmpty);
    });
  });
}
