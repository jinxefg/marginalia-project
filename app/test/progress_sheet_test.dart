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

/// The currently-reading progress slider (continue-where-we-left-off feature).
void main() {
  Widget host(MarginaliaStore store) => MaterialApp(
      home: LibraryScreen(store: store, catalog: _FakeCatalog()));

  testWidgets('reading book with a page count → slider to update progress',
      (tester) async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    final book = Book(id: newId(), title: 'Piranesi', pageCount: 300);
    await store.addBook(book);
    await store.setStatus(book, BookStatus.reading);

    await tester.pumpWidget(host(store));
    await tester.pumpAndSettle();

    // The card's quick-log pill opens the progress sheet.
    await tester.tap(find.text('Log pages').first);
    await tester.pumpAndSettle();

    expect(find.text('Update progress'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    // Starts where you are: nothing logged yet → page 0 of 300.
    expect(find.text('Page 0 of 300 · 0%'), findsOneWidget);
    // Update is disabled until you actually move forward.
    final updateBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Update'));
    expect(updateBtn.onPressed, isNull);
  });

  testWidgets('no page count → numeric session entry still logs a session',
      (tester) async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    final book = Book(id: newId(), title: 'Untitled MS'); // no pageCount
    await store.addBook(book);
    await store.setStatus(book, BookStatus.reading);

    await tester.pumpWidget(host(store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Log pages').first);
    await tester.pumpAndSettle();

    expect(find.text('Log a session'), findsOneWidget);
    expect(find.byType(Slider), findsNothing);

    await tester.enterText(find.byType(TextField), '25');
    await tester.tap(find.widgetWithText(FilledButton, 'Log'));
    await tester.pumpAndSettle();

    final logged = store.events
        .where((e) =>
            e.type == ReadingEventType.sessionLogged && e.bookId == book.id)
        .fold<int>(0, (n, e) => n + e.pages);
    expect(logged, 25);
  });
}
