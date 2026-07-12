import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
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
/// cloud-built nebulae, a vignette for depth — and book stars are placed
/// with breathing room (best-candidate spacing) and drawn in tiers: most
/// are soft points of light, only the brighter ones earn diffraction rays,
/// and every ray fades to nothing along its length instead of ending in a
/// hard edge.
///
/// Build 13 (Allysa, 2026-07-11: "get rid of the lines on the sky...
/// mystical almost transparent cloudy action around the counter... darken
/// the sky a little more... lets try clustering genres"): the Milky Way
/// band and its dust lanes are gone — the long rotated ribbons were the
/// "lines" — replaced by round star-clouds with no geometry to notice; the
/// gradient runs deeper; faint mist wisps breathe and drift around the
/// counter; and each genre's stars now gather loosely around a seeded
/// anchor of their own, so shelves become quiet constellations.
///
/// Build 14 (Allysa, 2026-07-11: "Not wisps, more like the counter is
/// floating on some clouds as youre looking into the sky... the clouds
/// shouldnt block the stars completely... Just a little bed for the
/// counter. Lets make the counter text have a gold aspect"): the ring of
/// wisps is gone — in its place a translucent cloud bank sits under the
/// counter, puffs cresting up its sides, so the count rests on a little
/// bed of cloud while the sky stays visible through it. The number itself
/// is now gilded: a gold gradient falls down the digits and the glow
/// around them warmed to match.
///
/// Build 15 (Allysa, 2026-07-11: "the clouds were a wrong call on my part,
/// why don't we do like some galaxy type swirling that fits the aesthetic"):
/// the cloud bed is gone. The count now sits at the heart of a small spiral
/// galaxy — two trailing arms of seeded star-specks and a thin disc of
/// stragglers wheeling slowly around it, warm gold at the core (the
/// counter's own light) cooling to periwinkle at the rim. The whole pattern
/// turns exactly once per loop, so the motion is seamless and the still
/// frame is just the galaxy paused mid-wheel.
///
/// Build 17 (Allysa, 2026-07-12: "The swirl looks so good but lags some"):
/// same sky, cheap frames. The swirl used to be re-rasterized from scratch
/// 60×/s — ~30 gradient shaders and ~280 primitives per frame; it's a rigid
/// rotation, so its pieces are now painted exactly once into composited
/// layers and each frame just re-transforms them (rotation = one matrix,
/// breath and twinkle = layer opacities). Book stars still paint per frame
/// — they drift individually — but their gradient shaders come from a
/// unit-radius cache instead of being allocated per star per frame, and the
/// animated layer is fenced behind its own RepaintBoundary so the gilded
/// counter (two big blur shadows) stops repainting every frame.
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
      backgroundColor: const Color(0xFF010104),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final stars = skyStars(widget.store.events);
          final n = stars.length;
          // A star's home follows its book's shelf — same-genre stars
          // gather into loose constellations.
          final genres = [
            for (final s in stars) widget.store.bookById(s.bookId)?.genre,
          ];
          return Stack(
            fit: StackFit.expand,
            children: [
              // The deep sky never changes frame to frame — paint it once
              // and let the boundary keep it out of the animation's budget.
              const RepaintBoundary(
                child: CustomPaint(painter: _SkyBackgroundPainter()),
              ),
              // The galaxy around the counter: painted once, wheeled and
              // shimmered by the compositor (see the build-17 note above).
              _GalaxySwirl(loop: _loop, still: still),
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _loop,
                  builder: (context, _) => CustomPaint(
                    painter: _SkyFieldPainter(
                      bookIds: [for (final s in stars) s.bookId],
                      genres: genres,
                      t: still ? 0.35 : _loop.value,
                      placement: _placement,
                    ),
                  ),
                ),
              ),
              // The counter, dead center — the page is the celebration.
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Gilded count: the mask pours a gold gradient down the
                    // digits (and recolors their glow warm with them) — the
                    // text is painted white underneath purely as the mask's
                    // canvas.
                    ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (bounds) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFFFBF0CC),
                          Color(0xFFF0D389),
                          Color(0xFFD9A94F),
                        ],
                        stops: [0.0, 0.55, 1.0],
                      ).createShader(bounds),
                      child: Text(
                        '$n',
                        style: const TextStyle(
                          fontFamily: 'Lora',
                          fontSize: 72,
                          fontWeight: FontWeight.w600,
                          height: 1.0,
                          color: Colors.white,
                          shadows: [
                            Shadow(color: Color(0x77EDD494), blurRadius: 28),
                            Shadow(color: Color(0x33EDBC5E), blurRadius: 48),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      n == 1 ? 'book read' : 'books read',
                      style: const TextStyle(
                        fontSize: 13,
                        letterSpacing: 3.5,
                        color: Color(0xCCEFE2BE),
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
///
/// With [genres], a star with a shelf draws its candidates from a loose
/// gaussian around that genre's seeded anchor instead of the whole page —
/// same-shelf books gather into a quiet constellation. The anchor depends
/// only on the genre's name, so clustering keeps every invariant above.
/// (Reshelving a book moves its star to its new constellation — a star's
/// home follows its book.)
List<Offset> skyStarBasePositions(List<String> bookIds, Size size,
    {List<String?>? genres}) {
  final center = Offset(size.width / 2, size.height / 2);
  final exclusion = math.min(130.0, size.shortestSide * 0.30) + 14;
  final usable = size.width * 0.90 * size.height * 0.84;

  // Constellation anchors, biased toward the page's outer field so a
  // cluster never fights the counter for the middle.
  Offset? anchorFor(String? genre) {
    if (genre == null) return null;
    final rng = _SkyRng(stardustHash('constellation:$genre'));
    final angle = 2 * math.pi * rng.next();
    final reach = 0.42 + 0.46 * rng.next();
    return center +
        Offset(math.cos(angle) * reach * size.width * 0.45,
            math.sin(angle) * reach * size.height * 0.42);
  }

  final placed = <Offset>[];
  for (var i = 0; i < bookIds.length; i++) {
    final id = bookIds[i];
    final anchor = anchorFor(
        genres != null && i < genres.length ? genres[i] : null);
    // The spacing target depends only on how full the sky already is —
    // never on the total count — or adding book n+1 would retroactively
    // change where books 0..n chose to sit.
    final target =
        (math.sqrt(usable / (placed.length + 1)) * 0.60).clamp(26.0, 64.0);
    final rng = _SkyRng(stardustHash('place:$id'));
    Offset? best;
    var bestScore = -1.0;
    for (var attempt = 0; attempt < 9; attempt++) {
      Offset c;
      if (anchor == null) {
        c = Offset(
          size.width * (0.05 + 0.90 * rng.next()),
          size.height * (0.05 + 0.84 * rng.next()),
        );
      } else {
        // Sum of three uniforms ≈ gaussian; the wide sigma keeps this a
        // gathering, not a knot ("clustering... a little").
        final sigma = size.shortestSide * 0.17;
        double gauss() => rng.next() + rng.next() + rng.next() - 1.5;
        c = Offset(
          (anchor.dx + gauss() * sigma)
              .clamp(size.width * 0.05, size.width * 0.95),
          (anchor.dy + gauss() * sigma)
              .clamp(size.height * 0.05, size.height * 0.89),
        );
      }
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
/// solved layout and only re-solve when the canvas or the library changes —
/// including a reshelve, which moves a star to its new constellation.
class _PlacementCache {
  Size size = Size.zero;
  int fingerprint = 0;
  int count = -1;
  List<Offset> positions = const [];

  List<Offset> resolve(List<String> bookIds, List<String?> genres, Size canvas) {
    final fp = Object.hash(Object.hashAll(bookIds), Object.hashAll(genres));
    if (canvas != size || bookIds.length != count || fp != fingerprint) {
      positions = skyStarBasePositions(bookIds, canvas, genres: genres);
      size = canvas;
      count = bookIds.length;
      fingerprint = fp;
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

/// Everything that holds still: the deep gradient, nebulae, round star-
/// clouds, two depth layers of field stars, and the vignette. Painted once
/// behind a RepaintBoundary; the animation never touches it.
class _SkyBackgroundPainter extends CustomPainter {
  const _SkyBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // Deeper than night: near-black zenith falling through violet-indigo
    // into a rich galaxy violet at the horizon — a shade darker end to end
    // than build 12, per her note.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF010104),
            Color(0xFF06041A),
            Color(0xFF0E092E),
            Color(0xFF191140),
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

    // Round drifts of unresolved stars where the Milky Way band used to
    // run. The rotated ribbons and dust lanes read as lines drawn on the
    // sky (Allysa, build-12 veto) — clumps keep the depth with no geometry
    // for the eye to catch.
    _starCloud(canvas, Offset(size.width * 0.76, size.height * 0.18),
        size.shortestSide * 0.30, 'star cloud a', 95);
    _starCloud(canvas, Offset(size.width * 0.20, size.height * 0.64),
        size.shortestSide * 0.26, 'star cloud b', 70);
    _starCloud(canvas, Offset(size.width * 0.60, size.height * 0.88),
        size.shortestSide * 0.22, 'star cloud c', 55);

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
            Colors.black.withValues(alpha: 0.38),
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
      _glow(canvas, c, r, color, 0.04 + 0.045 * rng.next());
    }
  }

  /// A round drift of unresolved stars: micro-dust gaussian-scattered
  /// around a point under one soft glow. Depth without a single straight
  /// edge anywhere in it.
  void _starCloud(
      Canvas canvas, Offset center, double radius, String seed, int count) {
    final rng = _SkyRng(stardustHash(seed));
    _glow(canvas, center, radius * 1.5, const Color(0xFFC9D4FF), 0.045);
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      // Sum of three uniforms ≈ gaussian in each axis.
      double gauss() => rng.next() + rng.next() + rng.next() - 1.5;
      final p = center + Offset(gauss() * radius * 0.62, gauss() * radius * 0.56);
      final mag = rng.next() * rng.next();
      paint.color =
          _stellarTint(rng.next()).withValues(alpha: 0.04 + 0.20 * mag);
      canvas.drawCircle(p, 0.3 + 0.6 * mag, paint);
    }
  }

  @override
  bool shouldRepaint(_SkyBackgroundPainter old) => false;
}

/// Everything that moves: twinkling field stars, the spiral galaxy wheeling
/// around the counter, the meteor, and one star per finished book — placed
/// with breathing room (same-genre stars gathered), drawn in tiers.
class _SkyFieldPainter extends CustomPainter {
  const _SkyFieldPainter(
      {required this.bookIds,
      required this.genres,
      required this.t,
      required this.placement});

  final List<String> bookIds;

  /// Parallel to [bookIds]: each star's shelf, for constellation placement.
  final List<String?> genres;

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

    // The galaxy that the counter sits at the heart of used to be drawn here
    // every frame; build 17 lifted it into its own composited layer
    // (_GalaxySwirl) so it's rasterized once and only re-transformed.

    final positions = placement.resolve(bookIds, genres, size);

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
      old.bookIds.length != bookIds.length ||
      old.t != t ||
      !listEquals(old.genres, genres);
}

/// The spiral galaxy the counter sits at the heart of, on its own layer.
///
/// It's a rigid rotation, so build 17 stopped re-rasterizing its ~280
/// primitives and ~30 gradient shaders every frame ("The swirl looks so good
/// but lags some" — Allysa, 2026-07-12). The disc is baked once into a cached
/// [ui.Picture] at a reference orientation, and each frame only re-draws that
/// picture under a rotation matrix. The per-speck twinkle and the glow's
/// slow breath are dropped — at phone size the wheel carries the motion and
/// the pulsing read as noise anyway — so the look is build 15's galaxy,
/// wheeling for a fraction of the cost.
class _GalaxySwirl extends StatelessWidget {
  const _GalaxySwirl({required this.loop, required this.still});

  final Animation<double> loop;
  final bool still;

  @override
  Widget build(BuildContext context) {
    // Fenced so the wheeling galaxy repaints alone — never the gilded
    // counter's blur shadows or the deep background above/below it.
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: loop,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _GalaxySwirlPainter(t: still ? 0.35 : loop.value),
        ),
      ),
    );
  }
}

class _GalaxySwirlPainter extends CustomPainter {
  _GalaxySwirlPainter({required this.t});

  /// Rotation phase, 0..1 over one loop — one whole turn, seamless at 1→0.
  final double t;

  // One baked galaxy, reused across every frame and repaint. Re-baked only
  // when the canvas changes size (device rotation, a resized web window).
  static ui.Picture? _cached;
  static Size? _cachedSize;

  @override
  void paint(Canvas canvas, Size size) {
    if (_cached == null || _cachedSize != size) {
      final recorder = ui.PictureRecorder();
      _paintGalaxy(Canvas(recorder), size);
      _cached = recorder.endRecording();
      _cachedSize = size;
    }
    final cx = size.width / 2, cy = size.height / 2;
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(2 * math.pi * t);
    canvas.translate(-cx, -cy);
    canvas.drawPicture(_cached!);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GalaxySwirlPainter old) => old.t != t;
}

/// Bakes the spiral galaxy at its reference orientation (turn = 0), with the
/// time-varying breath and per-speck twinkle frozen at mid values — the
/// caller rotates the whole picture per frame. Kept in lockstep with build
/// 15's look (two trailing arms of seeded specks over ribbons of arm-haze,
/// warm-gold core cooling to periwinkle at the rim); only the animation
/// moved to the compositor. The seeded rng stream is drawn in the exact same
/// order as the old per-frame version, so every speck lands where it did.
void _paintGalaxy(Canvas canvas, Size size) {
  const kTw = 0.82; // frozen mid-twinkle (was 0.55..1.0 per speck per frame)
  const breath = 0.5; // frozen mid-breath
  final center = Offset(size.width / 2, size.height / 2);
  final ring = math.min(130.0, size.shortestSide * 0.30);
  final rng = _SkyRng(stardustHash('galaxy swirl'));
  const warm = Color(0xFFEDD494); // core — the counter's gold
  const cool = Color(0xFFAAB7F0); // rim periwinkle

  // The disc's light: a warm heart behind the count falling through two cool
  // washes. Round glows only — nothing here fights the digits.
  _glow(canvas, center, ring * 0.62, warm, 0.075 + 0.025 * breath);
  _glow(canvas, center, ring * 1.15, cool, 0.055);
  _glow(canvas, center, ring * 1.75, cool, 0.034);

  // Each arm is first a ribbon of soft glows along its spine; the specks sit
  // on top. (Specks-only vanished at phone size — builds 13/14's timid trap.)
  void armHaze(double armStart) {
    const hazeSteps = 14;
    for (var i = 0; i < hazeSteps; i++) {
      final u = i / (hazeSteps - 1.0);
      final radius = ring * (0.62 + 1.02 * math.pow(u, 1.2));
      final a = armStart - 3.4 * u; // turn = 0
      final p = center + Offset(math.cos(a), math.sin(a)) * radius;
      final coreness = 1.0 - u;
      final tint = Color.lerp(cool, warm, 0.55 * coreness)!;
      _glow(canvas, p, ring * (0.30 - 0.10 * u),
          tint, (0.050 - 0.026 * u) * (0.85 + 0.30 * breath));
    }
  }

  armHaze(0);
  armHaze(math.pi);

  final paint = Paint();
  // [armStart] < 0 means a disc speck: uniform in the annulus, dimmer — it
  // keeps the swirl a galaxy, not two strings of beads.
  void specks({required int count, required double armStart}) {
    final arm = armStart >= 0;
    for (var i = 0; i < count; i++) {
      final u = arm ? i / (count - 1.0) : rng.next();
      double gauss() => rng.next() + rng.next() + rng.next() - 1.5;
      double theta;
      double radius;
      if (arm) {
        radius = ring * (0.62 + 1.02 * math.pow(u, 1.2)) +
            gauss() * ring * (0.030 + 0.060 * u);
        theta = armStart - 3.4 * u + gauss() * (0.07 + 0.11 * u);
      } else {
        theta = 2 * math.pi * rng.next();
        radius = ring * (0.62 + 1.06 * rng.next());
      }
      final mag = rng.next() * rng.next();
      rng.next(); // was the twinkle phase — still drawn to keep the stream aligned
      rng.next(); // was the twinkle cycle count — ditto
      final coreness = (1.0 - (radius / ring - 0.62) / 1.06).clamp(0.0, 1.0);
      final tint =
          Color.lerp(cool, warm, coreness * (0.30 + 0.45 * rng.next()))!;
      final p = center + Offset(math.cos(theta), math.sin(theta)) * radius;
      final base = arm ? 0.16 + 0.26 * (1.0 - 0.75 * u) : 0.12;
      paint.color = tint.withValues(alpha: (base + 0.12 * mag) * kTw);
      canvas.drawCircle(p, 0.5 + 1.2 * mag, paint);
    }
  }

  specks(count: 90, armStart: 0);
  specks(count: 90, armStart: math.pi);
  specks(count: 70, armStart: -1);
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
