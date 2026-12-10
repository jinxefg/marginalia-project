import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../stats/recap.dart';
import '../stats/stats.dart';
import '../store/store.dart';
import '../theme.dart';
import 'image_save.dart';
import 'stardust.dart';

/// Year in review — the annual "wrapped" moment. A single cosmic card that
/// gathers the year into one screenshot: the gilded count, the numbers, the
/// books that defined it, all on the app's own deep-space sky. Built to be
/// shared — one tap saves it as an image.
///
/// The card is a fixed 360×600 logical canvas scaled to fit (FittedBox), so
/// the layout never overflows on a narrow phone and the saved PNG is always
/// the same crisp 1080×1800 regardless of device.
class RecapScreen extends StatefulWidget {
  const RecapScreen({super.key, required this.store});

  final MarginaliaStore store;

  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  final GlobalKey _cardKey = GlobalKey();
  late int _year;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final years = activeYears(widget.store.events);
    final now = DateTime.now().year;
    // Default to this year if there's anything in it, else the most recent
    // year with activity, else just this year (empty card).
    _year = years.contains(now)
        ? now
        : (years.isNotEmpty ? years.first : now);
  }

  Future<void> _save(YearInReview recap) async {
    if (_saving) return;
    setState(() => _saving = true);
    String? note;
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 3);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (data != null) {
          note = await saveCardPng(
            data.buffer.asUint8List(),
            'marginalia-${recap.year}.png',
          );
        }
      }
    } catch (_) {
      note = null;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          note ?? "Couldn't save the image — try a screenshot instead.",
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Year in review')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final years = activeYears(widget.store.events);
          final recap =
              recapFor(widget.store.events, widget.store.books, _year);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (years.length > 1) ...[
                Wrap(
                  spacing: 8,
                  children: [
                    for (final y in years)
                      ChoiceChip(
                        label: Text('$y'),
                        selected: y == _year,
                        onSelected: (_) => setState(() => _year = y),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: AspectRatio(
                    aspectRatio: 360 / 600,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      // Boundary wraps the fixed-size box (inside the
                      // FittedBox transform), so toImage always captures a
                      // 360×600 logical canvas → a stable 1080×1800 PNG,
                      // whatever the screen width.
                      child: RepaintBoundary(
                        key: _cardKey,
                        child: SizedBox(
                          width: 360,
                          height: 600,
                          child: _RecapCard(recap: recap),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _saving ? null : () => _save(recap),
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.download, size: 18),
                      label: Text(_saving ? 'Saving…' : 'Save image'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Save it, or just screenshot the card — it fits a story.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: MPalette.inkSoft),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The card itself — a fixed 360×600 canvas. Pure, deterministic paint plus
/// text, so a screenshot is stable and the capture is resolution-free.
class _RecapCard extends StatelessWidget {
  const _RecapCard({required this.recap});

  final YearInReview recap;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: CustomPaint(
        painter: const _RecapBackgroundPainter(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
          child: recap.isEmpty ? _emptyBody() : _body(),
        ),
      ),
    );
  }

  Widget _emptyBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(recap.year),
        const Spacer(),
        const Text(
          'The year is still young.',
          style: TextStyle(
            fontFamily: 'Lora',
            fontSize: 26,
            fontWeight: FontWeight.w600,
            color: Colors.white,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Finish a book, save a quote, log a few pages — '
          'and your sky starts filling in.',
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: Colors.white.withValues(alpha: 0.78),
          ),
        ),
        const Spacer(),
        _footer(),
      ],
    );
  }

  Widget _body() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(recap.year),
        const SizedBox(height: 18),
        // Hero: the gilded count.
        _GildedNumber('${recap.booksFinished}'),
        Text(
          recap.booksFinished == 1 ? 'book finished' : 'books finished',
          style: TextStyle(
            fontSize: 15,
            letterSpacing: 0.3,
            color: Colors.white.withValues(alpha: 0.82),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            _stat('${recap.pagesRead}', 'pages'),
            _stat('${recap.readingDays}', 'days read'),
            _stat('${recap.quotesSaved}', 'quotes'),
          ],
        ),
        const SizedBox(height: 16),
        if (recap.topGenre != null)
          _GenrePill(genre: recap.topGenre!, count: recap.topGenreCount),
        const Spacer(),
        if (recap.longestStreak > 1)
          _factLine(
            icon: LucideIcons.flame,
            text: 'Longest streak — ${recap.longestStreak} days',
          ),
        if (recap.favorite != null)
          _bookLine(
            icon: LucideIcons.star,
            label: 'Favorite',
            title: recap.favorite!.title,
            trailing: recap.favorite!.rating > 0
                ? '★' * recap.favorite!.rating
                : null,
          ),
        if (recap.longest != null && recap.longest!.bookId != recap.favorite?.bookId)
          _bookLine(
            icon: LucideIcons.bookOpen,
            label: 'Longest journey',
            title: recap.longest!.title,
            trailing: recap.longest!.pageCount != null
                ? '${recap.longest!.pageCount}p'
                : null,
          ),
        if (recap.busiestMonthCount > 0)
          _factLine(
            icon: LucideIcons.calendarHeart,
            text: 'Busiest in ${monthName(recap.busiestMonth)} — '
                '${recap.busiestMonthCount} '
                '${recap.busiestMonthCount == 1 ? 'book' : 'books'}',
          ),
        if (recap.newStars > 0)
          _factLine(
            icon: LucideIcons.sparkles,
            text: '${recap.newStars} new '
                '${recap.newStars == 1 ? 'star' : 'stars'} in your sky',
          ),
        if (recap.hasGoal)
          _factLine(
            icon: recap.goalMet ? LucideIcons.circleCheck : LucideIcons.orbit,
            text: recap.goalMet
                ? 'Goal met — ${recap.goalTarget} ${recap.goalUnit}'
                : 'Goal: ${recap.goalTarget} ${recap.goalUnit}',
            gold: recap.goalMet,
          ),
        const SizedBox(height: 14),
        _footer(),
      ],
    );
  }

  Widget _header(int year) {
    return Row(
      children: [
        const Icon(LucideIcons.sparkle, size: 15, color: MPalette.gold),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            'YEAR IN THE STARS',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 2.4,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
        ),
        Text(
          '$year',
          style: const TextStyle(
            fontFamily: 'Lora',
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _stat(String value, String label) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Lora',
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bookLine({
    required IconData icon,
    required String label,
    required String title,
    String? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: MPalette.gold),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 9.5,
                    letterSpacing: 1.3,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Lora',
                    fontSize: 14.5,
                    color: Colors.white,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Text(
              trailing,
              style: const TextStyle(fontSize: 12.5, color: MPalette.gold),
            ),
          ],
        ],
      ),
    );
  }

  Widget _factLine({
    required IconData icon,
    required String text,
    bool gold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 14, color: gold ? MPalette.gold : Colors.white70),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: gold ? MPalette.gold : Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footer() {
    return Row(
      children: [
        Text(
          'Marginalia',
          style: TextStyle(
            fontFamily: 'Lora',
            fontSize: 12.5,
            color: Colors.white.withValues(alpha: 0.55),
          ),
        ),
        const Spacer(),
        Text(
          'jinxefg.github.io/marginalia',
          style: TextStyle(
            fontSize: 10.5,
            color: Colors.white.withValues(alpha: 0.4),
          ),
        ),
      ],
    );
  }
}

/// The hero count, gilded with a gold gradient poured down the digits — the
/// app's signature treatment for the number that matters (see the Sky tab).
class _GildedNumber extends StatelessWidget {
  const _GildedNumber(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF4E4B8), MPalette.gold, MPalette.goldDeep],
        stops: [0.0, 0.55, 1.0],
      ).createShader(rect),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: 'Lora',
          fontSize: 76,
          fontWeight: FontWeight.w700,
          height: 1.0,
          color: Colors.white, // masked by the shader
        ),
      ),
    );
  }
}

/// The top genre, wearing its own stardust colors — the same deterministic
/// gradient the library tiles use, so the genre reads the same everywhere.
class _GenrePill extends StatelessWidget {
  const _GenrePill({required this.genre, required this.count});

  final String genre;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = themeForGenre(genre);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(colors: [theme.a, theme.b]),
        border: Border.all(color: theme.glow.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.star, size: 13, color: Colors.white),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Most read · $genre',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

/// Static deep-space backdrop for the card — the app palette: a near-black
/// zenith falling into galaxy violet, a few seeded nebula glows, and a
/// scatter of stars. Deterministic (fixed seed) so the saved image is stable.
class _RecapBackgroundPainter extends CustomPainter {
  const _RecapBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF05030F),
            Color(0xFF0C0824),
            Color(0xFF171046),
            Color(0xFF221858),
          ],
          stops: [0.0, 0.4, 0.75, 1.0],
        ).createShader(rect),
    );

    _nebula(canvas, Offset(size.width * 0.82, size.height * 0.14),
        size.shortestSide * 0.55, const Color(0xFF7A63E0), 'neb violet');
    _nebula(canvas, Offset(size.width * 0.12, size.height * 0.52),
        size.shortestSide * 0.5, const Color(0xFFC25AA8), 'neb rose');
    _nebula(canvas, Offset(size.width * 0.7, size.height * 0.9),
        size.shortestSide * 0.5, const Color(0xFF37A8C4), 'neb teal');

    // Starfield — dim-heavy (magnitude squared), a few with real presence.
    final rng = _Rng(0x5EED17);
    final paint = Paint();
    const count = 150;
    for (var i = 0; i < count; i++) {
      final p = Offset(size.width * rng.next(), size.height * rng.next());
      final mag = rng.next() * rng.next();
      paint.color = Colors.white.withValues(alpha: 0.08 + 0.5 * mag);
      canvas.drawCircle(p, 0.3 + 1.1 * mag, paint);
    }

    // A couple of four-point sparkles for the signature.
    for (var i = 0; i < 3; i++) {
      final c = Offset(
        size.width * (0.12 + 0.76 * rng.next()),
        size.height * (0.08 + 0.5 * rng.next()),
      );
      _sparkle(canvas, c, size.shortestSide * 0.045);
    }

    // Soft vignette to settle the corners.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          radius: 1.1,
          colors: [
            const Color(0x00000000),
            Colors.black.withValues(alpha: 0.32),
          ],
          stops: const [0.6, 1.0],
        ).createShader(rect),
    );
  }

  void _nebula(
      Canvas canvas, Offset center, double radius, Color color, String seed) {
    final rng = _Rng(stardustHash(seed));
    for (var i = 0; i < 6; i++) {
      final c = center +
          Offset((rng.next() - 0.5) * radius * 0.9,
              (rng.next() - 0.5) * radius * 0.9);
      final r = radius * (0.35 + 0.45 * rng.next());
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: 0.05 + 0.05 * rng.next()),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }
  }

  void _sparkle(Canvas canvas, Offset c, double len) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(c - Offset(0, len), c + Offset(0, len), p);
    canvas.drawLine(c - Offset(len, 0), c + Offset(len, 0), p);
    final d = len * 0.35;
    canvas.drawLine(c - Offset(d, d), c + Offset(d, d), p);
    canvas.drawLine(c - Offset(-d, d), c + Offset(-d, d), p);
  }

  @override
  bool shouldRepaint(_RecapBackgroundPainter old) => false;
}

/// Tiny deterministic PRNG (xorshift32), same family as the stardust tiles.
class _Rng {
  _Rng(int seed) : _s = seed == 0 ? 0x9E3779B9 : (seed & 0xFFFFFFFF);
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
