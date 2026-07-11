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
///
/// Build 12 (Allysa, 2026-07-11: "more depth and deeper galaxy colors...
/// the stars just don't feel right with how they look, how grouped they
/// are"): the background became its own static layer — deep violet space,
/// cloud-built nebulae, a Milky Way with a warm core and dark dust lanes,
/// a vignette for depth — and book stars are placed with breathing room
/// (best-candidate spacing) and drawn in tiers: most are soft points of
/// light, only the brighter ones earn diffraction rays, and every ray fades
/// to nothing along its length instead of ending in a hard edge.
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

  final _placement = _PlacementCache();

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
      backgroundColor: const Color(0xFF020207),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final stars = skyStars(widget.store.events);
          final n = stars.length;
          return Stack(
            fit: StackFit.expand,
            children: [
              // The deep sky never changes frame to frame — paint it once
              // and let the boundary keep it out of the animation's budget.
              const RepaintBoundary(
                child: CustomPaint(painter: _SkyBackgroundPainter()),
              ),
              AnimatedBuilder(
                animation: _loop,
                builder: (context, _) => CustomPaint(
                  painter: _SkyFieldPainter(
                    bookIds: [for (final s in stars) s.bookId],
                    t: still ? 0.35 : _loop.value,
                    placement: _placement,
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

/// Where every book-star sits: deterministic, but with breathing room.
///
/// Each star draws up to nine candidate spots from its own seeded stream and
/// takes the first one far enough from every star already placed (falling
/// back to the most isolated candidate) — so stars never pile into the
/// accidental clumps uniform placement produces, and the whole field keeps
/// clear of the centered counter. Star i depends only on its own seed and on
/// stars 0..i-1, so existing stars NEVER move as the sky grows — the "sky
/// only resets never" promise holds position for position.
List<Offset> skyStarBasePositions(List<String> bookIds, Size size) {
  final center = Offset(size.width / 2, size.height / 2);
  final exclusion = math.min(130.0, size.shortestSide * 0.30) + 14;
  final usable = size.width * 0.90 * size.height * 0.84;

  final placed = <Offset>[];
  for (final id in bookIds) {
    // The spacing target depends only on how full the sky already is —
    // never on the total count — or adding book n+1 would retroactively
    // change where books 0..n chose to sit.
    final target =
        (math.sqrt(usable / (placed.length + 1)) * 0.60).clamp(26.0, 64.0);
    final rng = _SkyRng(stardustHash('place:$id'));
    Offset? best;
    var bestScore = -1.0;
    for (var attempt = 0; attempt < 9; attempt++) {
      final c = Offset(
        size.width * (0.05 + 0.90 * rng.next()),
        size.height * (0.05 + 0.84 * rng.next()),
      );
      if ((c - center).distance < exclusion) continue; // the counter's room
      var score = double.maxFinite;
      for (final q in placed) {
        final d = (c - q).distance;
        if (d < score) score = d;
      }
      if (score >= target) {
        best = c;
        break;
      }
      if (score > bestScore) {
        best = c;
        bestScore = score;
      }
    }
    if (best == null) {
      // Every draw landed under the counter — step out to the ring instead.
      final a = 2 * math.pi * rng.next();
      best = center +
          Offset(math.cos(a), math.sin(a)) * (exclusion + 18 + 42 * rng.next());
    }
    placed.add(best);
  }
  return placed;
}

/// Placement is O(n²) in the worst case; the loop repaints 60×/s. Cache the
/// solved layout and only re-solve when the canvas or the library changes.
class _PlacementCache {
  Size size = Size.zero;
  int count = -1;
  String lastId = '';
  List<Offset> positions = const [];

  List<Offset> resolve(List<String> bookIds, Size canvas) {
    final last = bookIds.isEmpty ? '' : bookIds.last;
    if (canvas != size || bookIds.length != count || last != lastId) {
      positions = skyStarBasePositions(bookIds, canvas);
      size = canvas;
      count = bookIds.length;
      lastId = last;
    }
    return positions;
  }
}

/// Believable stellar temperatures: blue-white, white, warm white, gold.
Color _stellarTint(double roll) {
  if (roll < 0.25) return const Color(0xFFBFD3FF);
  if (roll < 0.62) return Colors.white;
  if (roll < 0.82) return const Color(0xFFFFF1DC);
  return const Color(0xFFEDD494);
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

/// Everything that holds still: the deep gradient, nebulae, the Milky Way
/// with its dust lanes, two depth layers of field stars, and the vignette.
/// Painted once behind a RepaintBoundary; the animation never touches it.
class _SkyBackgroundPainter extends CustomPainter {
  const _SkyBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // Deeper than night: near-black zenith falling through violet-indigo
    // into a rich galaxy violet at the horizon.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF020207),
            Color(0xFF090724),
            Color(0xFF150E3E),
            Color(0xFF241A55),
          ],
          stops: [0.0, 0.42, 0.74, 1.0],
        ).createShader(rect),
    );

    // Nebula complexes — clouds built from seeded overlapping glows, in
    // actual galaxy colors: violet, magenta-rose, teal, and one warm ember.
    _nebula(canvas, Offset(size.width * 0.18, size.height * 0.16),
        size.shortestSide * 0.34, const Color(0xFF7A63E0), 'neb violet');
    _nebula(canvas, Offset(size.width * 0.85, size.height * 0.62),
        size.shortestSide * 0.38, const Color(0xFFC25AA8), 'neb rose');
    _nebula(canvas, Offset(size.width * 0.66, size.height * 0.28),
        size.shortestSide * 0.30, const Color(0xFF37A8C4), 'neb teal');
    _nebula(canvas, Offset(size.width * 0.28, size.height * 0.86),
        size.shortestSide * 0.30, const Color(0xFFD9A96A), 'neb ember');

    _milkyWay(canvas, size);

    // Two depth layers of fixed stars: a far field of barely-there points
    // and a nearer one with some presence. (The twinkling third lives in
    // the animated painter.) Fixed seeds — an empty sky still looks like one.
    _dustLayer(canvas, size, seed: 'field far', count: 240, rMin: 0.2,
        rSpan: 0.55, aMin: 0.05, aSpan: 0.20);
    _dustLayer(canvas, size, seed: 'field near', count: 110, rMin: 0.5,
        rSpan: 0.85, aMin: 0.10, aSpan: 0.30);

    // Vignette: the corners fall away, the middle comes forward.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          radius: 1.05,
          colors: [
            const Color(0x00000000),
            const Color(0x00000000),
            Colors.black.withValues(alpha: 0.32),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
  }

  void _dustLayer(Canvas canvas, Size size,
      {required String seed,
      required int count,
      required double rMin,
      required double rSpan,
      required double aMin,
      required double aSpan}) {
    final rng = _SkyRng(stardustHash(seed));
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final p = Offset(size.width * rng.next(), size.height * rng.next());
      final mag = rng.next() * rng.next(); // squared → dim-heavy
      paint.color =
          _stellarTint(rng.next()).withValues(alpha: aMin + aSpan * mag);
      canvas.drawCircle(p, rMin + rSpan * mag, paint);
    }
  }

  /// A cloud, not a circle: several seeded, offset, differently-sized glows
  /// of one color piled up until the edge stops being readable as geometry.
  void _nebula(
      Canvas canvas, Offset center, double radius, Color color, String seed) {
    final rng = _SkyRng(stardustHash(seed));
    for (var i = 0; i < 6; i++) {
      final c = center +
          Offset((rng.next() - 0.5) * radius * 0.9,
              (rng.next() - 0.5) * radius * 0.9);
      final r = radius * (0.35 + 0.45 * rng.next());
      _glow(canvas, c, r, color, 0.05 + 0.05 * rng.next());
    }
  }

  /// The band: nested soft ribbons of light with a warm glowing core, cut
  /// by dark dust lanes (the occlusion is what sells it as a real galaxy),
  /// and grained with its own dense micro-dust.
  void _milkyWay(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final len = (size.width + size.height) * 1.2;
    final s = size.shortestSide;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.55);

    void ribbon(double centerY, double halfH, Color color, double alpha) {
      final band = Rect.fromCenter(
          center: Offset(0, centerY), width: len, height: halfH * 2);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0),
              color.withValues(alpha: alpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(band),
      );
    }

    ribbon(0, s * 0.30, const Color(0xFFC9D4FF), 0.07);
    ribbon(0, s * 0.13, const Color(0xFFD9DEFF), 0.06);
    // The galactic core: a warm heart where the band is brightest.
    _glow(canvas, Offset(-s * 0.05, 0), s * 0.42, const Color(0xFFE8C98F), 0.11);
    // Dust lanes: cold dark rivers crossing the light — a suggestion of
    // occlusion, not a shadow bar (0.5 alpha read as a painted stripe).
    ribbon(-s * 0.02, s * 0.035, const Color(0xFF05030C), 0.20);
    ribbon(s * 0.055, s * 0.020, const Color(0xFF05030C), 0.14);

    // Grain concentrated along the river — countless unresolved stars.
    final rng = _SkyRng(stardustHash('milky way'));
    final paint = Paint();
    final sigma = s * 0.10;
    for (var i = 0; i < 170; i++) {
      final x = (rng.next() - 0.5) * len;
      // Sum of three uniforms ≈ gaussian across the band.
      final y = (rng.next() + rng.next() + rng.next() - 1.5) * sigma * 2;
      final mag = rng.next() * rng.next();
      paint.color =
          _stellarTint(rng.next()).withValues(alpha: 0.04 + 0.22 * mag);
      canvas.drawCircle(Offset(x, y), 0.3 + 0.6 * mag, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SkyBackgroundPainter old) => false;
}

/// Everything that moves: twinkling field stars, the meteor, and one star
/// per finished book — placed with breathing room, drawn in tiers.
class _SkyFieldPainter extends CustomPainter {
  const _SkyFieldPainter(
      {required this.bookIds, required this.t, required this.placement});

  final List<String> bookIds;

  /// Animation phase, 0..1 over one loop.
  final double t;

  final _PlacementCache placement;

  @override
  void paint(Canvas canvas, Size size) {
    // The twinkling minority of the field (the rest is static, painted once
    // in the background layer).
    final dust = _SkyRng(stardustHash('field twinkle'));
    final dustPaint = Paint();
    for (var i = 0; i < 85; i++) {
      final p = Offset(size.width * dust.next(), size.height * dust.next());
      final mag = dust.next() * dust.next();
      final tint = _stellarTint(dust.next());
      final phase = dust.next();
      final cycles = 2 + (dust.next() * 3).floor(); // whole → seamless
      final tw = 0.55 +
          0.45 * (0.5 + 0.5 * math.sin(2 * math.pi * (t * cycles + phase)));
      dustPaint.color = tint.withValues(alpha: (0.08 + 0.30 * mag) * tw);
      canvas.drawCircle(p, 0.35 + 0.75 * mag, dustPaint);
    }

    // One meteor per loop, gone in about a second. Its window sits past the
    // reduced-motion still frame (t = 0.35), so a still sky never shows it.
    _meteor(canvas, size);

    final positions = placement.resolve(bookIds, size);

    for (var i = 0; i < bookIds.length; i++) {
      final rng = _SkyRng(stardustHash(bookIds[i]));
      // Small-biased radius: most stars are pinpoints, a few stand out —
      // that spread is what makes a sky read as real. The bright end runs
      // higher than build 11 so the sky keeps a few anchor stars.
      final r = 1.0 + 2.3 * rng.next() * rng.next();
      final color = _stellarTint(rng.next());
      final pulsePhase = rng.next();
      final pulseCycles = 3 + (rng.next() * 3).floor(); // 3..5, whole = seamless
      final driftPhase = rng.next();
      // Drift stays well under the placement spacing, so breathing room
      // survives the motion.
      final rx = 1.4 + 2.2 * rng.next();
      final ry = 1.1 + 1.8 * rng.next();
      final clockwise = rng.next() < 0.5 ? 1.0 : -1.0;

      final a = 2 * math.pi * (t + driftPhase);
      final p = positions[i] +
          Offset(rx * math.cos(a * clockwise), ry * math.sin(a * clockwise));
      final tw = 0.62 +
          0.38 *
              (0.5 +
                  0.5 * math.sin(2 * math.pi * (t * pulseCycles + pulsePhase)));
      final newest = i == bookIds.length - 1;
      final scale = newest ? 1.5 : 1.0;

      // Soft bloom first, so the sharp geometry sits on top of the glow.
      _glow(canvas, p, r * 7.5 * scale, color, (0.12 + 0.16 * tw) * scale);

      // Tiered light: every book-star gets rays (against the deep galaxy a
      // bare point vanishes — build 12's first cut proved it); dim ones get
      // short quiet rays, and only the brightest earn the diagonals.
      final minor = !newest && r < 1.4;
      final diagonals = newest || r >= 2.1;
      final len = r * (4.2 + 2.3 * tw) * (minor ? 0.72 : 1.0) * scale;
      final halfW = math.max(0.40, r * 0.27) * scale;
      final rayPaint =
          _rayPaint(p, len, color, (0.62 + 0.38 * tw) * (minor ? 0.75 : 1.0));
      _needle(canvas, p, len, halfW, 0, rayPaint);
      _needle(canvas, p, len, halfW, math.pi / 2, rayPaint);
      if (diagonals) {
        final dLen = len * 0.55;
        final dPaint = _rayPaint(p, dLen, color, 0.34 + 0.30 * tw);
        _needle(canvas, p, dLen, halfW * 0.65, math.pi / 4, dPaint);
        _needle(canvas, p, dLen, halfW * 0.65, 3 * math.pi / 4, dPaint);
      }

      final core = Paint()..color = color.withValues(alpha: 0.85 + 0.15 * tw);
      canvas.drawCircle(p, r * (0.58 + 0.27 * tw) * scale, core);
      // A white-hot pinpoint at the very middle sells the "real star" look.
      core.color = Colors.white.withValues(alpha: 0.65 + 0.35 * tw);
      canvas.drawCircle(p, r * 0.28 * scale, core);
    }
  }

  /// Rays that dissolve: a radial fade from the star's heart to nothing at
  /// the ray tip, so spikes end in light, not in an edge.
  Paint _rayPaint(Offset p, double len, Color color, double alpha) => Paint()
    ..shader = RadialGradient(
      colors: [
        color.withValues(alpha: alpha),
        color.withValues(alpha: alpha * 0.45),
        color.withValues(alpha: 0),
      ],
      stops: const [0.0, 0.35, 1.0],
    ).createShader(Rect.fromCircle(center: p, radius: len));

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
