import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/catalog/catalog.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';
import 'package:marginalia/ui/library_screen.dart';

class _FakeCatalog implements BookCatalog {
  @override
  Future<List<CatalogBook>> search(String query) async => const [];
}

/// Build 15: shelf genres render as a grid of small stardust squares
/// ("small squares with the words still on the color rather than rows"),
/// not stacked full-width rows.
void main() {
  Future<MarginaliaStore> seededStore() async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    await store.addBook(Book(
        id: newId(),
        title: 'Piranesi',
        authors: const ['Susanna Clarke'],
        genre: 'Fantasy'));
    await store.addBook(Book(
        id: newId(),
        title: 'The Fifth Season',
        authors: const ['N. K. Jemisin'],
        genre: 'Fantasy'));
    await store.addBook(Book(
        id: newId(),
        title: 'Gone Girl',
        authors: const ['Gillian Flynn'],
        genre: 'Mystery'));
    return store;
  }

  Widget host(MarginaliaStore store) => MaterialApp(
      home: LibraryScreen(store: store, catalog: _FakeCatalog()));

  testWidgets('shelf genres are a grid of squares, several to a row',
      (tester) async {
    final store = await seededStore();
    await tester.pumpWidget(host(store));
    await tester.pumpAndSettle();

    // Both genres live inside a GridView, with the name and count on the
    // square itself.
    expect(find.byType(GridView), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(GridView), matching: find.text('Fantasy')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(GridView), matching: find.text('Mystery')),
        findsOneWidget);
    expect(find.text('2 books'), findsOneWidget);
    expect(find.text('1 book'), findsOneWidget);

    // Small squares: side by side on one row (same vertical position),
    // and square-shaped, not a full-width bar.
    final fantasy = tester.getRect(
        find.ancestor(
            of: find.text('Fantasy'),
            matching: find.byType(InkWell)).first);
    final mystery = tester.getRect(
        find.ancestor(
            of: find.text('Mystery'),
            matching: find.byType(InkWell)).first);
    expect(fantasy.top, mystery.top);
    expect(fantasy.width, closeTo(fantasy.height, 1.0));
    expect(fantasy.width, lessThan(160));
  });

  testWidgets('tapping a square drills into that genre\'s books',
      (tester) async {
    final store = await seededStore();
    await tester.pumpWidget(host(store));
    await tester.pumpAndSettle();

    expect(find.text('Gone Girl'), findsNothing); // discretion: drill first
    await tester.tap(find.text('Mystery'));
    await tester.pumpAndSettle();
    expect(find.text('Gone Girl'), findsOneWidget);
    expect(find.text('The Fifth Season'), findsNothing);
  });
}
