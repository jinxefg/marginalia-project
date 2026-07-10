import 'package:flutter/material.dart' hide Badge;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../stats/badges.dart';
import '../stats/stats.dart';
import '../store/store.dart';
import '../theme.dart';

/// Milestones: streak momentum, badges, and the quiet record. The sky
/// lives on its own tab now (Allysa, 2026-07-10) — this page is what's
/// left when the celebration moves out: still no scoreboard up top, the
/// raw numbers wait at the bottom for whoever goes looking.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.store});

  final MarginaliaStore store;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int? _year; // null = lifetime, for the record section only

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Milestones')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final events = widget.store.events;
          final earned = earnedBadges(events, books: widget.store.books);
          final earnedIds = {for (final e in earned) e.badge.id};
          final years = activeYears(events);
          final selected = _year != null && years.contains(_year) ? _year : null;
          final stats = statsFor(events, year: selected);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _MomentumLine(
                current: currentStreak(events),
                longest: longestStreak(events),
                hasEverRead: activityDays(events).isNotEmpty,
              ),
              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  const Text(
                    'Badges',
                    style: TextStyle(fontFamily: 'Lora', fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${earnedIds.length} of ${allBadges().length}',
                    style: const TextStyle(fontSize: 13, color: MPalette.inkSoft),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _BadgeGrid(earnedIds: earnedIds),
              const SizedBox(height: 24),
              const Text(
                'The record',
                style: TextStyle(fontFamily: 'Lora', fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              const Text(
                'Numbers, for when you want them.',
                style: TextStyle(fontSize: 12.5, color: MPalette.inkSoft),
              ),
              const SizedBox(height: 10),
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
              const SizedBox(height: 10),
              _RecordLine(label: 'Books finished', value: '${stats.booksFinished}'),
              _RecordLine(label: 'Pages read', value: '${stats.pagesRead}'),
              _RecordLine(label: 'Quotes saved', value: '${stats.quotesSaved}'),
              _RecordLine(label: 'Reading days', value: '${stats.readingDays}'),
            ],
          );
        },
      ),
    );
  }
}

/// The streak, framed as momentum rather than a score. Streak 0 with reading
/// history never says "0" or "broken" — the sky already holds the proof.
class _MomentumLine extends StatelessWidget {
  const _MomentumLine({
    required this.current,
    required this.longest,
    required this.hasEverRead,
  });

  final int current;
  final int longest;
  final bool hasEverRead;

  @override
  Widget build(BuildContext context) {
    final String line;
    if (current > 0) {
      line = '$current-day streak${longest > current ? ' · longest $longest' : ''}';
    } else if (hasEverRead) {
      line = 'The stars keep. Pick up where you left off.';
    } else {
      line = 'Read a little today and the sky starts filling in.';
    }
    return Row(
      children: [
        Icon(
          current > 0 ? LucideIcons.flame : LucideIcons.bookOpen,
          size: 20,
          color: current > 0 ? MPalette.gold : MPalette.inkSoft,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            line,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: current > 0 ? FontWeight.w600 : FontWeight.w400,
              color: current > 0 ? MPalette.ink : MPalette.inkSoft,
            ),
          ),
        ),
      ],
    );
  }
}

class _RecordLine extends StatelessWidget {
  const _RecordLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 13.5, color: MPalette.inkSoft)),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: MPalette.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// All the badges in a few compact rows — earned ones first — instead of
/// the old one-per-line list that made the page a mile long (Allysa,
/// 2026-07-10: sort them so scrolling isn't forever, but don't hide them).
/// Tap any badge for its story.
class _BadgeGrid extends StatelessWidget {
  const _BadgeGrid({required this.earnedIds});

  final Set<String> earnedIds;

  @override
  Widget build(BuildContext context) {
    final badges = allBadges()
      ..sort((a, b) {
        final ea = earnedIds.contains(a.id) ? 0 : 1;
        final eb = earnedIds.contains(b.id) ? 0 : 1;
        return ea - eb; // earned first, registry order within each group
      });
    // Condensed pass (Allysa, 2026-07-10): tighter gutters, smaller discs,
    // and a FIXED row height — an aspect ratio would pad rows with dead
    // space on wider screens, which is exactly the air she asked to lose.
    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 5,
        crossAxisSpacing: 4,
        mainAxisExtent: 72, // disc 40 + gap + two label lines, no slack
      ),
      children: [
        for (final b in badges)
          _BadgeCell(badge: b, earned: earnedIds.contains(b.id)),
      ],
    );
  }
}

class _BadgeCell extends StatelessWidget {
  const _BadgeCell({required this.badge, required this.earned});

  final Badge badge;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    // Unlocked: warm-blue icon in a gold-ringed disc (Allysa, 2026-07-10 —
    // "a warm blue ... with maybe a gold outline"). Locked stays quiet.
    final disc = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: earned ? MPalette.accent.withValues(alpha: 0.13) : Colors.transparent,
        border: Border.all(
          color: earned ? MPalette.gold : MPalette.line,
          width: earned ? 1.6 : 1,
        ),
      ),
      child: Icon(
        badge.icon,
        size: 20,
        color: earned ? MPalette.accent : MPalette.inkSoft,
      ),
    );
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              Icon(badge.icon,
                  size: 24, color: earned ? MPalette.accent : MPalette.inkSoft),
              const SizedBox(width: 10),
              Expanded(
                child: Text(badge.name,
                    style: const TextStyle(fontFamily: 'Lora', fontSize: 19)),
              ),
            ],
          ),
          content: Text(
            '${badge.description}${earned ? '' : '\n\nStill waiting for you.'}',
            style: const TextStyle(height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
      child: Opacity(
        opacity: earned ? 1 : 0.45,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            disc,
            const SizedBox(height: 4),
            Text(
              badge.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.15,
                fontWeight: earned ? FontWeight.w600 : FontWeight.w400,
                color: earned ? MPalette.ink : MPalette.inkSoft,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
