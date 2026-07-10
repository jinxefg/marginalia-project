import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/stats/badges.dart';
import 'package:marginalia/stats/stats.dart';

ReadingEvent ev(ReadingEventType type, DateTime at, {Map<String, dynamic> data = const {}}) =>
    ReadingEvent(id: newId(), at: at, type: type, data: data);

void main() {
  final today = DateTime(2026, 7, 9);

  group('currentStreak', () {
    test('zero with no activity', () {
      expect(currentStreak([], today: today), 0);
    });

    test('counts consecutive days ending today', () {
      final events = [
        ev(ReadingEventType.sessionLogged, DateTime(2026, 7, 7, 21)),
        ev(ReadingEventType.quoteSaved, DateTime(2026, 7, 8, 9)),
        ev(ReadingEventType.finished, DateTime(2026, 7, 9, 13)),
      ];
      expect(currentStreak(events, today: today), 3);
    });

    test('yesterday keeps the streak alive (not broken until a full day passes)', () {
      final events = [
        ev(ReadingEventType.sessionLogged, DateTime(2026, 7, 7)),
        ev(ReadingEventType.sessionLogged, DateTime(2026, 7, 8)),
      ];
      expect(currentStreak(events, today: today), 2);
    });

    test('a gap of two days breaks it', () {
      final events = [
        ev(ReadingEventType.sessionLogged, DateTime(2026, 7, 6)),
      ];
      expect(currentStreak(events, today: today), 0);
    });

    test('bookAdded is not reading activity', () {
      final events = [
        ev(ReadingEventType.bookAdded, DateTime(2026, 7, 9)),
      ];
      expect(currentStreak(events, today: today), 0);
    });

    test('multiple events in one day count once', () {
      final events = [
        ev(ReadingEventType.sessionLogged, DateTime(2026, 7, 9, 8)),
        ev(ReadingEventType.sessionLogged, DateTime(2026, 7, 9, 22)),
      ];
      expect(currentStreak(events, today: today), 1);
    });
  });

  group('longestStreak', () {
    test('finds the best historical run even if broken since', () {
      final events = [
        for (var d = 1; d <= 5; d++)
          ev(ReadingEventType.sessionLogged, DateTime(2026, 6, d)),
        ev(ReadingEventType.sessionLogged, DateTime(2026, 6, 20)),
        ev(ReadingEventType.sessionLogged, DateTime(2026, 6, 21)),
      ];
      expect(longestStreak(events), 5);
    });
  });

  group('statsFor', () {
    final events = [
      ev(ReadingEventType.sessionLogged, DateTime(2025, 3, 1), data: {'pages': 30}),
      ev(ReadingEventType.finished, DateTime(2025, 3, 5)),
      ev(ReadingEventType.quoteSaved, DateTime(2025, 3, 5)),
      ev(ReadingEventType.sessionLogged, DateTime(2026, 1, 2), data: {'pages': 50}),
      ev(ReadingEventType.quoteSaved, DateTime(2026, 1, 2)),
      ev(ReadingEventType.quoteSaved, DateTime(2026, 2, 14)),
      ev(ReadingEventType.finished, DateTime(2026, 2, 14)),
    ];

    test('yearly rollup only counts that year', () {
      final s2026 = statsFor(events, year: 2026);
      expect(s2026.booksFinished, 1);
      expect(s2026.pagesRead, 50);
      expect(s2026.quotesSaved, 2);
      expect(s2026.readingDays, 2);
    });

    test('lifetime is the whole log', () {
      final life = statsFor(events);
      expect(life.booksFinished, 2);
      expect(life.pagesRead, 80);
      expect(life.quotesSaved, 3);
      expect(life.readingDays, 4);
    });

    test('activeYears newest first', () {
      expect(activeYears(events), [2026, 2025]);
    });
  });

  group('badges', () {
    test('nothing earned on an empty log', () {
      expect(earnedBadges([]), isEmpty);
      expect(allBadges(), isNotEmpty);
    });

    test('first session + first quote + first finish unlock the basics', () {
      final events = [
        ev(ReadingEventType.sessionLogged, DateTime(2026, 7, 1, 14)),
        ev(ReadingEventType.quoteSaved, DateTime(2026, 7, 1, 15)),
        ev(ReadingEventType.finished, DateTime(2026, 7, 2)),
      ];
      final ids = earnedBadges(events).map((e) => e.badge.id).toSet();
      expect(ids, containsAll(['first-page', 'first-margin', 'closing-line']));
      expect(ids, isNot(contains('shelf-five')));
    });

    test('earnedAt is the moment the threshold was crossed', () {
      final events = [
        for (var d = 1; d <= 5; d++)
          ev(ReadingEventType.finished, DateTime(2026, 7, d)),
      ];
      final shelf = earnedBadges(events).singleWhere((e) => e.badge.id == 'shelf-five');
      expect(shelf.earnedAt, DateTime(2026, 7, 5));
    });

    test('7-day streak badge triggers on the 7th consecutive day', () {
      final events = [
        for (var d = 1; d <= 7; d++)
          ev(ReadingEventType.sessionLogged, DateTime(2026, 7, d)),
      ];
      final ids = earnedBadges(events).map((e) => e.badge.id);
      expect(ids, contains('week-streak'));
    });

    test('night owl needs a session before 4 a.m.', () {
      final day = [ev(ReadingEventType.sessionLogged, DateTime(2026, 7, 1, 14))];
      final night = [ev(ReadingEventType.sessionLogged, DateTime(2026, 7, 1, 2))];
      expect(earnedBadges(day).map((e) => e.badge.id), isNot(contains('night-owl')));
      expect(earnedBadges(night).map((e) => e.badge.id), contains('night-owl'));
    });
  });

  group('skyStars', () {
    ReadingEvent fin(String bookId, DateTime at) => ReadingEvent(
        id: newId(), at: at, type: ReadingEventType.finished, bookId: bookId);

    test('one star per distinct finished book, in first-finish order', () {
      final stars = skyStars([
        fin('a', DateTime(2026, 1, 1)),
        fin('b', DateTime(2026, 2, 1)),
        fin('a', DateTime(2026, 3, 1)), // reread: no new star
        ev(ReadingEventType.sessionLogged, DateTime(2026, 3, 2)),
      ]);
      expect([for (final s in stars) s.bookId], ['a', 'b']);
      expect(stars.first.at, DateTime(2026, 1, 1));
    });

    test('empty log, empty sky; finishes without a bookId add nothing', () {
      expect(skyStars([]), isEmpty);
      expect(skyStars([ev(ReadingEventType.finished, DateTime(2026, 1, 1))]), isEmpty);
    });
  });
}
