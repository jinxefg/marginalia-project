import 'dart:math' as math;

import 'package:flutter/material.dart' hide Badge;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../stats/badges.dart';
import '../stats/stats.dart';
import '../store/store.dart';
import '../theme.dart';
import 'stardust.dart';

/// The old layout led with big month/year totals — a scoreboard you could
/// feel behind on (Allysa's veto, 2026-07-10). This one leads with the sky:
/// every finished book is a star, the sky only ever grows, and the raw
/// numbers wait quietly at the bottom for whoever goes looking.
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
      appBar: AppBar(title: const Text('Your sky')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final events = widget.store.events;
          final stars = skyStars(events);
          final earned = earnedBadges(events, books: widget.store.books);
          final earnedIds = {for (final e in earned) e.badge.id};
          final years = activeYears(events);
          final selected = _year != null && years.contains(_year) ? _year : null;
          final stats = statsFor(events, year: selected);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              SkyPanel(stars: stars),
              const SizedBox(height: 14),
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

/// The night-sky hero: one star per finished book, positions seeded from
/// the book id so the sky is the same on every device and never reshuffles.
/// The stars breathe — a slow, seeded twinkle — but they never move:
/// motion in place reads as starlight, motion across the sky reads as
/// fireflies (Allysa's veto, 2026-07-10).
class SkyPanel extends StatefulWidget {
  const SkyPanel({super.key, required this.stars});

  final List<({String bookId, DateTime at})> stars;

  /// Tests set this: a repeating animation makes pumpAndSettle wait
  /// forever. The still frame is also what reduced-motion users get.
  static bool debugDisableAnimation = false;

  @override
  State<SkyPanel> createState() => _SkyPanelState();
}

class _SkyPanelState extends State<SkyPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _twinkle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );

  @override
  void dispose() {
    _twinkle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = SkyPanel.debugDisableAnimation ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (still) {
      _twinkle.stop();
    } else if (!_twinkle.isAnimating) {
      _twinkle.repeat();
    }
    final n = widget.stars.length;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 190,
        child: AnimatedBuilder(
          animation: _twinkle,
          builder: (context, child) => CustomPaint(
            painter: _SkyPainter(
              bookIds: [for (final s in widget.stars) s.bookId],
              t: still ? 0.35 : _twinkle.value,
            ),
            child: child,
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n == 0 ? 'Your sky' : '$n star${n == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontFamily: 'Lora',
                      fontSize: 26,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      shadows: [Shadow(color: Color(0x66000000), blurRadius: 8)],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    n == 0
                        ? 'Waiting for its first star — finish a book to place it.'
                        : 'Every book you finish adds a star. It never resets.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xE6FFFFFF),
                      shadows: [Shadow(color: Color(0x66000000), blurRadius: 8)],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter({required this.bookIds, required this.t});

  final List<String> bookIds;

  /// Twinkle phase, 0..1 over one animation loop.
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1B2140), Color(0xFF3A4778)],
        ).createShader(rect),
    );

    // A faint fixed backdrop of dust so an empty sky still looks like one.
    final dust = _SkyRng(stardustHash('your sky'));
    final dustPaint = Paint();
    for (var i = 0; i < 40; i++) {
      final p = Offset(size.width * dust.next(), size.height * dust.next());
      dustPaint.color = Colors.white.withValues(alpha: 0.06 + 0.10 * dust.next());
      canvas.drawCircle(p, 0.5 + 0.7 * dust.next(), dustPaint);
    }

    // One star per finished book. Deterministic per book id: her sky is
    // hers, identically, on every device. Positions are fixed; only the
    // light breathes. Each star gets its own phase and tempo (1–2 cycles
    // per loop, integer so the loop seam is invisible).
    for (var i = 0; i < bookIds.length; i++) {
      final rng = _SkyRng(stardustHash(bookIds[i]));
      final p = Offset(
        size.width * (0.05 + 0.90 * rng.next()),
        size.height * (0.06 + 0.72 * rng.next()),
      );
      final r = 1.5 + 1.6 * rng.next();
      final gold = rng.next() < 0.3;
      final phase = rng.next();
      final cycles = 1 + (rng.next() * 2).floor(); // 1 or 2, whole = seamless
      final tw = 0.62 +
          0.38 * (0.5 + 0.5 * math.sin(2 * math.pi * (t * cycles + phase)));
      final color = gold ? const Color(0xFFEDD494) : Colors.white;

      // Four-point spikes make it a star, not a firefly.
      final len = r * (2.4 + 1.4 * tw);
      final spikes = Paint()
        ..color = color.withValues(alpha: 0.55 + 0.45 * tw)
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p - Offset(0, len), p + Offset(0, len), spikes);
      canvas.drawLine(p - Offset(len, 0), p + Offset(len, 0), spikes);

      final core = Paint()..color = color.withValues(alpha: 0.75 + 0.25 * tw);
      canvas.drawCircle(p, r * (0.75 + 0.25 * tw), core);
      // Soft halo so stars read at a glance, not as specks.
      core.color = color.withValues(alpha: 0.10 + 0.16 * tw);
      canvas.drawCircle(p, r * 2.8, core);

      // The newest star shines brightest — longer diagonal sparkle too.
      if (i == bookIds.length - 1) {
        final dl = len * 0.5;
        canvas.drawLine(
            p - Offset(dl, dl), p + Offset(dl, dl), spikes..strokeWidth = 0.8);
        canvas.drawLine(p - Offset(-dl, dl), p + Offset(-dl, -dl), spikes);
      }
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.bookIds.length != bookIds.length || old.t != t;
}

/// xorshift32, same family as the stardust tiles — stable everywhere.
class _SkyRng {
  _SkyRng(int seed) : _s = seed == 0 ? 0x9E3779B9 : seed;
  int _s;
  double next() {
    var x = _s;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    _s = x;
    return x / 0xFFFFFFFF;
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
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 6,
      childAspectRatio: 0.72,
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
      width: 46,
      height: 46,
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
        size: 23,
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
            const SizedBox(height: 5),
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
