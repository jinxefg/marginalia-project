import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/catalog/catalog.dart';
import 'package:marginalia/main.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';

class _FakeCatalog implements BookCatalog {
  @override
  Future<List<CatalogBook>> search(String query) async => const [];
}

void main() {
  testWidgets('app boots and all four tabs render', (tester) async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    await store.addBook(Book(id: newId(), title: 'Piranesi', authors: const ['Susanna Clarke']));
    await store.addQuote(text: 'The Beauty of the House is immeasurable.', attribution: 'Piranesi');

    await tester.pumpWidget(MarginaliaApp(store: store, catalog: _FakeCatalog()));
    await tester.pumpAndSettle();

    // Library tab — new books shelve under "To read", grouped by genre.
    await tester.tap(find.text('To read · 1'));
    await tester.pumpAndSettle();
    // Coverless books typeset the title on the placeholder AND caption it.
    expect(find.text('Piranesi'), findsNWidgets(2));
    expect(find.text('Uncategorized'), findsOneWidget);

    // Quotes tab — quote text renders with typographic quotes around it.
    await tester.tap(find.text('Quotes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Beauty of the House'), findsOneWidget);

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
