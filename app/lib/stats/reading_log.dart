/// The reading log — "what I read, and when" — derived purely from the
/// event log, like every other stat. One `finished` event becomes one dated
/// entry; a reread (a second `finished` on the same book) shows again on its
/// own date, because reading a book twice is two honest answers to "when did
/// I read it." Entries are grouped into months, newest month first and newest
/// finish first within a month.
///
/// Pure Dart — no Flutter, no store — so the grouping is trivially testable
/// and never disagrees with the history that produced it.
library;

import '../models/models.dart';

/// One finished-reading: which book, when it was finished, its rating (0 =
/// unrated), and whether this finish is a reread (a later finish of a book
/// that was finished before).
class LogEntry {
  const LogEntry({
    required this.book,
    required this.finishedAt,
    required this.rating,
    required this.isReread,
  });

  final Book book;
  final DateTime finishedAt;
  final int rating;
  final bool isReread;
}

/// One calendar month's finished books, newest finish first.
class LogMonth {
  LogMonth({required this.year, required this.month, List<LogEntry>? entries})
      : entries = entries ?? <LogEntry>[];

  final int year; // e.g. 2026
  final int month; // 1..12
  final List<LogEntry> entries;

  int get count => entries.length;
}

/// Build the reading log from the event log.
///
/// [bookById] resolves a finished event's book; events whose book is gone
/// (deleted) are skipped, so the log never dangles. Ratings use the latest
/// `rated` event per book — same contract as `MarginaliaStore.ratingOf`,
/// kept pure here so the screen needs nothing but this function.
List<LogMonth> buildReadingLog(
  Iterable<ReadingEvent> events, {
  required Book? Function(String bookId) bookById,
}) {
  final eventList = events.toList();

  // Latest rating per book (mirror of MarginaliaStore.ratingOf).
  final rating = <String, int>{};
  final ratedAt = <String, DateTime>{};
  for (final e in eventList) {
    if (e.type != ReadingEventType.rated || e.bookId == null) continue;
    final prev = ratedAt[e.bookId!];
    if (prev == null || !e.at.isBefore(prev)) {
      ratedAt[e.bookId!] = e.at;
      rating[e.bookId!] = (e.data['rating'] as num?)?.toInt() ?? rating[e.bookId!] ?? 0;
    }
  }

  // Every finish that still points at a real book.
  final finishes = <({Book book, DateTime at})>[];
  for (final e in eventList) {
    if (e.type != ReadingEventType.finished || e.bookId == null) continue;
    final book = bookById(e.bookId!);
    if (book == null) continue;
    finishes.add((book: book, at: e.at));
  }

  // A reread is any finish of a book that was also finished at an earlier
  // instant — so the earliest finish is the first read, later ones are
  // rereads. Resolve this before sorting newest-first for display.
  final earliest = <String, DateTime>{};
  for (final f in finishes) {
    final prev = earliest[f.book.id];
    if (prev == null || f.at.isBefore(prev)) earliest[f.book.id] = f.at;
  }

  final entries = [
    for (final f in finishes)
      LogEntry(
        book: f.book,
        finishedAt: f.at,
        rating: rating[f.book.id] ?? 0,
        isReread: f.at.isAfter(earliest[f.book.id]!),
      ),
  ]..sort((a, b) => b.finishedAt.compareTo(a.finishedAt));

  // Group into months, keeping the newest-first order of first appearance.
  final months = <String, LogMonth>{};
  final order = <String>[];
  for (final entry in entries) {
    final key = '${entry.finishedAt.year}-${entry.finishedAt.month}';
    final month = months.putIfAbsent(key, () {
      order.add(key);
      return LogMonth(year: entry.finishedAt.year, month: entry.finishedAt.month);
    });
    month.entries.add(entry);
  }
  return [for (final k in order) months[k]!];
}
