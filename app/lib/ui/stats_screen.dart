import 'package:flutter/material.dart' hide Badge;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../stats/badges.dart';
import '../stats/stats.dart';
import '../store/store.dart';
import '../theme.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.store});

  final MarginaliaStore store;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int? _year; // null = lifetime

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Stats')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final events = widget.store.events;
          final years = activeYears(events);
          final selected = _year != null && years.contains(_year) ? _year : null;
          final stats = statsFor(events, year: selected);
          final earned = earnedBadges(events, books: widget.store.books);
          final earnedIds = {for (final e in earned) e.badge.id};

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _StreakHero(
                current: currentStreak(events),
                longest: longestStreak(events),
              ),
              const SizedBox(height: 20),
              // Year-to-year AND lifetime from the same event log.
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Lifetime'),
                    selected: selected == null,
                    onSelected: (_) => setState(() => _year = null),
                  ),
                  for (final y in years)
                    ChoiceChip(
                      label: Text('$y'),
                      selected: selected == y,
                      onSelected: (_) => setState(() => _year = y),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _StatCard(label: 'Books finished', value: '${stats.booksFinished}'),
                  const SizedBox(width: 10),
                  _StatCard(label: 'Pages read', value: '${stats.pagesRead}'),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _StatCard(label: 'Quotes saved', value: '${stats.quotesSaved}'),
                  const SizedBox(width: 10),
                  _StatCard(label: 'Reading days', value: '${stats.readingDays}'),
                ],
              ),
              const SizedBox(height: 24),
              const Text(
                'Badges',
                style: TextStyle(fontFamily: 'Lora', fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              for (final badge in allBadges())
                _BadgeTile(badge: badge, earned: earnedIds.contains(badge.id)),
            ],
          );
        },
      ),
    );
  }
}

class _StreakHero extends StatelessWidget {
  const _StreakHero({required this.current, required this.longest});

  final int current;
  final int longest;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(
              current > 0 ? LucideIcons.flame : LucideIcons.bookOpen,
              size: 40,
              color: current > 0 ? MPalette.gold : MPalette.inkSoft,
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$current-day streak',
                  style: const TextStyle(
                    fontFamily: 'Lora',
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  longest > 0 ? 'Longest: $longest days' : 'Read today to start one',
                  style: const TextStyle(color: MPalette.inkSoft),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontFamily: 'Lora',
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: MPalette.accentDeep,
                ),
              ),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 12.5, color: MPalette.inkSoft)),
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, required this.earned});

  final Badge badge;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: earned ? 1 : 0.45,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(badge.icon, size: 26, color: earned ? MPalette.gold : MPalette.inkSoft),
        title: Text(badge.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(badge.description),
        trailing: earned
            ? const Icon(LucideIcons.circleCheck, color: MPalette.accent)
            : const Icon(LucideIcons.lock, color: MPalette.inkSoft, size: 18),
      ),
    );
  }
}
