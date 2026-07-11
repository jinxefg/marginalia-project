/// The yearly reading goal, derived purely from the event log like every
/// other stat. Setting (or changing, or clearing) a goal appends a
/// `goalSet` event; the latest one for a year IS the goal. That buys the
/// same properties the rest of the stats get for free: no stored counter
/// to drift, sync via the existing append-only event union (zero schema
/// changes), and older deployed bundles simply skip the unknown event type.
library;

import '../models/models.dart';
import 'stats.dart';

enum GoalUnit { books, pages }

class ReadingGoal {
  const ReadingGoal({required this.year, required this.unit, required this.target});

  final int year;
  final GoalUnit unit;
  final int target;
}

/// The goal in force for [year]: the newest `goalSet` event for that year
/// (ties on timestamp fall to log order, i.e. the later append wins).
/// A target of 0 or less clears the goal — that's how "remove" travels
/// through sync without tombstones.
ReadingGoal? goalFor(Iterable<ReadingEvent> events, int year) {
  ReadingEvent? latest;
  for (final e in events) {
    if (e.type != ReadingEventType.goalSet) continue;
    if ((e.data['year'] as num?)?.toInt() != year) continue;
    if (latest == null || !e.at.isBefore(latest.at)) latest = e;
  }
  if (latest == null) return null;
  final target = (latest.data['target'] as num?)?.toInt() ?? 0;
  if (target <= 0) return null;
  final unit = latest.data['unit'] == 'pages' ? GoalUnit.pages : GoalUnit.books;
  return ReadingGoal(year: year, unit: unit, target: target);
}

/// How far along the goal's year is: books finished or pages logged,
/// straight out of the same numbers "The record" shows.
int goalProgress(Iterable<ReadingEvent> events, ReadingGoal goal) {
  final stats = statsFor(events, year: goal.year);
  return goal.unit == GoalUnit.books ? stats.booksFinished : stats.pagesRead;
}

/// The quiet line under the ring. Honest about the distance, never a
/// guilt trip — "behind schedule" is Goodreads' voice, not this app's.
String goalStatusLine(ReadingGoal goal, int progress, {DateTime? today}) {
  final unitWord = goal.unit == GoalUnit.books ? 'book' : 'page';
  final remaining = goal.target - progress;
  if (remaining <= 0) {
    final past = progress - goal.target;
    return past > 0
        ? 'Met, then some — $past past the mark'
        : 'Met, with the year still going';
  }

  final now = today ?? DateTime.now();
  final double elapsed;
  if (now.year > goal.year) {
    elapsed = 1;
  } else if (now.year < goal.year) {
    elapsed = 0;
  } else {
    final start = DateTime(goal.year);
    final daysInYear = DateTime(goal.year + 1).difference(start).inDays;
    elapsed = (now.difference(start).inDays + 1) / daysInYear;
  }
  final diff = progress - goal.target * elapsed;
  final margin = goal.target * 0.03 + 0.25;
  final toGo = '$remaining $unitWord${remaining == 1 ? '' : 's'} to go';
  if (diff >= margin) return '$toGo · ahead of the calendar';
  if (diff <= -margin) return '$toGo · the year has room';
  return '$toGo · right on pace';
}
