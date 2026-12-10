/// "What should I read next?" — pick a book at random from the Want to Read
/// shelf. Pure Dart so the selection contract is unit-testable: given a seeded
/// [Random] the pick is deterministic, and [avoid] (the last pick) is skipped
/// whenever there's a choice, so "shuffle again" never hands you back the same
/// book you're already looking at.
library;

import 'dart:math';

import '../models/models.dart';

/// Every book on the Want to Read shelf, unordered.
List<Book> toReadShelf(Iterable<Book> books) =>
    [for (final b in books) if (b.status == BookStatus.wantToRead) b];

/// Pick one book at random from [shelf]. Returns null when the shelf is empty.
///
/// When [avoid] is supplied and the shelf holds more than one book, the result
/// is guaranteed not to be [avoid] — tapping "shuffle again" always moves you
/// on. With a single book the shelf has no other choice, so it comes back.
Book? pickNext(List<Book> shelf, {Book? avoid, Random? random}) {
  if (shelf.isEmpty) return null;
  final rng = random ?? Random();

  var pool = shelf;
  if (avoid != null && shelf.length > 1) {
    final trimmed = [for (final b in shelf) if (b.id != avoid.id) b];
    // Only narrow if `avoid` was actually on the shelf; otherwise keep all.
    if (trimmed.isNotEmpty && trimmed.length < shelf.length) pool = trimmed;
  }

  return pool[rng.nextInt(pool.length)];
}
