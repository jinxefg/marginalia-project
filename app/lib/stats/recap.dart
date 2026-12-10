/// Year in review — the annual "wrapped" recap, derived purely from the
/// event log and the book catalog. Same contract as the rest of stats/:
/// no stored counters, no network, pure Dart so it's trivially testable and
/// every number falls straight out of the history that produced it.
///
/// The monthly sibling can reuse [recapFor] with a month window later — the
/// computation is deliberately a plain function over (events, books, range),
/// so a monthly card is just a different [DateTime] pair.
library;

import '../models/models.dart';
import 'stats.dart';

/// One book that lit up during the period — enough to name it on the card.
class RecapBook {
  const RecapBook({
    required this.bookId,
    required this.title,
    required this.authorLine,
    required this.genre,
    required this.pageCount,
    required this.rating,
    required this.finishedAt,
  });

  final String bookId;
  final String title;
  final String authorLine;
  final String? genre;
  final int? pageCount;

  /// 1..5, or 0 if unrated.
  final int rating;
  final DateTime finishedAt;
}

/// The whole recap for one year, ready to paint. Everything is nullable or
/// zero-safe so an empty (or barely-started) year still renders a card
/// instead of throwing — the UI shows a gentle "the year's still young" state.
class YearInReview {
  const YearInReview({
    required this.year,
    required this.booksFinished,
    required this.pagesRead,
    required this.quotesSaved,
    required this.readingDays,
    required this.longestStreak,
    required this.topGenre,
    required this.topGenreCount,
    required this.busiestMonth,
    required this.busiestMonthCount,
    required this.newStars,
    required this.favorite,
    required this.longest,
    required this.first,
    required this.last,
    required this.goalTarget,
    required this.goalUnit,
    required this.goalMet,
  });

  final int year;

  final int booksFinished;
  final int pagesRead;
  final int quotesSaved;
  final int readingDays;

  /// Longest consecutive-day reading run that fell within the year.
  final int longestStreak;

  /// The genre she finished most this year (by distinct books), or null when
  /// nothing finished carried a genre.
  final String? topGenre;
  final int topGenreCount;

  /// 1..12, or 0 when nothing finished — the month with the most finishes.
  final int busiestMonth;
  final int busiestMonthCount;

  /// Books finished for the FIRST time ever this year — new stars in the sky.
  final int newStars;

  /// Highest-rated book finished this year (ties → most recent), or null.
  final RecapBook? favorite;

  /// Longest book (by page count) finished this year, or null.
  final RecapBook? longest;

  /// First and last book finished this year, by finish date.
  final RecapBook? first;
  final RecapBook? last;

  /// The year's reading goal, if one was set: target + unit + whether met.
  final int goalTarget; // 0 = no goal
  final String goalUnit; // 'books' | 'pages'
  final bool goalMet;

  bool get hasGoal => goalTarget > 0;

  /// Did anything at all happen this year? Drives the empty-state card.
  bool get isEmpty =>
      booksFinished == 0 &&
      pagesRead == 0 &&
      quotesSaved == 0 &&
      readingDays == 0;
}

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// Full month name for 1..12, or '' for anything else (0 = no data).
String monthName(int month) =>
    (month >= 1 && month <= 12) ? _monthNames[month - 1] : '';

/// Latest rating (1..5) recorded for [bookId] across the whole log, 0 if
/// unrated. Same "latest `rated` event wins" rule as the store, kept here so
/// the recap stays a pure function of its inputs.
int _ratingOf(Iterable<ReadingEvent> events, String bookId) {
  var rating = 0;
  DateTime? at;
  for (final e in events) {
    if (e.type != ReadingEventType.rated || e.bookId != bookId) continue;
    if (at == null || !e.at.isBefore(at)) {
      at = e.at;
      rating = (e.data['rating'] as num?)?.toInt() ?? rating;
    }
  }
  return rating;
}

/// Longest consecutive-day activity run whose days all fall within [year].
int _longestStreakInYear(Iterable<ReadingEvent> events, int year) {
  final days = (activityDays(events).where((d) => d.year == year).toList())
    ..sort();
  var best = 0, run = 0;
  DateTime? prev;
  for (final d in days) {
    run = (prev != null && d.difference(prev).inDays == 1) ? run + 1 : 1;
    if (run > best) best = run;
    prev = d;
  }
  return best;
}

/// Build the recap for [year] from the event log and the book catalog.
YearInReview recapFor(
  Iterable<ReadingEvent> events,
  Iterable<Book> books,
  int year,
) {
  final eventList = events.toList();
  final stats = statsFor(eventList, year: year);
  final byId = {for (final b in books) b.id: b};

  // Distinct books finished THIS year, keyed to their latest finish date in
  // the year. A reread earlier the same year keeps the later finish.
  final finishedThisYear = <String, DateTime>{};
  // First-ever finish date per book, across all time — for "new stars".
  final firstFinishEver = <String, DateTime>{};
  // Finishes per calendar month this year — for "busiest month".
  final perMonth = List<int>.filled(13, 0); // index 1..12

  for (final e in eventList) {
    if (e.type != ReadingEventType.finished || e.bookId == null) continue;
    final id = e.bookId!;
    final prevFirst = firstFinishEver[id];
    if (prevFirst == null || e.at.isBefore(prevFirst)) {
      firstFinishEver[id] = e.at;
    }
    if (e.at.year != year) continue;
    final prev = finishedThisYear[id];
    if (prev == null || e.at.isAfter(prev)) finishedThisYear[id] = e.at;
    perMonth[e.at.month]++;
  }

  // Genre tally over distinct finished books.
  final genreCount = <String, int>{};
  for (final id in finishedThisYear.keys) {
    final g = byId[id]?.genre;
    if (g == null || g.trim().isEmpty) continue;
    genreCount[g] = (genreCount[g] ?? 0) + 1;
  }
  String? topGenre;
  var topGenreCount = 0;
  // Deterministic: higher count wins, ties broken by genre name so the same
  // library always yields the same card.
  for (final name in (genreCount.keys.toList()..sort())) {
    final c = genreCount[name]!;
    if (c > topGenreCount) {
      topGenre = name;
      topGenreCount = c;
    }
  }

  // Busiest month.
  var busiestMonth = 0, busiestMonthCount = 0;
  for (var m = 1; m <= 12; m++) {
    if (perMonth[m] > busiestMonthCount) {
      busiestMonthCount = perMonth[m];
      busiestMonth = m;
    }
  }

  // New stars: books whose first-ever finish landed this year.
  var newStars = 0;
  for (final entry in firstFinishEver.entries) {
    if (entry.value.year == year) newStars++;
  }

  // Resolve the named books.
  RecapBook? toRecapBook(String id) {
    final b = byId[id];
    if (b == null) return null;
    return RecapBook(
      bookId: id,
      title: b.title,
      authorLine: b.authorLine,
      genre: b.genre,
      pageCount: b.pageCount,
      rating: _ratingOf(eventList, id),
      finishedAt: finishedThisYear[id]!,
    );
  }

  final finishedBooks = [
    for (final id in finishedThisYear.keys)
      if (toRecapBook(id) case final rb?) rb,
  ];

  RecapBook? favorite;
  for (final b in finishedBooks) {
    if (b.rating <= 0) continue;
    if (favorite == null ||
        b.rating > favorite.rating ||
        (b.rating == favorite.rating &&
            b.finishedAt.isAfter(favorite.finishedAt))) {
      favorite = b;
    }
  }

  RecapBook? longest;
  for (final b in finishedBooks) {
    final pc = b.pageCount;
    if (pc == null || pc <= 0) continue;
    if (longest == null ||
        pc > (longest.pageCount ?? 0) ||
        (pc == longest.pageCount && b.finishedAt.isAfter(longest.finishedAt))) {
      longest = b;
    }
  }

  RecapBook? first, last;
  for (final b in finishedBooks) {
    if (first == null || b.finishedAt.isBefore(first.finishedAt)) first = b;
    if (last == null || b.finishedAt.isAfter(last.finishedAt)) last = b;
  }

  // Goal for the year (latest goalSet wins; target<=0 means none).
  var goalTarget = 0;
  var goalUnit = 'books';
  ReadingEvent? latestGoal;
  for (final e in eventList) {
    if (e.type != ReadingEventType.goalSet) continue;
    if ((e.data['year'] as num?)?.toInt() != year) continue;
    if (latestGoal == null || !e.at.isBefore(latestGoal.at)) latestGoal = e;
  }
  if (latestGoal != null) {
    final t = (latestGoal.data['target'] as num?)?.toInt() ?? 0;
    if (t > 0) {
      goalTarget = t;
      goalUnit = latestGoal.data['unit'] == 'pages' ? 'pages' : 'books';
    }
  }
  final goalProgress = goalUnit == 'pages' ? stats.pagesRead : stats.booksFinished;
  final goalMet = goalTarget > 0 && goalProgress >= goalTarget;

  return YearInReview(
    year: year,
    booksFinished: stats.booksFinished,
    pagesRead: stats.pagesRead,
    quotesSaved: stats.quotesSaved,
    readingDays: stats.readingDays,
    longestStreak: _longestStreakInYear(eventList, year),
    topGenre: topGenre,
    topGenreCount: topGenreCount,
    busiestMonth: busiestMonth,
    busiestMonthCount: busiestMonthCount,
    newStars: newStars,
    favorite: favorite,
    longest: longest,
    first: first,
    last: last,
    goalTarget: goalTarget,
    goalUnit: goalUnit,
    goalMet: goalMet,
  );
}
