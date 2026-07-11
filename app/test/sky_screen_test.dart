import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';
import 'package:marginalia/ui/sky_screen.dart';

void main() {
  setUpAll(() => SkyScreen.debugDisableAnimation = true);

  Future<MarginaliaStore> storeWithFinishes(int n) async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    for (var i = 0; i < n; i++) {
      final book = Book(id: newId(), title: 'Book $i');
      await store.addBook(book);
      await store.setStatus(book, BookStatus.finished);
    }
    return store;
  }

  testWidgets('empty sky shows a zero counter and the invitation', (tester) async {
    final store = await storeWithFinishes(0);
    await tester.pumpWidget(MaterialApp(home: SkyScreen(store: store)));
    await tester.pumpAndSettle();

    expect(find.text('0'), findsOneWidget);
    expect(find.text('books read'), findsOneWidget);
    expect(find.textContaining('Finish a book'), findsOneWidget);
  });

  testWidgets('counter matches distinct finished books, singular reads right',
      (tester) async {
    final store = await storeWithFinishes(1);
    await tester.pumpWidget(MaterialApp(home: SkyScreen(store: store)));
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);
    expect(find.text('book read'), findsOneWidget);
    expect(find.textContaining('never resets'), findsOneWidget);
  });

  testWidgets('counter updates live when the store gains a finish', (tester) async {
    final store = await storeWithFinishes(2);
    await tester.pumpWidget(MaterialApp(home: SkyScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);

    final book = Book(id: newId(), title: 'Third');
    await store.addBook(book);
    await store.setStatus(book, BookStatus.finished);
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
    expect(find.text('books read'), findsOneWidget);
  });

  group('skyStarBasePositions', () {
    const size = Size(400, 800);
    List<String> ids(int n) => [for (var i = 0; i < n; i++) 'book-$i'];

    test('is deterministic', () {
      expect(skyStarBasePositions(ids(25), size),
          skyStarBasePositions(ids(25), size));
    });

    test('existing stars never move as the sky grows', () {
      final before = skyStarBasePositions(ids(12), size);
      final after = skyStarBasePositions(ids(40), size);
      expect(after.sublist(0, 12), before);
    });

    test('every star keeps clear of the centered counter', () {
      final center = Offset(size.width / 2, size.height / 2);
      final exclusion = math.min(130.0, size.shortestSide * 0.30) + 14;
      for (final p in skyStarBasePositions(ids(60), size)) {
        expect((p - center).distance, greaterThanOrEqualTo(exclusion - 0.001));
      }
    });

    test('stars stay inside the frame', () {
      for (final p in skyStarBasePositions(ids(60), size)) {
        expect(p.dx, inInclusiveRange(0, size.width));
        expect(p.dy, inInclusiveRange(0, size.height));
      }
    });

    test('no two stars pile on top of each other', () {
      final placed = skyStarBasePositions(ids(40), size);
      var minDist = double.maxFinite;
      for (var i = 0; i < placed.length; i++) {
        for (var j = i + 1; j < placed.length; j++) {
          final d = (placed[i] - placed[j]).distance;
          if (d < minDist) minDist = d;
        }
      }
      // Best-candidate spacing is best-effort, not a hard guarantee — but
      // for these fixed seeds the layout is deterministic, so this asserts
      // the actual breathing room stays comfortably above collision range.
      expect(minDist, greaterThan(18.0));
    });
  });
}
