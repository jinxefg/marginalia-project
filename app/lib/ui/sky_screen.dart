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
    // Deep space, not evening blue: near-black at the zenith falling into
    // indigo at the horizon, so every point of light earns its contrast.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF04060E), Color(0xFF0A0F28), Color(0xFF182048)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // The Milky Way — a soft diagonal river of light behind everything.
    _milkyWay(canvas, size);

    // Faint nebula glows — depth, not decoration.
    _glow(canvas, Offset(size.width * 0.20, size.height * 0.18),
        size.shortestSide * 0.55, const Color(0xFF7A85D6), 0.08);
    _glow(canvas, Offset(size.width * 0.82, size.height * 0.70),
        size.shortestSide * 0.60, const Color(0xFFEDD494), 0.05);
    _glow(canvas, Offset(size.width * 0.68, size.height * 0.32),
        size.shortestSide * 0.45, const Color(0xFF5FB8C9), 0.04);

    // Field stars: many faint pinpricks with a real magnitude spread —
    // mostly dim, a few bright — in believable stellar tints. A third of
    // them twinkle gently. Fixed seed, so an empty sky still looks like one.
    final dust = _SkyRng(stardustHash('your sky'));
    final dustPaint = Paint();
    for (var i = 0; i < 190; i++) {
      final p = Offset(size.width * dust.next(), size.height * dust.next());
      final mag = dust.next() * dust.next(); // squared → dim-heavy
      final tint = _stellarTint(dust.next());
      var alpha = 0.05 + 0.30 * mag;
      if (dust.next() < 0.33) {
        final phase = dust.next();
        final cycles = 2 + (dust.next() * 3).floor(); // whole → seamless
        alpha *= 0.70 +
            0.30 * (0.5 + 0.5 * math.sin(2 * math.pi * (t * cycles + phase)));
      }
      dustPaint.color = tint.withValues(alpha: alpha);
      canvas.drawCircle(p, 0.3 + 0.7 * mag, dustPaint);
    }

    // One meteor per loop, gone in about a second. Its window sits past the
    // reduced-motion still frame (t = 0.35), so a still sky never shows it.
    _meteor(canvas, size);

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
      // Small-biased radius: most stars are pinpoints, a few stand out —
      // that spread is what makes a sky read as real.
      final r = 0.9 + 1.8 * rng.next() * rng.next();
      final color = _stellarTint(rng.next());
      final pulsePhase = rng.next();
      final pulseCycles = 3 + (rng.next() * 3).floor(); // 3..5, whole = seamless
      final driftPhase = rng.next();
      final rx = 2.0 + 3.5 * rng.next();
      final ry = 1.5 + 3.0 * rng.next();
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
      final tw = 0.62 +
          0.38 *
              (0.5 +
                  0.5 * math.sin(2 * math.pi * (t * pulseCycles + pulsePhase)));
      final newest = i == bookIds.length - 1;
      final scale = newest ? 1.5 : 1.0;

      // Soft bloom first, so the sharp geometry sits on top of the glow.
      _glow(canvas, p, r * 6.0 * scale, color, (0.08 + 0.13 * tw) * scale);

      // Diffraction spikes as tapered needles — points, not rounded bars.
      final len = r * (3.4 + 1.9 * tw) * scale;
      final halfW = math.max(0.45, r * 0.34) * scale;
      final spikePaint = Paint()
        ..color = color.withValues(alpha: 0.55 + 0.45 * tw);
      _needle(canvas, p, len, halfW, 0, spikePaint);
      _needle(canvas, p, len, halfW, math.pi / 2, spikePaint);

      // Brighter stars (and always the newest) get the diagonal sparkle.
      if (newest || r > 2.0) {
        final dPaint = Paint()
          ..color = color.withValues(alpha: (0.30 + 0.35 * tw));
        _needle(canvas, p, len * 0.48, halfW * 0.7, math.pi / 4, dPaint);
        _needle(canvas, p, len * 0.48, halfW * 0.7, 3 * math.pi / 4, dPaint);
      }

      final core = Paint()..color = color.withValues(alpha: 0.85 + 0.15 * tw);
      canvas.drawCircle(p, r * (0.55 + 0.25 * tw) * scale, core);
      // A white-hot pinpoint at the very middle sells the "real star" look.
      core.color = Colors.white.withValues(alpha: 0.65 + 0.35 * tw);
      canvas.drawCircle(p, r * 0.28 * scale, core);
    }
  }

  /// Believable stellar temperatures: blue-white, white, warm white, gold.
  Color _stellarTint(double roll) {
    if (roll < 0.25) return const Color(0xFFBFD3FF);
    if (roll < 0.62) return Colors.white;
    if (roll < 0.82) return const Color(0xFFFFF1DC);
    return const Color(0xFFEDD494);
  }

  /// A spike as a long thin diamond — tapers to a sharp point at both ends.
  void _needle(Canvas canvas, Offset p, double len, double halfW, double angle,
      Paint paint) {
    final ca = math.cos(angle);
    final sa = math.sin(angle);
    Offset at(double x, double y) =>
        Offset(p.dx + x * ca - y * sa, p.dy + x * sa + y * ca);
    final path = Path()
      ..moveTo(at(0, -len).dx, at(0, -len).dy)
      ..lineTo(at(halfW, 0).dx, at(halfW, 0).dy)
      ..lineTo(at(0, len).dx, at(0, len).dy)
      ..lineTo(at(-halfW, 0).dx, at(-halfW, 0).dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  /// A broad, faint band of light across the sky: two nested soft-edged
  /// ribbons plus its own dense micro-dust, all in band-local coordinates.
  void _milkyWay(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final len = (size.width + size.height) * 1.2;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.55);

    void ribbon(double halfH, double alpha) {
      final band = Rect.fromCenter(
          center: Offset.zero, width: len, height: halfH * 2);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0x00C9D4FF),
              const Color(0xFFC9D4FF).withValues(alpha: alpha),
              const Color(0x00C9D4FF),
            ],
          ).createShader(band),
      );
    }

    ribbon(size.shortestSide * 0.26, 0.055);
    ribbon(size.shortestSide * 0.11, 0.045);

    // Dust concentrated along the river — the grain that makes it read as
    // countless unresolved stars rather than a painted stripe.
    final rng = _SkyRng(stardustHash('milky way'));
    final paint = Paint();
    final sigma = size.shortestSide * 0.10;
    for (var i = 0; i < 130; i++) {
      final x = (rng.next() - 0.5) * len;
      // Sum of three uniforms ≈ gaussian across the band.
      final y = (rng.next() + rng.next() + rng.next() - 1.5) * sigma * 2;
      final mag = rng.next() * rng.next();
      paint.color = _stellarTint(rng.next())
          .withValues(alpha: 0.04 + 0.22 * mag);
      canvas.drawCircle(Offset(x, y), 0.3 + 0.6 * mag, paint);
    }
    canvas.restore();
  }

  /// A single shooting star per loop, on a seeded track. Sine fade in/out.
  void _meteor(Canvas canvas, Size size) {
    final rng = _SkyRng(stardustHash('meteor'));
    final start = Offset(
      size.width * (0.10 + 0.45 * rng.next()),
      size.height * (0.08 + 0.20 * rng.next()),
    );
    final windowStart = 0.52 + 0.30 * rng.next();
    const windowLen = 0.045;
    final mt = (t - windowStart) / windowLen;
    if (mt <= 0 || mt >= 1) return;

    final travel = Offset(size.width * 0.26, size.height * 0.18);
    final head = start + travel * mt;
    final tail = head - travel * 0.16;
    final fade = math.sin(math.pi * mt);
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.55 * fade),
          ],
        ).createShader(Rect.fromPoints(tail, head)),
    );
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
