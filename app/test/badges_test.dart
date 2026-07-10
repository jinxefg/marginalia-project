import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/stats/badges.dart';

ReadingEvent _ev(ReadingEventType type, DateTime at, {String? bookId}) =>
    ReadingEvent(id: newId(), at: at, type: type, bookId: bookId);

Book _book(String id, {String? genre, int? pages}) =>
    Book(id: id, title: id, genre: genre, pageCount: pages);

Set<String> _ids(List<EarnedBadge> earned) => {for (final e in earned) e.badge.id};

void main() {
  final day = DateTime(2026, 7, 1);

  group('volume badges', () {
    test('finish counts earn their tiers in order', () {
      final events = [
        for (var i = 0; i < 10; i++)
          _ev(ReadingEventType.finished, day.add(Duration(days: i)), bookId: 'b$i'),
      ];
      final ids = _ids(earnedBadges(events));
      expect(ids, containsAll(['closing-line', 'shelf-five', 'shelf-ten']));
      expect(ids, isNot(contains('shelf-twentyfive')));
    });
  });

  group('variety badges', () {
    final books = [
      _book('b1', genre: 'Fantasy'),
      _book('b2', genre: 'Sci-Fi'),
      _book('b3', genre: 'Romance'),
      _book('b4'), // uncategorized never counts toward variety
    ];

    test('three distinct finished genres earn Constellation', () {
      final events = [
        _ev(ReadingEventType.finished, day, bookId: 'b1'),
        _ev(ReadingEventType.finished, day, bookId: 'b2'),
        _ev(ReadingEventType.finished, day, bookId: 'b4'),
        _ev(ReadingEventType.finished, day.add(const Duration(days: 1)), bookId: 'b3'),
      ];
      final earned = earnedBadges(events, books: books);
      expect(_ids(earned), contains('genres-three'));
      // Earned at the finish that completed the third genre, not import time.
      final at = earned.firstWhere((e) => e.badge.id == 'genres-three').earnedAt;
      expect(at, day.add(const Duration(days: 1)));
    });

    test('same genre twice is one star, and no books means no variety', () {
      final events = [
        _ev(ReadingEventType.finished, day, bookId: 'b1'),
        _ev(ReadingEventType.finished, day, bookId: 'b1'),
        _ev(ReadingEventType.finished, day, bookId: 'b2'),
      ];
      expect(_ids(earnedBadges(events, books: books)), isNot(contains('genres-three')));
      expect(_ids(earnedBadges(events)), isNot(contains('genres-three')));
    });
  });

  group('depth badges', () {
    test('Doorstopper needs a 500+ page finish', () {
      final books = [_book('big', pages: 512), _book('small', pages: 180)];
      expect(
        _ids(earnedBadges([_ev(ReadingEventType.finished, day, bookId: 'small')], books: books)),
        isNot(contains('doorstopper')),
      );
      expect(
        _ids(earnedBadges([_ev(ReadingEventType.finished, day, bookId: 'big')], books: books)),
        contains('doorstopper'),
      );
    });

    test('Second Orbit is finishing the same book twice', () {
      final once = [
        _ev(ReadingEventType.finished, day, bookId: 'b1'),
        _ev(ReadingEventType.finished, day, bookId: 'b2'),
      ];
      expect(_ids(earnedBadges(once)), isNot(contains('second-orbit')));
      final twice = [...once, _ev(ReadingEventType.finished, day, bookId: 'b1')];
      expect(_ids(earnedBadges(twice)), contains('second-orbit'));
    });

    test('Marginalian is the tenth note', () {
      final nine = [
        for (var i = 0; i < 9; i++) _ev(ReadingEventType.noteAdded, day, bookId: 'b1'),
      ];
      expect(_ids(earnedBadges(nine)), isNot(contains('marginalian')));
      final ten = [...nine, _ev(ReadingEventType.noteAdded, day, bookId: 'b1')];
      expect(_ids(earnedBadges(ten)), contains('marginalian'));
    });
  });

  test('registry ids are unique', () {
    final ids = [for (final b in allBadges()) b.id];
    expect(ids.toSet().length, ids.length);
  });

  group('month badges', () {
    test('three finishes in one calendar month earn Full Moon', () {
      final events = [
        _ev(ReadingEventType.finished, DateTime(2026, 7, 2), bookId: 'b1'),
        _ev(ReadingEventType.finished, DateTime(2026, 7, 14), bookId: 'b2'),
        _ev(ReadingEventType.finished, DateTime(2026, 7, 29), bookId: 'b3'),
      ];
      final earned = earnedBadges(events);
      expect(_ids(earned), contains('full-moon'));
      expect(_ids(earned), isNot(contains('blue-moon')));
      // Earned at the finish that completed the month, not before.
      final at = earned.firstWhere((e) => e.badge.id == 'full-moon').earnedAt;
      expect(at, DateTime(2026, 7, 29));
    });

    test('finishes spread across months do not earn Full Moon', () {
      final events = [
        for (var m = 1; m <= 6; m++)
          _ev(ReadingEventType.finished, DateTime(2026, m, 10), bookId: 'b$m'),
      ];
      expect(_ids(earnedBadges(events)), isNot(contains('full-moon')));
    });

    test('five in one month earn Blue Moon', () {
      final events = [
        for (var i = 1; i <= 5; i++)
          _ev(ReadingEventType.finished, DateTime(2026, 3, i), bookId: 'b$i'),
      ];
      expect(_ids(earnedBadges(events)), containsAll(['full-moon', 'blue-moon']));
    });

    test('six months running earn Many Moons, even across a year boundary', () {
      final events = [
        _ev(ReadingEventType.finished, DateTime(2025, 10, 5), bookId: 'b1'),
        _ev(ReadingEventType.finished, DateTime(2025, 11, 5), bookId: 'b2'),
        _ev(ReadingEventType.finished, DateTime(2025, 12, 5), bookId: 'b3'),
        _ev(ReadingEventType.finished, DateTime(2026, 1, 5), bookId: 'b4'),
        _ev(ReadingEventType.finished, DateTime(2026, 2, 5), bookId: 'b5'),
        _ev(ReadingEventType.finished, DateTime(2026, 3, 5), bookId: 'b6'),
      ];
      final earned = earnedBadges(events);
      expect(_ids(earned), contains('many-moons'));
      final at = earned.firstWhere((e) => e.badge.id == 'many-moons').earnedAt;
      expect(at, DateTime(2026, 3, 5));
    });

    test('a gap month resets the Many Moons run', () {
      final events = [
        for (final m in [1, 2, 3, 5, 6, 7])
          _ev(ReadingEventType.finished, DateTime(2026, m, 10), bookId: 'b$m'),
      ];
      expect(_ids(earnedBadges(events)), isNot(contains('many-moons')));
    });
  });

  group('year badges', () {
    test('twelve finishes in one year earn Twelve Moons only', () {
      final events = [
        for (var i = 0; i < 12; i++)
          _ev(ReadingEventType.finished, DateTime(2026, 1 + i % 12, 1 + i), bookId: 'y$i'),
      ];
      final ids = _ids(earnedBadges(events));
      expect(ids, contains('twelve-moons'));
      expect(ids, isNot(contains('full-orbit')));
      expect(ids, isNot(contains('light-year')));
    });

    test('finishes split across years do not pool', () {
      final events = [
        for (var i = 0; i < 6; i++)
          _ev(ReadingEventType.finished, DateTime(2025, 1 + i, 10), bookId: 'a$i'),
        for (var i = 0; i < 6; i++)
          _ev(ReadingEventType.finished, DateTime(2026, 1 + i, 10), bookId: 'b$i'),
      ];
      expect(_ids(earnedBadges(events)), isNot(contains('twelve-moons')));
    });

    test('fifty-two in a year earn the whole yearly ladder', () {
      final events = [
        for (var i = 0; i < 52; i++)
          _ev(ReadingEventType.finished,
              DateTime(2026, 1 + (i ~/ 5), 1 + i % 28), bookId: 'w$i'),
      ];
      expect(_ids(earnedBadges(events)),
          containsAll(['twelve-moons', 'full-orbit', 'light-year']));
    });
  });
}
