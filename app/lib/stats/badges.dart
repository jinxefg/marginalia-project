/// Unlockable badges — rules are pure predicates over the event log (plus
/// the book list, for genre/page-count aware ones), so adding a badge is
/// one entry here and zero schema changes.
///
/// Three deliberate families (Allysa, 2026-07-10): volume (books read),
/// variety (distinct genres), depth (long books, rereads, notes) — earned
/// tiers, not padding. Icons are Lucide line icons, celestial where the
/// badge is; emoji are gone app-wide.
library;

import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/models.dart';
import 'stats.dart';

class Badge {
  const Badge({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
  });

  final String id;
  final String name;
  final String description;
  final IconData icon;
}

class EarnedBadge {
  const EarnedBadge(this.badge, this.earnedAt);
  final Badge badge;
  final DateTime earnedAt;
}

typedef _Rule = DateTime? Function(List<ReadingEvent> events, Map<String, Book> booksById);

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

/// The finish that brought the distinct-genre count (of finished books, by
/// their current genre) up to [target]. Re-genre a book and history shifts
/// with it — genres are curation, not events.
DateTime? _genresReached(List<ReadingEvent> events, Map<String, Book> books, int target) {
  final seen = <String>{};
  for (final e in events) {
    if (e.type != ReadingEventType.finished) continue;
    final genre = books[e.bookId]?.genre;
    if (genre == null) continue;
    seen.add(genre);
    if (seen.length == target) return e.at;
  }
  return null;
}

final List<(Badge, _Rule)> _registry = [
  // — Volume —
  (
    const Badge(
      id: 'first-page',
      name: 'First Page',
      description: 'Log your first reading session',
      icon: LucideIcons.bookOpen,
    ),
    (e, _) => _nthEventOf(e, ReadingEventType.sessionLogged, 1),
  ),
  (
    const Badge(
      id: 'closing-line',
      name: 'Closing Line',
      description: 'Finish your first book',
      icon: LucideIcons.star,
    ),
    (e, _) => _nthEventOf(e, ReadingEventType.finished, 1),
  ),
  (
    const Badge(
      id: 'shelf-five',
      name: 'Growing Shelf',
      description: 'Finish 5 books',
      icon: LucideIcons.sparkles,
    ),
    (e, _) => _nthEventOf(e, ReadingEventType.finished, 5),
  ),
  (
    const Badge(
      id: 'shelf-ten',
      name: 'Double Digits',
      description: 'Finish 10 books',
      icon: LucideIcons.stars,
    ),
    (e, _) => _nthEventOf(e, ReadingEventType.finished, 10),
  ),
  (
    const Badge(
      id: 'shelf-twentyfive',
      name: 'Personal Library',
      description: 'Finish 25 books',
      icon: LucideIcons.libraryBig,
    ),
    (e, _) => _nthEventOf(e, ReadingEventType.finished, 25),
  ),
  (
    const Badge(
      id: 'shelf-fifty',
      name: 'Fifty Worlds',
      description: 'Finish 50 books',
      icon: LucideIcons.moonStar,
    ),
    (e, _) => _nthEventOf(e, ReadingEventType.finished, 50),
  ),
  (
    const Badge(
      id: 'shelf-hundred',
      name: 'Hundred Worlds',
      description: 'Finish 100 books',
      icon: LucideIcons.rocket,
    ),
    (e, _) => _nthEventOf(e, ReadingEventType.finished, 100),
  ),
  // — Quotes —
  (
    const Badge(
      id: 'first-margin',
      name: 'First Margin',
      description: 'Save your first quote',
      icon: LucideIcons.quote,
    ),
    (e, _) => _nthEventOf(e, ReadingEventType.quoteSaved, 1),
  ),
  (
    const Badge(
      id: 'commonplace-book',
      name: 'Commonplace Book',
      description: 'Save 25 quotes',
      icon: LucideIcons.textQuote,
    ),
    (e, _) => _nthEventOf(e, ReadingEventType.quoteSaved, 25),
  ),
  // — Streaks —
  (
    const Badge(
      id: 'week-streak',
      name: 'Chapter a Day',
      description: 'Read 7 days in a row',
      icon: LucideIcons.flame,
    ),
    (e, _) => _streakReached(e, 7),
  ),
  (
    const Badge(
      id: 'month-streak',
      name: 'Devoted Reader',
      description: 'Read 30 days in a row',
      icon: LucideIcons.moon,
    ),
    (e, _) => _streakReached(e, 30),
  ),
  (
    const Badge(
      id: 'night-owl',
      name: 'Night Owl',
      description: 'Log a reading session between midnight and 4 a.m.',
      icon: LucideIcons.telescope,
    ),
    (e, _) {
      for (final ev in e) {
        if (ev.type == ReadingEventType.sessionLogged && ev.at.hour < 4) {
          return ev.at;
        }
      }
      return null;
    },
  ),
  // — Variety —
  (
    const Badge(
      id: 'genres-three',
      name: 'Constellation',
      description: 'Finish books in 3 different genres',
      icon: LucideIcons.sparkle,
    ),
    (e, b) => _genresReached(e, b, 3),
  ),
  (
    const Badge(
      id: 'genres-five',
      name: 'Star Chart',
      description: 'Finish books in 5 different genres',
      icon: LucideIcons.orbit,
    ),
    (e, b) => _genresReached(e, b, 5),
  ),
  (
    const Badge(
      id: 'genres-ten',
      name: 'The Whole Sky',
      description: 'Finish books in 10 different genres',
      icon: LucideIcons.eclipse,
    ),
    (e, b) => _genresReached(e, b, 10),
  ),
  // — Depth —
  (
    const Badge(
      id: 'doorstopper',
      name: 'Doorstopper',
      description: 'Finish a book of 500+ pages',
      icon: LucideIcons.hourglass,
    ),
    (e, b) {
      for (final ev in e) {
        if (ev.type == ReadingEventType.finished &&
            (b[ev.bookId]?.pageCount ?? 0) >= 500) {
          return ev.at;
        }
      }
      return null;
    },
  ),
  (
    const Badge(
      id: 'second-orbit',
      name: 'Second Orbit',
      description: 'Finish the same book twice — a true reread',
      icon: LucideIcons.repeat2,
    ),
    (e, _) {
      final finishes = <String>{};
      for (final ev in e) {
        if (ev.type != ReadingEventType.finished || ev.bookId == null) continue;
        if (!finishes.add(ev.bookId!)) return ev.at;
      }
      return null;
    },
  ),
  (
    const Badge(
      id: 'marginalian',
      name: 'Marginalian',
      description: 'Write 10 notes in the margins',
      icon: LucideIcons.notebookPen,
    ),
    (e, _) => _nthEventOf(e, ReadingEventType.noteAdded, 10),
  ),
];

List<Badge> allBadges() => [for (final (b, _) in _registry) b];

/// Evaluate every badge against the log. Events must be in insertion order
/// (the store appends, so they are). [books] powers the genre- and
/// page-count-aware badges; without it those simply don't earn.
List<EarnedBadge> earnedBadges(List<ReadingEvent> events, {List<Book> books = const []}) {
  final byId = {for (final b in books) b.id: b};
  return [
    for (final (badge, rule) in _registry)
      if (rule(events, byId) case final at?) EarnedBadge(badge, at),
  ];
}
