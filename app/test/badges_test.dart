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
}
