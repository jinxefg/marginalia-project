/// Stardust tiles — the generated "covers" for shelf/genre rows.
///
/// Each genre gets its own ethereal gradient + starfield, picked
/// deterministically from the genre name (same genre → same tile every
/// launch, on every device). No real book covers appear on the shelf
/// list — that's the discretion rule: what she's reading is only visible
/// once a book is tapped open.
library;

import 'package:flutter/material.dart';

/// A color theme for one tile: gradient stops + a glow tint for the nebula.
class StardustTheme {
  const StardustTheme(this.name, this.a, this.b, this.glow);
  final String name;
  final Color a;
  final Color b;
  final Color glow;
}

/// Curated, distinguishable-at-a-glance themes. Order matters: it's the
/// hash space, so reordering or removing entries reshuffles every shelf.
/// Append new themes at the end.
///
/// Retuned 2026-07-10 ("more distinction between the colors for the tiles"):
/// each theme is anchored to its own hue — indigo / rose / teal / gold /
/// green / violet / ember / ice / slate / navy / peach / olive / crimson /
/// orchid — with deeper dark stops and more saturation, so adjacent rows
/// never read as the same color family.
const stardustThemes = [
  StardustTheme('dusk', Color(0xFF35406F), Color(0xFF5F6FB0), Color(0xFFA9B7EA)),
  StardustTheme('rose nebula', Color(0xFF8E3A5C), Color(0xFFC97795), Color(0xFFF2B7CA)),
  StardustTheme('deep teal', Color(0xFF175E63), Color(0xFF3F9CA2), Color(0xFF90DCE0)),
  StardustTheme('starlight gold', Color(0xFF8A6524), Color(0xFFC29B4A), Color(0xFFEDD494)),
  StardustTheme('aurora green', Color(0xFF1F6B47), Color(0xFF52A67C), Color(0xFFA0DFC0)),
  StardustTheme('violet drift', Color(0xFF553B8F), Color(0xFF8A6FC7), Color(0xFFC6AFEF)),
  StardustTheme('ember sky', Color(0xFF96412A), Color(0xFFCE7A50), Color(0xFFF3B590)),
  StardustTheme('ice moon', Color(0xFF3E7396), Color(0xFF7FB3D8), Color(0xFFC4E4F5)),
  StardustTheme('slate comet', Color(0xFF4A5061), Color(0xFF7B8397), Color(0xFFBAC1D2)),
  StardustTheme('midnight sea', Color(0xFF1D2F58), Color(0xFF40609E), Color(0xFF93B2E4)),
  StardustTheme('peach dawn', Color(0xFFA5613C), Color(0xFFDA9C72), Color(0xFFF7D5B8)),
  StardustTheme('sage star', Color(0xFF566D45), Color(0xFF8AA372), Color(0xFFC8DDB0)),
  StardustTheme('red giant', Color(0xFF7E2537), Color(0xFFC1556A), Color(0xFFEFA6B4)),
  StardustTheme('nova orchid', Color(0xFF75307C), Color(0xFFAF65B5), Color(0xFFE4ACE7)),
];

/// FNV-1a over UTF-16 code units. Dart's String.hashCode is not specified
/// to be stable across platforms/versions; tiles must never reshuffle, so
/// we bring our own hash.
int stardustHash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

/// Canonical genres get hand-picked themes (a pure hash bunches neighbors
/// into the same color family — three green rows in a row fails the
/// "distinguishable at a glance" job). Values are indexes into
/// [stardustThemes]. Custom genres fall through to the hash.
/// Re-dealt 2026-07-10 for the distinction pass: no theme holds two genres
/// likely to sit on the same shelf list (build 7 had Fiction+Mystery on one
/// theme and History+Historical Fiction+Biography all gold). At most two
/// genres share a theme, and only semantically-distant pairs.
const _curated = <String, int>{
  'fantasy': 5, // violet drift
  'science fiction': 2, // deep teal — cyan reads sci-fi
  'sci-fi': 2,
  'romance': 1, // rose nebula
  'mystery': 9, // midnight sea — noir deep navy
  'mystery & thriller': 9,
  'thriller & suspense': 6, // ember sky — burnt tension
  'horror': 12, // red giant — blood crimson
  'historical fiction': 11, // sage star — parchment olive
  'young adult': 10, // peach dawn
  "children's": 7, // ice moon
  'classics': 3, // starlight gold — prestige
  'short stories': 4, // aurora green
  'poetry': 13, // nova orchid
  'graphic novels': 6, // ember sky (pairs w/ thriller — distant shelves)
  'fiction': 0, // dusk indigo
  'biography & memoir': 10, // peach dawn (pairs w/ YA)
  'true crime': 12, // red giant (pairs w/ horror)
  'history': 3, // starlight gold (pairs w/ classics)
  'science & nature': 2, // deep teal (pairs w/ sci-fi)
  'self-help': 7, // ice moon (pairs w/ children's)
  'business': 0, // dusk indigo (pairs w/ fiction)
  'nonfiction': 8, // slate comet — the catch-all reads muted on purpose
  'uncategorized': 8, // slate comet — deliberately muted
};

StardustTheme themeForGenre(String genre) {
  final key = genre.trim().toLowerCase();
  final curated = _curated[key];
  if (curated != null) return stardustThemes[curated];
  return stardustThemes[stardustHash(key) % stardustThemes.length];
}

/// Tiny deterministic PRNG (xorshift32) so the starfield is stable too.
class _Rng {
  _Rng(int seed) : _s = seed == 0 ? 0x9E3779B9 : seed;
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

/// The tile itself: gradient, a nebula glow, a scatter of stars, and one
/// four-point sparkle. Pure paint — no assets, no network, resolution-free.
class StardustTile extends StatelessWidget {
  const StardustTile({
    super.key,
    required this.seedText,
    this.themeText,
    this.borderRadius = 14,
    this.dim = false,
    this.child,
  });

  /// What the tile's look is derived from (the genre/shelf name).
  final String seedText;

  /// When set, the color theme comes from this instead of [seedText] —
  /// so a book spine can wear its genre's colors while keeping a star
  /// pattern of its own.
  final String? themeText;
  final double borderRadius;

  /// Slightly darkens the art (behind overlaid text).
  final bool dim;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: CustomPaint(
        painter: _StardustPainter(
          theme: themeForGenre(themeText ?? seedText),
          seed: stardustHash(seedText.trim().toLowerCase()),
          dim: dim,
        ),
        child: child ?? const SizedBox.expand(),
      ),
    );
  }
}

class _StardustPainter extends CustomPainter {
  const _StardustPainter({required this.theme, required this.seed, required this.dim});

  final StardustTheme theme;
  final int seed;
  final bool dim;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rng = _Rng(seed);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [theme.a, theme.b],
        ).createShader(rect),
    );

    // Two soft nebula glows, positions seeded per genre.
    for (var i = 0; i < 2; i++) {
      final cx = size.width * (0.15 + 0.7 * rng.next());
      final cy = size.height * (0.15 + 0.7 * rng.next());
      final r = size.shortestSide * (0.5 + 0.6 * rng.next());
      canvas.drawCircle(
        Offset(cx, cy),
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [theme.glow.withValues(alpha: 0.38), theme.glow.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r)),
      );
    }

    // Starfield: small dots of varying size and brightness.
    final star = Paint()..color = Colors.white;
    final n = 14 + (size.width * size.height / 900).round().clamp(0, 40);
    for (var i = 0; i < n; i++) {
      final p = Offset(size.width * rng.next(), size.height * rng.next());
      star.color = Colors.white.withValues(alpha: 0.35 + 0.6 * rng.next());
      canvas.drawCircle(p, 0.5 + 1.3 * rng.next(), star);
    }

    // One four-point sparkle, the signature.
    final sp = Offset(
      size.width * (0.1 + 0.8 * rng.next()),
      size.height * (0.15 + 0.7 * rng.next()),
    );
    final len = size.shortestSide * 0.14;
    final sparkle = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(sp - Offset(0, len), sp + Offset(0, len), sparkle);
    canvas.drawLine(sp - Offset(len, 0), sp + Offset(len, 0), sparkle);
    canvas.drawLine(sp - Offset(len * 0.35, len * 0.35), sp + Offset(len * 0.35, len * 0.35), sparkle);
    canvas.drawLine(sp - Offset(-len * 0.35, len * 0.35), sp + Offset(-len * 0.35, len * 0.35), sparkle);

    if (dim) {
      canvas.drawRect(rect, Paint()..color = Colors.black.withValues(alpha: 0.18));
    }
  }

  @override
  bool shouldRepaint(_StardustPainter old) =>
      old.seed != seed || old.theme != theme || old.dim != dim;
}
