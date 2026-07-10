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
              _SkyPanel(stars: stars),
              const SizedBox(height: 14),
              _MomentumLine(
                current: currentStreak(events),
                longest: longestStreak(events),
                hasEverRead: activityDays(events).isNotEmpty,
              ),
              const SizedBox(height: 24),
              const Text(
                'Badges',
                style: TextStyle(fontFamily: 'Lora', fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              for (final badge in allBadges())
                _BadgeTile(badge: badge, earned: earnedIds.contains(badge.id)),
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
class _SkyPanel extends StatelessWidget {
  const _SkyPanel({required this.stars});

  final List<({String bookId, DateTime at})> stars;

  @override
  Widget build(BuildContext context) {
    final n = stars.length;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 190,
        child: CustomPaint(
          painter: _SkyPainter(bookIds: [for (final s in stars) s.bookId]),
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
  const _SkyPainter({required this.bookIds});

  final List<String> bookIds;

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
    // hers, identically, on every device.
    final starPaint = Paint();
    for (var i = 0; i < bookIds.length; i++) {
      final rng = _SkyRng(stardustHash(bookIds[i]));
      final p = Offset(
        size.width * (0.05 + 0.90 * rng.next()),
        size.height * (0.06 + 0.72 * rng.next()),
      );
      final r = 1.3 + 1.5 * rng.next();
      final gold = rng.next() < 0.3;
      starPaint.color = gold ? const Color(0xFFEDD494) : Colors.white;
      canvas.drawCircle(p, r, starPaint);
      // Soft halo so stars read at a glance, not as specks.
      starPaint.color = starPaint.color.withValues(alpha: 0.22);
      canvas.drawCircle(p, r * 2.6, starPaint);

      // The newest star gets the four-point sparkle — tonight's addition.
      if (i == bookIds.length - 1) {
        final len = r * 4.5;
        final sparkle = Paint()
          ..color = Colors.white.withValues(alpha: 0.9)
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(p - Offset(0, len), p + Offset(0, len), sparkle);
        canvas.drawLine(p - Offset(len, 0), p + Offset(len, 0), sparkle);
      }
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.bookIds.length != bookIds.length;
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

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, required this.earned});

  final Badge badge;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    // Unlocked: warm-blue icon in a gold-ringed disc (Allysa, 2026-07-10 —
    // "a warm blue ... with maybe a gold outline"). Locked stays quiet.
    final disc = Container(
      width: 42,
      height: 42,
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
        size: 22,
        color: earned ? MPalette.accent : MPalette.inkSoft,
      ),
    );
    return Opacity(
      opacity: earned ? 1 : 0.5,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: disc,
        title: Text(badge.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(badge.description),
        trailing: earned
            ? const Icon(LucideIcons.circleCheck, color: MPalette.goldDeep, size: 20)
            : const Icon(LucideIcons.lock, color: MPalette.inkSoft, size: 18),
      ),
    );
  }
}
