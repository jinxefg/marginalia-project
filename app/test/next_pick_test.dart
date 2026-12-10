import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/library/next_pick.dart';
import 'package:marginalia/models/models.dart';

Book _book(String id, {BookStatus status = BookStatus.wantToRead}) =>
    Book(id: id, title: 'Book $id', status: status);

void main() {
  group('toReadShelf', () {
    test('keeps only Want to Read books', () {
      final books = [
        _book('a'),
        _book('b', status: BookStatus.reading),
        _book('c', status: BookStatus.finished),
        _book('d'),
        _book('e', status: BookStatus.dnf),
      ];
      expect(
        [for (final b in toReadShelf(books)) b.id],
        ['a', 'd'],
      );
    });

    test('empty when nothing is want-to-read', () {
      expect(toReadShelf([_book('a', status: BookStatus.finished)]), isEmpty);
    });
  });

  group('pickNext', () {
    test('returns null for an empty shelf', () {
      expect(pickNext(const []), isNull);
      expect(pickNext(const [], avoid: _book('x')), isNull);
    });

    test('a one-book shelf always returns that book', () {
      final only = _book('a');
      expect(pickNext([only]).id, 'a');
      // Even when asked to avoid it — there is no other choice.
      expect(pickNext([only], avoid: only).id, 'a');
    });

    test('is deterministic for a given seed', () {
      final shelf = [for (var i = 0; i < 5; i++) _book('b$i')];
      final a = pickNext(shelf, random: Random(42))!.id;
      final b = pickNext(shelf, random: Random(42))!.id;
      expect(a, b);
    });

    test('never returns the avoided book when the shelf has others', () {
      final shelf = [for (var i = 0; i < 4; i++) _book('b$i')];
      final avoid = shelf[1];
      // Hammer it across many seeds; the avoided book must never come back.
      for (var seed = 0; seed < 500; seed++) {
        final got = pickNext(shelf, avoid: avoid, random: Random(seed))!;
        expect(got.id, isNot(avoid.id));
      }
    });

    test('ignores avoid when it is not on the shelf', () {
      final shelf = [_book('a'), _book('b')];
      final offShelf = _book('z');
      final seen = <String>{};
      for (var seed = 0; seed < 200; seed++) {
        seen.add(pickNext(shelf, avoid: offShelf, random: Random(seed))!.id);
      }
      // Both shelf books stay reachable — avoid didn't shrink the pool.
      expect(seen, {'a', 'b'});
    });

    test('every book on the shelf is reachable', () {
      final shelf = [for (var i = 0; i < 6; i++) _book('b$i')];
      final seen = <String>{};
      for (var seed = 0; seed < 1000; seed++) {
        seen.add(pickNext(shelf, random: Random(seed))!.id);
      }
      expect(seen.length, shelf.length);
    });
  });
}
