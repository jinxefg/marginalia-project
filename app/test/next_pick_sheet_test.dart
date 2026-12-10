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

void main() {
  Future<MarginaliaStore> storeWith(List<Book> books) async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    for (final b in books) {
      await store.addBook(b);
    }
    return store;
  }

  Book want(String title, String genre) => Book(
        id: newId(),
        title: title,
        authors: const ['Someone'],
        genre: genre,
        status: BookStatus.wantToRead,
      );

  Widget host(MarginaliaStore store) =>
      MaterialApp(home: LibraryScreen(store: store, catalog: _FakeCatalog()));

  testWidgets('pick button lives only on the Want to Read shelf', (tester) async {
    final store = await storeWith([
      want('Piranesi', 'Fantasy'),
      Book(
        id: newId(),
        title: 'Done One',
        genre: 'Fantasy',
        status: BookStatus.finished,
      ),
    ]);
    await tester.pumpWidget(host(store));
    await tester.pumpAndSettle();

    // Exactly one pick affordance, and it's the Want-to-Read shelf's.
    expect(find.byTooltip('What should I read next?'), findsOneWidget);
  });

  testWidgets('no pick button when the to-read shelf is empty', (tester) async {
    final store = await storeWith([
      Book(
        id: newId(),
        title: 'Only Finished',
        genre: 'History',
        status: BookStatus.finished,
      ),
    ]);
    await tester.pumpWidget(host(store));
    await tester.pumpAndSettle();
    expect(find.byTooltip('What should I read next?'), findsNothing);
  });

  testWidgets('tapping it shuffles and reveals a pick with actions',
      (tester) async {
    final store = await storeWith([
      want('Piranesi', 'Fantasy'),
      want('The Fifth Season', 'Fantasy'),
      want('Gone Girl', 'Mystery'),
    ]);
    await tester.pumpWidget(host(store));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('What should I read next?'));
    await tester.pump(); // open the sheet
    expect(find.text('What should I read next?'), findsOneWidget);

    // Let the shuffle run out (flicker 90ms, settles at 950ms).
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();

    expect(find.text('Tonight, the stars say:'), findsOneWidget);
    expect(find.text('Shuffle again'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Start reading this'), findsOneWidget);
  });
}
