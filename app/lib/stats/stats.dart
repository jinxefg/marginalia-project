/// Streaks and stats, derived purely from the event log.
/// No stored counters anywhere — the log is the only source of truth,
/// which is what makes year-to-year AND lifetime views fall out for free.
library;

import '../models/models.dart';

/// Event types that count as "you read today" for streak purposes.
const _activityTypes = {
  ReadingEventType.sessionLogged,
  ReadingEventType.finished,
  ReadingEventType.quoteSaved,
  ReadingEventType.noteAdded,
};

DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

Set<DateTime> activityDays(Iterable<ReadingEvent> events) => {
      for (final e in events)
        if (_activityTypes.contains(e.type)) _dayOf(e.at),
    };

/// Consecutive-day streak ending today or yesterday (yesterday still counts:
/// a streak isn't broken until a full day has passed with no reading).
int currentStreak(Iterable<ReadingEvent> events, {DateTime? today}) {
  final days = activityDays(events);
  if (days.isEmpty) return 0;
  var cursor = _dayOf(today ?? DateTime.now());
  if (!days.contains(cursor)) {
    cursor = cursor.subtract(const Duration(days: 1));
    if (!days.contains(cursor)) return 0;
  }
  var streak = 0;
  while (days.contains(cursor)) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return streak;
}

int longestStreak(Iterable<ReadingEvent> events) {
  final days = activityDays(events).toList()..sort();
  var best = 0, run = 0;
  DateTime? prev;
  for (final d in days) {
    run = (prev != null && d.difference(prev).inDays == 1) ? run + 1 : 1;
    if (run > best) best = run;
    prev = d;
  }
  return best;
}

class PeriodStats {
  const PeriodStats({
    required this.booksFinished,
    required this.pagesRead,
    required this.quotesSaved,
    required this.readingDays,
  });

  final int booksFinished;
  final int pagesRead;
  final int quotesSaved;
  final int readingDays;
}

PeriodStats statsFor(Iterable<ReadingEvent> events, {int? year}) {
  final inPeriod = year == null
      ? events
      : events.where((e) => e.at.year == year);
  var finished = 0, pages = 0, quotes = 0;
  final list = inPeriod.toList();
  for (final e in list) {
    switch (e.type) {
      case ReadingEventType.finished:
        finished++;
      case ReadingEventType.sessionLogged:
        pages += e.pages;
      case ReadingEventType.quoteSaved:
        quotes++;
      default:
        break;
    }
  }
  return PeriodStats(
    booksFinished: finished,
    pagesRead: pages,
    quotesSaved: quotes,
    readingDays: activityDays(list).length,
  );
}

/// One entry per distinct finished book, in first-finish order — each is a
/// star in the sky panel. Rereads don't add stars (Second Orbit is the
/// badge's job); the sky only ever grows, which is the whole point of it.
List<({String bookId, DateTime at})> skyStars(Iterable<ReadingEvent> events) {
  final seen = <String>{};
  return [
    for (final e in events)
      if (e.type == ReadingEventType.finished &&
          e.bookId != null &&
          seen.add(e.bookId!))
        (bookId: e.bookId!, at: e.at),
  ];
}

/// Years with any activity, newest first — drives the year-to-year view.
List<int> activeYears(Iterable<ReadingEvent> events) {
  final years = {for (final e in events) e.at.year}.toList()
    ..sort((a, b) => b.compareTo(a));
  return years;
}
