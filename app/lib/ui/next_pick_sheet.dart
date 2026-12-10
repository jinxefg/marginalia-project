import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../library/next_pick.dart';
import '../models/models.dart';
import '../store/store.dart';
import '../theme.dart';
import 'library_screen.dart' show showBookSheet;
import 'stardust.dart';

/// "What should I read next?" — ask the stars to pick one book off the Want
/// to Read shelf. A short shuffle through the shelf, then a single book is
/// revealed with its stardust spine; from there you can open it, start reading
/// it, or shuffle again (which never lands on the same book twice).
Future<void> showNextPick(BuildContext context, MarginaliaStore store) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: MPalette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    // `context` (the Library screen) stays mounted after the sheet closes, so
    // "Open" / "Start reading" use it — the sheet's own context is defunct the
    // moment we pop.
    builder: (_) => _NextPickSheet(store: store, hostContext: context),
  );
}

class _NextPickSheet extends StatefulWidget {
  const _NextPickSheet({required this.store, required this.hostContext});

  final MarginaliaStore store;
  final BuildContext hostContext;

  @override
  State<_NextPickSheet> createState() => _NextPickSheetState();
}

class _NextPickSheetState extends State<_NextPickSheet> {
  final _rng = Random();

  /// The settled pick, once the shuffle finishes.
  Book? _pick;

  /// What the flicker is showing mid-shuffle (a book, cycling fast).
  Book? _flicker;

  /// True while the shuffle animation is running.
  bool _shuffling = true;

  Timer? _flickerTimer;
  Timer? _settleTimer;

  MarginaliaStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _run(avoid: null);
  }

  @override
  void dispose() {
    _flickerTimer?.cancel();
    _settleTimer?.cancel();
    super.dispose();
  }

  List<Book> get _shelf => toReadShelf(store.books);

  void _run({required Book? avoid}) {
    _flickerTimer?.cancel();
    _settleTimer?.cancel();

    final shelf = _shelf;
    final chosen = pickNext(shelf, avoid: avoid, random: _rng);
    if (chosen == null) {
      // Shelf emptied out from under us — nothing to pick.
      setState(() {
        _pick = null;
        _flicker = null;
        _shuffling = false;
      });
      return;
    }

    // One book flickers through the shelf, then settles on `chosen`. With a
    // single book there's nothing to flicker, so skip straight to the reveal.
    if (shelf.length <= 1) {
      setState(() {
        _shuffling = false;
        _flicker = null;
        _pick = chosen;
      });
      return;
    }

    setState(() {
      _shuffling = true;
      _pick = null;
      _flicker = shelf[_rng.nextInt(shelf.length)];
    });

    _flickerTimer = Timer.periodic(const Duration(milliseconds: 90), (_) {
      if (!mounted) return;
      setState(() => _flicker = shelf[_rng.nextInt(shelf.length)]);
    });

    _settleTimer = Timer(const Duration(milliseconds: 950), () {
      if (!mounted) return;
      _flickerTimer?.cancel();
      setState(() {
        _shuffling = false;
        _flicker = null;
        _pick = chosen;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.sparkles,
                    size: 18, color: MPalette.gold),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'What should I read next?',
                    style: TextStyle(
                      fontFamily: 'Lora',
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: MPalette.ink,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(LucideIcons.x,
                      size: 20, color: MPalette.inkSoft),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _body(),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_shuffling) {
      return _PickCard(
        book: _flicker,
        caption: 'Asking the stars…',
        dim: true,
      );
    }
    final pick = _pick;
    if (pick == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Text(
          'The to-read pile is empty — nothing to pick.',
          textAlign: TextAlign.center,
          style: TextStyle(color: MPalette.inkSoft),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _PickCard(book: pick, caption: 'Tonight, the stars say:'),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(LucideIcons.shuffle, size: 16),
                label: const Text('Shuffle again'),
                onPressed: () => _run(avoid: pick),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(LucideIcons.bookOpen, size: 16),
                label: const Text('Open'),
                onPressed: () {
                  final host = widget.hostContext;
                  Navigator.of(context).pop();
                  if (host.mounted) showBookSheet(host, pick, store);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          icon: const Icon(LucideIcons.bookMarked, size: 16),
          label: const Text('Start reading this'),
          onPressed: () async {
            final host = widget.hostContext;
            await store.setStatus(pick, BookStatus.reading);
            if (!context.mounted) return;
            Navigator.of(context).pop();
            if (host.mounted) {
              ScaffoldMessenger.of(host).showSnackBar(
                SnackBar(
                  content: Text('Started "${pick.title}". Happy reading ✨'),
                ),
              );
            }
          },
        ),
      ],
    );
  }
}

/// The revealed (or flickering) book: a stardust spine in its genre colors
/// alongside title, author, and genre. Mirrors the Currently-Reading card's
/// discretion rule — a star pattern, never a cover.
class _PickCard extends StatelessWidget {
  const _PickCard({required this.book, required this.caption, this.dim = false});

  final Book? book;
  final String caption;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final b = book;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          caption,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12.5, color: MPalette.inkSoft),
        ),
        const SizedBox(height: 12),
        Card(
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 56,
                  child: b == null
                      ? const ColoredBox(color: MPalette.line)
                      : StardustTile(
                          seedText: b.title,
                          themeText: b.genre ?? 'Uncategorized',
                          borderRadius: 0,
                          dim: dim,
                          child: Center(
                            child: Text(
                              b.title.isEmpty
                                  ? ''
                                  : b.title.substring(0, 1).toUpperCase(),
                              style: const TextStyle(
                                fontFamily: 'Lora',
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                                shadows: [
                                  Shadow(color: Color(0x66000000), blurRadius: 6),
                                ],
                              ),
                            ),
                          ),
                        ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          b?.title ?? '—',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Lora',
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            color: MPalette.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          b?.authorLine ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: MPalette.inkSoft,
                          ),
                        ),
                        if (b?.genre != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            b!.genre!,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: MPalette.accent,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
