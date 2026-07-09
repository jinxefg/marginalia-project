/// Unlockable badges — rules are pure predicates over the event log,
/// so adding a badge is one entry here and zero schema changes.
library;

import '../models/models.dart';
import 'stats.dart';

class Badge {
  const Badge({
    required this.id,
    required this.name,
    required this.description,
    required this.emoji,
  });

  final String id;
  final String name;
  final String description;
  final String emoji;
}

class EarnedBadge {
  const EarnedBadge(this.badge, this.earnedAt);
  final Badge badge;
  final DateTime earnedAt;
}

typedef _Rule = DateTime? Function(List<ReadingEvent> events);

DateTime? _nthEventOf(
  List<ReadingEvent> events,
  ReadingEventType type,
  int n,
) {
  var count = 0;
  for (final e in events) {
    if (e.type == type && ++count == n) return e.at;
  }
  return null;
}

DateTime? _streakReached(List<ReadingEvent> events, int target) {
  // Walk activity days in order; return the day the run first hits target.
  final days = activityDays(events).toList()..sort();
  var run = 0;
  DateTime? prev;
  for (final d in days) {
    run = (prev != null && d.difference(prev).inDays == 1) ? run + 1 : 1;
    prev = d;
    if (run == target) return d;
  }
  return null;
}

final List<(Badge, _Rule)> _registry = [
  (
    const Badge(
      id: 'first-page',
      name: 'First Page',
      description: 'Log your first reading session',
      emoji: '📖',
    ),
    (e) => _nthEventOf(e, ReadingEventType.sessionLogged, 1),
  ),
  (
    const Badge(
      id: 'closing-line',
      name: 'Closing Line',
      description: 'Finish your first book',
      emoji: '🏁',
    ),
    (e) => _nthEventOf(e, ReadingEventType.finished, 1),
  ),
  (
    const Badge(
      id: 'shelf-five',
      name: 'Growing Shelf',
      description: 'Finish 5 books',
      emoji: '📚',
    ),
    (e) => _nthEventOf(e, ReadingEventType.finished, 5),
  ),
  (
    const Badge(
      id: 'shelf-twentyfive',
      name: 'Personal Library',
      description: 'Finish 25 books',
      emoji: '🏛️',
    ),
    (e) => _nthEventOf(e, ReadingEventType.finished, 25),
  ),
  (
    const Badge(
      id: 'first-margin',
      name: 'First Margin',
      description: 'Save your first quote',
      emoji: '✒️',
    ),
    (e) => _nthEventOf(e, ReadingEventType.quoteSaved, 1),
  ),
  (
    const Badge(
      id: 'commonplace-book',
      name: 'Commonplace Book',
      description: 'Save 25 quotes',
      emoji: '🪶',
    ),
    (e) => _nthEventOf(e, ReadingEventType.quoteSaved, 25),
  ),
  (
    const Badge(
      id: 'week-streak',
      name: 'Chapter a Day',
      description: 'Read 7 days in a row',
      emoji: '🔥',
    ),
    (e) => _streakReached(e, 7),
  ),
  (
    const Badge(
      id: 'month-streak',
      name: 'Devoted Reader',
      description: 'Read 30 days in a row',
      emoji: '🌙',
    ),
    (e) => _streakReached(e, 30),
  ),
  (
    const Badge(
      id: 'night-owl',
      name: 'Night Owl',
      description: 'Log a reading session between midnight and 4 a.m.',
      emoji: '🦉',
    ),
    (e) {
      for (final ev in e) {
        if (ev.type == ReadingEventType.sessionLogged && ev.at.hour < 4) {
          return ev.at;
        }
      }
      return null;
    },
  ),
];

List<Badge> allBadges() => [for (final (b, _) in _registry) b];

/// Evaluate every badge against the log. Events must be in insertion order
/// (the store appends, so they are).
List<EarnedBadge> earnedBadges(List<ReadingEvent> events) => [
      for (final (badge, rule) in _registry)
        if (rule(events) case final at?) EarnedBadge(badge, at),
    ];
