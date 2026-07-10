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
}
