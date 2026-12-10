import 'dart:math' as math;

import 'package:flutter/material.dart' hide Badge;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../stats/badges.dart';
import '../stats/goal.dart';
import '../stats/stats.dart';
import '../store/store.dart';
import '../theme.dart';
import 'recap_screen.dart';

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
              const SizedBox(height: 16),
              _RecapEntry(store: widget.store),
              const SizedBox(height: 24),
              _GoalSection(store: widget.store),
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

/// Entry to the Year in Review — a small gilded banner on its own patch of
/// night sky. Taps through to the shareable recap card (stats/recap.dart).
class _RecapEntry extends StatelessWidget {
  const _RecapEntry({required this.store});

  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RecapScreen(store: store),
        ),
      ),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF171046), Color(0xFF3B2F72)],
          ),
          border: Border.all(color: MPalette.gold.withValues(alpha: 0.5)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              const Icon(LucideIcons.sparkles, size: 20, color: MPalette.gold),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Year in the stars',
                      style: TextStyle(
                        fontFamily: 'Lora',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'Your reading year, gathered into one card to share.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight,
                  size: 16, color: Colors.white.withValues(alpha: 0.7)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The yearly reading goal: a gold progress ring for the current year,
/// or a quiet invitation to set one. The goal itself is derived from
/// `goalSet` events (see stats/goal.dart), so it syncs like everything else.
class _GoalSection extends StatelessWidget {
  const _GoalSection({required this.store});

  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    final year = DateTime.now().year;
    final goal = goalFor(store.events, year);

    if (goal == null) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _GoalSheet.show(context, store: store, year: year),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MPalette.line),
          ),
          child: const Row(
            children: [
              Icon(LucideIcons.orbit, size: 20, color: MPalette.inkSoft),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Set a reading goal for the year — books or pages, your call.',
                  style: TextStyle(fontSize: 13.5, color: MPalette.inkSoft),
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 16, color: MPalette.inkSoft),
            ],
          ),
        ),
      );
    }

    final progress = goalProgress(store.events, goal);
    final unitLabel = goal.unit == GoalUnit.books ? 'books' : 'pages';
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'The goal',
              style: const TextStyle(
                  fontFamily: 'Lora', fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 8),
            Text(
              '$year',
              style: const TextStyle(fontSize: 13, color: MPalette.inkSoft),
            ),
            const Spacer(),
            TextButton(
              onPressed: () =>
                  _GoalSheet.show(context, store: store, year: year, existing: goal),
              child: const Text('Edit'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () =>
              _GoalSheet.show(context, store: store, year: year, existing: goal),
          child: CustomPaint(
            painter: _GoalRingPainter(
              fraction: (progress / goal.target).clamp(0.0, 1.0),
            ),
            child: SizedBox(
              width: 168,
              height: 168,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$progress',
                    style: const TextStyle(
                      fontFamily: 'Lora',
                      fontSize: 38,
                      fontWeight: FontWeight.w600,
                      color: MPalette.ink,
                      height: 1.05,
                    ),
                  ),
                  Text(
                    'of ${goal.target} $unitLabel',
                    style: const TextStyle(fontSize: 12.5, color: MPalette.inkSoft),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          goalStatusLine(goal, progress),
          style: const TextStyle(fontSize: 12.5, color: MPalette.inkSoft),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// Gold arc from twelve o'clock, a four-point star riding its leading tip.
/// At the mark the ring closes and earns a soft glow — quiet, not confetti.
class _GoalRingPainter extends CustomPainter {
  const _GoalRingPainter({required this.fraction});

  final double fraction; // 0..1, already clamped

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 12;
    const stroke = 9.0;

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = MPalette.line.withValues(alpha: 0.55);
    canvas.drawCircle(center, radius, track);

    if (fraction <= 0) return;

    final sweep = fraction * 2 * math.pi;
    const startAngle = -math.pi / 2;
    final done = fraction >= 1;

    if (done) {
      // The met ring breathes a little light.
      final glow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 7
        ..color = MPalette.gold.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawCircle(center, radius, glow);
    }

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = MPalette.gold;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweep,
      false,
      arc,
    );

    // Star at the arc's leading tip (rests at twelve o'clock once met).
    final tipAngle = done ? startAngle : startAngle + sweep;
    final tip = center +
        Offset(math.cos(tipAngle), math.sin(tipAngle)) * radius;
    final star = Path();
    const outer = 8.0, inner = 3.0;
    for (var i = 0; i < 8; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / 4;
      final p = tip + Offset(math.cos(a), math.sin(a)) * r;
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    canvas.drawPath(star, Paint()..color = MPalette.goldDeep);
    canvas.drawCircle(tip, 2.2, Paint()..color = const Color(0xFFFDF6E3));
  }

  @override
  bool shouldRepaint(_GoalRingPainter old) => old.fraction != fraction;
}

/// Set / edit / remove the goal. One sheet for all three.
class _GoalSheet extends StatefulWidget {
  const _GoalSheet({required this.store, required this.year, this.existing});

  final MarginaliaStore store;
  final int year;
  final ReadingGoal? existing;

  static Future<void> show(
    BuildContext context, {
    required MarginaliaStore store,
    required int year,
    ReadingGoal? existing,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          _GoalSheet(store: store, year: year, existing: existing),
    );
  }

  @override
  State<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<_GoalSheet> {
  late GoalUnit _unit = widget.existing?.unit ?? GoalUnit.books;
  late final TextEditingController _target = TextEditingController(
    text: widget.existing == null ? '' : '${widget.existing!.target}',
  );

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final target = int.tryParse(_target.text.trim()) ?? 0;
    if (target <= 0) return;
    await widget.store.setGoal(widget.year, unit: _unit, target: target);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Reading goal · ${widget.year}',
            style: const TextStyle(
                fontFamily: 'Lora', fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          SegmentedButton<GoalUnit>(
            segments: const [
              ButtonSegment(value: GoalUnit.books, label: Text('Books')),
              ButtonSegment(value: GoalUnit.pages, label: Text('Pages')),
            ],
            selected: {_unit},
            onSelectionChanged: (s) => setState(() => _unit = s.first),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _target,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText:
                  _unit == GoalUnit.books ? 'Books this year' : 'Pages this year',
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (widget.existing != null)
                TextButton(
                  onPressed: () async {
                    await widget.store.clearGoal(widget.year);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Remove goal'),
                ),
              const Spacer(),
              FilledButton(
                onPressed: _save,
                child: const Text('Save'),
              ),
            ],
          ),
        ],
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
