/// Reading-progress math for a currently-reading book, derived purely from
/// the event log (same source of truth as every other stat). No stored
/// counters — progress is always Σ sessionLogged pages for the book.
library;

import '../models/models.dart';

/// Pages logged so far for [bookId] = the sum of its sessionLogged deltas.
/// (Negative deltas never exist today — sessions are append-only forward
/// reading — but fold handles whatever the log holds.)
int pagesLoggedForBook(Iterable<ReadingEvent> events, String bookId) => events
    .where((e) =>
        e.type == ReadingEventType.sessionLogged && e.bookId == bookId)
    .fold(0, (n, e) => n + e.pages);

/// Fraction read in 0..1, or null when it can't be known (no page count, or
/// nothing logged yet). Clamped so an over-log never shows >100%.
double? readingProgress({required int? pageCount, required int pagesLogged}) {
  if (pageCount == null || pageCount <= 0 || pagesLogged <= 0) return null;
  return (pagesLogged / pageCount).clamp(0.0, 1.0);
}

/// Forward-only delta to move the current position from [pagesLogged] to
/// absolute page [targetPage]. Never negative: the progress slider only ever
/// pushes forward, so a session logged from it is always real reading and the
/// append-only log / streak semantics stay honest. Dragging to or below where
/// you already are logs nothing (0).
int forwardDeltaTo({required int pagesLogged, required int targetPage}) {
  final delta = targetPage - pagesLogged;
  return delta > 0 ? delta : 0;
}
