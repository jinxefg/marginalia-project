import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../stats/stats.dart';
import '../store/store.dart';
import 'stardust.dart';

/// The sky, promoted to its own tab (Allysa, 2026-07-10: "its own tab with
/// the counter in the middle of the page and animated motion and pulsing of
/// refined stars around that page"). One star per finished book, scattered
/// over the whole page around a centered count. Stars breathe (pulse) and
/// drift on tiny seeded ellipses — motion in place, refined, never a swarm.
class SkyScreen extends StatefulWidget {
  const SkyScreen({super.key, required this.store});

  final MarginaliaStore store;

  /// Tests set this: a repeating animation makes pumpAndSettle wait
  /// forever. The still frame is also what reduced-motion users get.
  static bool debugDisableAnimation = false;

  @override
  State<SkyScreen> createState() => _SkyScreenState();
}

class _SkyScreenState extends State<SkyScreen>
    with SingleTickerProviderStateMixin {
  // One long loop; every star's pulse and drift completes a whole number
  // of cycles inside it, so the seam at t=1→0 is invisible.
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = SkyScreen.debugDisableAnimation ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (still) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
    return Scaffold(
      backgroundColor: const Color(0xFF10142E),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final stars = skyStars(widget.store.events);
          final n = stars.length;
          return Stack(
            fit: StackFit.expand,
            children: [
              AnimatedBuilder(
                animation: _loop,
                builder: (context, _) => CustomPaint(
                  painter: _SkyFieldPainter(
                    bookIds: [for (final s in stars) s.bookId],
                    t: still ? 0.35 : _loop.value,
                  ),
                ),
              ),
              // The counter, dead center — the page is the celebration.
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$n',
                      style: const TextStyle(
                        fontFamily: 'Lora',
                        fontSize: 72,
                        fontWeight: FontWeight.w600,
                        height: 1.0,
                        color: Color(0xFFF5F2E6),
                        shadows: [
                          Shadow(color: Color(0x66EDD494), blurRadius: 28),
                          Shadow(color: Color(0x338A94E0), blurRadius: 48),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      n == 1 ? 'book read' : 'books read',
                      style: const TextStyle(
                        fontSize: 13,
                        letterSpacing: 3.5,
                        color: Color(0xCCE8EAF8),
                      ),
                    ),
                  ],
                ),
              ),
              // A quiet line at the bottom; the empty sky explains itself.
              Align(
                alignment: Alignment.bottomCenter,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 18, left: 24, right: 24),
                    child: Text(
                      n == 0
                          ? 'Finish a book and its star appears here.'
                          : 'Every finished book is a star. The sky never resets.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0x99C9CEEF),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SkyFieldPainter extends CustomPainter {
  const _SkyFieldPainter({required this.bookIds, required this.t});

  final List<String> bookIds;

  /// Animation phase, 0..1 over one loop.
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
          colors: [Color(0xFF0E1228), Color(0xFF1B2140), Color(0xFF2E3A6E)],
        ).createShader(rect),
    );

    // Two faint nebula glows — depth, not decoration.
    _glow(canvas, Offset(size.width * 0.22, size.height * 0.20),
        size.shortestSide * 0.55, const Color(0xFF7A85D6), 0.10);
    _glow(canvas, Offset(size.width * 0.80, size.height * 0.68),
        size.shortestSide * 0.60, const Color(0xFFEDD494), 0.06);

    // Fixed dust so an empty sky still looks like one.
    final dust = _SkyRng(stardustHash('your sky'));
    final dustPaint = Paint();
    for (var i = 0; i < 70; i++) {
      final p = Offset(size.width * dust.next(), size.height * dust.next());
      dustPaint.color =
          Colors.white.withValues(alpha: 0.05 + 0.09 * dust.next());
      canvas.drawCircle(p, 0.4 + 0.7 * dust.next(), dustPaint);
    }

    // The counter owns the middle; stars that would land under it are
    // pushed radially out to a ring so the number always reads clean.
    final center = Offset(size.width / 2, size.height / 2);
    final exclusion = math.min(130.0, size.shortestSide * 0.30);

    for (var i = 0; i < bookIds.length; i++) {
      final rng = _SkyRng(stardustHash(bookIds[i]));
      var base = Offset(
        size.width * (0.05 + 0.90 * rng.next()),
        size.height * (0.05 + 0.86 * rng.next()),
      );
      final r = 1.6 + 1.8 * rng.next();
      final gold = rng.next() < 0.3;
      final pulsePhase = rng.next();
      final pulseCycles = 3 + (rng.next() * 3).floor(); // 3..5, whole = seamless
      final driftPhase = rng.next();
      final rx = 3.0 + 5.0 * rng.next();
      final ry = 2.0 + 4.0 * rng.next();
      final clockwise = rng.next() < 0.5 ? 1.0 : -1.0;

      final fromCenter = base - center;
      final d = fromCenter.distance;
      if (d < exclusion) {
        // Deterministic push-out: keep the star's bearing, spread the ring.
        final dir = d < 1
            ? Offset(math.cos(2 * math.pi * rng.next()),
                math.sin(2 * math.pi * rng.next()))
            : fromCenter / d;
        base = center + dir * (exclusion + 18 + (d / exclusion) * 46);
      }

      final a = 2 * math.pi * (t + driftPhase);
      final p = base +
          Offset(rx * math.cos(a * clockwise), ry * math.sin(a * clockwise));
      final tw = 0.60 +
          0.40 *
              (0.5 +
                  0.5 * math.sin(2 * math.pi * (t * pulseCycles + pulsePhase)));
      final color = gold ? const Color(0xFFEDD494) : Colors.white;

      // Four-point spikes: a refined star, not a speck or a firefly.
      final len = r * (2.4 + 1.5 * tw);
      final spikes = Paint()
        ..color = color.withValues(alpha: 0.50 + 0.50 * tw)
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p - Offset(0, len), p + Offset(0, len), spikes);
      canvas.drawLine(p - Offset(len, 0), p + Offset(len, 0), spikes);

      final core = Paint()..color = color.withValues(alpha: 0.70 + 0.30 * tw);
      canvas.drawCircle(p, r * (0.72 + 0.28 * tw), core);
      core.color = color.withValues(alpha: 0.08 + 0.16 * tw);
      canvas.drawCircle(p, r * 3.0, core);

      // The newest star shines brightest — diagonal sparkle too.
      if (i == bookIds.length - 1) {
        final dl = len * 0.55;
        canvas.drawLine(p - Offset(dl, dl), p + Offset(dl, dl),
            spikes..strokeWidth = 0.8);
        canvas.drawLine(p - Offset(-dl, dl), p + Offset(-dl, -dl), spikes);
      }
    }
  }

  void _glow(Canvas canvas, Offset c, double radius, Color color, double alpha) {
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..shader = RadialGradient(colors: [
          color.withValues(alpha: alpha),
          color.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: c, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_SkyFieldPainter old) =>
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
