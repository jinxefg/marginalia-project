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
const stardustThemes = [
  StardustTheme('dusk', Color(0xFF3E4C7E), Color(0xFF6B7BB8), Color(0xFF9FB2E8)),
  StardustTheme('rose nebula', Color(0xFF8E4A63), Color(0xFFC98BA0), Color(0xFFF2C4CF)),
  StardustTheme('deep teal', Color(0xFF1F5F63), Color(0xFF4C9BA0), Color(0xFF9BD8DB)),
  StardustTheme('starlight gold', Color(0xFF8A6A33), Color(0xFFC2A05E), Color(0xFFEED9A8)),
  StardustTheme('aurora green', Color(0xFF2E6B4F), Color(0xFF63A583), Color(0xFFAEDDC2)),
  StardustTheme('violet drift', Color(0xFF5A4A85), Color(0xFF8C7BBE), Color(0xFFC5B8ED)),
  StardustTheme('ember sky', Color(0xFF9A4E38), Color(0xFFCE8264), Color(0xFFF3BCA4)),
  StardustTheme('ice moon', Color(0xFF4A7290), Color(0xFF83AECB), Color(0xFFC6E2F2)),
  StardustTheme('slate comet', Color(0xFF4B5261), Color(0xFF7C8497), Color(0xFFBCC3D4)),
  StardustTheme('midnight sea', Color(0xFF27446B), Color(0xFF4F73A5), Color(0xFF9EBEE3)),
  StardustTheme('peach dawn', Color(0xFFA96A4E), Color(0xFFD99C7E), Color(0xFFF6D4BC)),
  StardustTheme('sage star', Color(0xFF5E7255), Color(0xFF90A585), Color(0xFFCBDCC0)),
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
const _curated = <String, int>{
  'fantasy': 5, // violet drift
  'science fiction': 9, // midnight sea
  'sci-fi': 9,
  'romance': 1, // rose nebula
  'mystery': 0, // dusk — noir blue, distinct from Uncategorized's slate
  'mystery & thriller': 0,
  'thriller & suspense': 2, // deep teal
  'horror': 6, // ember sky
  'historical fiction': 3, // starlight gold
  'young adult': 10, // peach dawn
  "children's": 7, // ice moon
  'classics': 11, // sage star
  'short stories': 2, // deep teal
  'poetry': 1, // rose nebula
  'graphic novels': 6, // ember sky
  'fiction': 0, // dusk
  'biography & memoir': 3, // starlight gold
  'true crime': 8, // slate comet
  'history': 3, // starlight gold
  'science & nature': 4, // aurora green
  'self-help': 10, // peach dawn
  'business': 2, // deep teal
  'nonfiction': 9, // midnight sea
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
    this.borderRadius = 14,
    this.dim = false,
    this.child,
  });

  /// What the tile's look is derived from (the genre/shelf name).
  final String seedText;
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
          theme: themeForGenre(seedText),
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
