import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/stats/goal.dart';
import 'package:marginalia/stats/stats.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';
import 'package:marginalia/theme.dart';
import 'package:marginalia/ui/stats_screen.dart';

ReadingEvent ev(
  ReadingEventType type,
  DateTime at, {
  String? bookId,
  Map<String, dynamic> data = const {},
}) =>
    ReadingEvent(id: newId(), at: at, type: type, bookId: bookId, data: data);

ReadingEvent goalEv(int year, String unit, int target, DateTime at) => ev(
      ReadingEventType.goalSet,
      at,
      data: {'year': year, 'unit': unit, 'target': target},
    );

void main() {
  group('goalFor', () {
    test('null when no goal was ever set', () {
      expect(goalFor([], 2026), isNull);
    });

    test('reads the goal back', () {
      final g = goalFor([goalEv(2026, 'books', 24, DateTime(2026, 1, 1))], 2026);
      expect(g, isNotNull);
      expect(g!.unit, GoalUnit.books);
      expect(g.target, 24);
      expect(g.year, 2026);
    });

    test('latest goalSet wins', () {
      final g = goalFor([
        goalEv(2026, 'books', 24, DateTime(2026, 1, 1)),
        goalEv(2026, 'pages', 8000, DateTime(2026, 3, 1)),
      ], 2026);
      expect(g!.unit, GoalUnit.pages);
      expect(g.target, 8000);
    });

    test('order in the log breaks a timestamp tie (later append wins)', () {
      final at = DateTime(2026, 2, 1, 12);
      final g = goalFor([
        goalEv(2026, 'books', 10, at),
        goalEv(2026, 'books', 20, at),
      ], 2026);
      expect(g!.target, 20);
    });

    test('goals are per-year', () {
      final events = [goalEv(2025, 'books', 12, DateTime(2025, 1, 1))];
      expect(goalFor(events, 2025), isNotNull);
      expect(goalFor(events, 2026), isNull);
    });

    test('target 0 clears the goal', () {
      final g = goalFor([
        goalEv(2026, 'books', 24, DateTime(2026, 1, 1)),
        goalEv(2026, 'books', 0, DateTime(2026, 2, 1)),
      ], 2026);
      expect(g, isNull);
    });

    test('setting again after a clear resurrects', () {
      final g = goalFor([
        goalEv(2026, 'books', 24, DateTime(2026, 1, 1)),
        goalEv(2026, 'books', 0, DateTime(2026, 2, 1)),
        goalEv(2026, 'books', 12, DateTime(2026, 3, 1)),
      ], 2026);
      expect(g!.target, 12);
    });
  });

  group('goalProgress', () {
    test('books goal counts finished events in the year', () {
      final goal = const ReadingGoal(year: 2026, unit: GoalUnit.books, target: 24);
      final events = [
        ev(ReadingEventType.finished, DateTime(2026, 2, 1), bookId: 'a'),
        ev(ReadingEventType.finished, DateTime(2026, 3, 1), bookId: 'b'),
        ev(ReadingEventType.finished, DateTime(2025, 12, 30), bookId: 'c'), // wrong year
      ];
      expect(goalProgress(events, goal), 2);
    });

    test('pages goal sums logged sessions in the year', () {
      final goal = const ReadingGoal(year: 2026, unit: GoalUnit.pages, target: 5000);
      final events = [
        ev(ReadingEventType.sessionLogged, DateTime(2026, 2, 1), data: {'pages': 40}),
        ev(ReadingEventType.sessionLogged, DateTime(2026, 2, 2), data: {'pages': 25}),
        ev(ReadingEventType.sessionLogged, DateTime(2025, 2, 2), data: {'pages': 99}),
      ];
      expect(goalProgress(events, goal), 65);
    });
  });

  group('goalStatusLine', () {
    const goal = ReadingGoal(year: 2026, unit: GoalUnit.books, target: 24);

    test('met exactly', () {
      expect(goalStatusLine(goal, 24), 'Met, with the year still going');
    });

    test('past the mark', () {
      expect(goalStatusLine(goal, 27), 'Met, then some — 3 past the mark');
    });

    test('ahead of the calendar', () {
      // Mid-July: ~13 books expected of 24; 20 done is clearly ahead.
      expect(
        goalStatusLine(goal, 20, today: DateTime(2026, 7, 11)),
        '4 books to go · ahead of the calendar',
      );
    });

    test('the year has room', () {
      expect(
        goalStatusLine(goal, 5, today: DateTime(2026, 7, 11)),
        '19 books to go · the year has room',
      );
    });

    test('right on pace', () {
      expect(
        goalStatusLine(goal, 13, today: DateTime(2026, 7, 11)),
        '11 books to go · right on pace',
      );
    });

    test('singular unit word', () {
      expect(
        goalStatusLine(
          const ReadingGoal(year: 2026, unit: GoalUnit.books, target: 24),
          23,
          today: DateTime(2026, 12, 30),
        ),
        startsWith('1 book to go'),
      );
    });
  });

  group('goal events stay out of other stats', () {
    test('goalSet is not reading activity for streaks', () {
      final events = [goalEv(2026, 'books', 24, DateTime(2026, 7, 9))];
      expect(currentStreak(events, today: DateTime(2026, 7, 9)), 0);
      expect(activityDays(events), isEmpty);
    });

    test('goalSet adds nothing to the record numbers', () {
      final s = statsFor([goalEv(2026, 'books', 24, DateTime(2026, 7, 9))], year: 2026);
      expect(s.booksFinished, 0);
      expect(s.pagesRead, 0);
      expect(s.quotesSaved, 0);
      expect(s.readingDays, 0);
    });
  });

  group('store round-trip', () {
    test('setGoal persists and reloads', () async {
      final storage = InMemoryStorage();
      final store = MarginaliaStore(storage);
      await store.load();
      await store.setGoal(2026, unit: GoalUnit.pages, target: 6000);

      final reloaded = MarginaliaStore(storage);
      await reloaded.load();
      final g = goalFor(reloaded.events, 2026);
      expect(g!.unit, GoalUnit.pages);
      expect(g.target, 6000);
    });

    test('clearGoal removes it (and survives reload)', () async {
      final storage = InMemoryStorage();
      final store = MarginaliaStore(storage);
      await store.load();
      await store.setGoal(2026, unit: GoalUnit.books, target: 24);
      await store.clearGoal(2026);

      final reloaded = MarginaliaStore(storage);
      await reloaded.load();
      expect(goalFor(reloaded.events, 2026), isNull);
    });
  });

  group('Stats screen goal UI', () {
    Future<MarginaliaStore> freshStore() async {
      final store = MarginaliaStore(InMemoryStorage());
      await store.load();
      return store;
    }

    Widget wrap(MarginaliaStore store) => MaterialApp(
          theme: marginaliaTheme(),
          home: StatsScreen(store: store),
        );

    testWidgets('no goal → invitation; setting one shows the ring', (tester) async {
      final store = await freshStore();
      await tester.pumpWidget(wrap(store));

      expect(
        find.textContaining('Set a reading goal'),
        findsOneWidget,
      );

      await tester.tap(find.textContaining('Set a reading goal'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '24');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('The goal'), findsOneWidget);
      expect(find.text('of 24 books'), findsOneWidget);
      expect(find.textContaining('Set a reading goal'), findsNothing);
    });

    testWidgets('progress counts finished books this year', (tester) async {
      final store = await freshStore();
      final year = DateTime.now().year;
      await store.setGoal(year, unit: GoalUnit.books, target: 10);
      for (final title in ['A', 'B', 'C']) {
        final b = await store.addBook(Book(id: newId(), title: title));
        await store.setStatus(b, BookStatus.finished);
      }

      await tester.pumpWidget(wrap(store));
      expect(find.text('3'), findsWidgets); // ring center
      expect(find.text('of 10 books'), findsOneWidget);
      expect(find.textContaining('7 books to go'), findsOneWidget);
    });

    testWidgets('edit changes the target; remove brings the invitation back',
        (tester) async {
      final store = await freshStore();
      await store.setGoal(DateTime.now().year, unit: GoalUnit.books, target: 10);

      await tester.pumpWidget(wrap(store));
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      expect(find.text('10'), findsWidgets); // prefilled
      await tester.enterText(find.byType(TextField), '30');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('of 30 books'), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove goal'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Set a reading goal'), findsOneWidget);
    });

    testWidgets('pages goal reads in pages', (tester) async {
      final store = await freshStore();
      final year = DateTime.now().year;
      await store.setGoal(year, unit: GoalUnit.pages, target: 5000);
      final b = await store.addBook(Book(id: newId(), title: 'A'));
      await store.logSession(b, 120);

      await tester.pumpWidget(wrap(store));
      expect(find.text('120'), findsOneWidget);
      expect(find.text('of 5000 pages'), findsOneWidget);
    });
  });
}
