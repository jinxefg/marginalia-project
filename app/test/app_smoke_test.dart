import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/catalog/catalog.dart';
import 'package:marginalia/main.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';
import 'package:marginalia/ui/sky_screen.dart';

class _FakeCatalog implements BookCatalog {
  @override
  Future<List<CatalogBook>> search(String query) async => const [];
}

void main() {
  // The sky's animation loop repeats forever — pumpAndSettle would never
  // settle. The still frame is the same one reduced-motion users get.
  setUpAll(() => SkyScreen.debugDisableAnimation = true);

  testWidgets('app boots and all five tabs render', (tester) async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    await store.addBook(Book(id: newId(), title: 'Piranesi', authors: const ['Susanna Clarke']));
    await store.addQuote(text: 'The Beauty of the House is immeasurable.', attribution: 'Piranesi');

    await tester.pumpWidget(MarginaliaApp(store: store, catalog: _FakeCatalog()));
    await tester.pumpAndSettle();

    // Library — new books shelve under Want to Read as a genre row. The
    // book itself is NOT on the front screen (discretion: drill in first).
    expect(find.text('Currently Reading'), findsOneWidget);
    expect(find.text('Want to Read'), findsOneWidget);
    expect(find.text('Uncategorized'), findsOneWidget);
    expect(find.text('Piranesi'), findsNothing);

    // Drill into the genre row → the book list.
    await tester.tap(find.text('Uncategorized'));
    await tester.pumpAndSettle();
    expect(find.text('Piranesi'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Quotes tab — quote text renders with typographic quotes around it.
    await tester.tap(find.text('Quotes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Beauty of the House'), findsOneWidget);

    // Sky tab — no finished books yet, so the counter reads zero.
    await tester.tap(find.text('Sky'));
    await tester.pumpAndSettle();
    expect(find.text('0'), findsOneWidget);
    expect(find.text('books read'), findsOneWidget);

    // Stats tab — the quote save started a streak.
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    expect(find.text('1-day streak'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('First Margin'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('First Margin'), findsOneWidget);

    // Account tab — no sync service in this build, so the dormant copy shows.
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sync is not switched on'), findsOneWidget);
  });
}
