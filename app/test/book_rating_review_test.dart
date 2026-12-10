import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';
import 'package:marginalia/ui/library_screen.dart';

/// The star rating + quick review on a book's detail sheet (queue item 4).
void main() {
  Widget host(MarginaliaStore store, Book book) =>
      MaterialApp(home: Scaffold(body: BookSheet(book: book, store: store)));

  testWidgets('tapping a star rates the book; Clear removes it',
      (tester) async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    final book = Book(id: 'b1', title: 'Piranesi');
    await store.addBook(book);

    await tester.pumpWidget(host(store, book));
    await tester.pumpAndSettle();

    expect(find.text('Rating'), findsOneWidget);
    expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(5));
    expect(find.text('Clear'), findsNothing); // nothing to clear yet

    await tester.tap(find.byTooltip('4 stars'));
    await tester.pumpAndSettle();

    expect(store.ratingOf('b1'), 4);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(4));
    expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(1));

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(store.ratingOf('b1'), 0);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
  });

  testWidgets('quick review: add via sheet, shows a card, Edit label flips',
      (tester) async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    final book = Book(id: 'b1', title: 'Piranesi');
    await store.addBook(book);

    await tester.pumpWidget(host(store, book));
    await tester.pumpAndSettle();

    expect(find.text('Quick review'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget); // empty-state button

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byType(TextField).last, 'A house made of statues and tides.');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(store.reviewOf('b1'), 'A house made of statues and tides.');
    expect(find.text('A house made of statues and tides.'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget); // button flipped from Add
    expect(find.text('Add'), findsNothing);
  });
}
