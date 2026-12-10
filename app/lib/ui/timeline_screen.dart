import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../library/shelves.dart';
import '../stats/reading_log.dart';
import '../store/store.dart';
import '../theme.dart';
import 'library_screen.dart';
import 'stardust.dart';

/// The reading log: what you read, and when. A chronological timeline built
/// from read dates — every finished book, grouped by the month you finished
/// it, newest first. Discretion-safe like the rest of the library: books wear
/// their stardust spine here, the real cover waits behind a tap.
class TimelineScreen extends StatelessWidget {
  const TimelineScreen({super.key, required this.store});

  final MarginaliaStore store;

  static const _months = [
    '',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reading log')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final log = buildReadingLog(store.events, bookById: store.bookById);
          if (log.isEmpty) return _empty();

          final total = log.fold(0, (n, m) => n + m.count);
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            // One header slot at the top, then a block per month.
            itemCount: log.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(2, 6, 2, 2),
                  child: Text(
                    '$total book${total == 1 ? '' : 's'} · newest first',
                    style: const TextStyle(fontSize: 12.5, color: MPalette.inkSoft),
                  ),
                );
              }
              final month = log[i - 1];
              final prevYear = i >= 2 ? log[i - 2].year : null;
              return _MonthBlock(
                month: month,
                showYear: prevYear != month.year,
                store: store,
              );
            },
          );
        },
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(LucideIcons.calendarClock, size: 52, color: MPalette.inkSoft),
            SizedBox(height: 16),
            Text(
              'Finish a book and it lands here —\nyour year in reading, month by month.',
              textAlign: TextAlign.center,
              style: TextStyle(color: MPalette.inkSoft, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  static String monthName(int m) => _months[m];
}

class _MonthBlock extends StatelessWidget {
  const _MonthBlock({
    required this.month,
    required this.showYear,
    required this.store,
  });

  final LogMonth month;
  final bool showYear;
  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                showYear
                    ? '${TimelineScreen.monthName(month.month)} ${month.year}'
                    : TimelineScreen.monthName(month.month),
                style: const TextStyle(
                  fontFamily: 'Lora',
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: MPalette.ink,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${month.count}',
                style: const TextStyle(fontSize: 13, color: MPalette.inkSoft),
              ),
            ],
          ),
        ),
        for (final entry in month.entries)
          _LogRow(entry: entry, store: store),
      ],
    );
  }
}

/// One finished book on the timeline: its stardust spine, title/author,
/// rating if rated, and the day it was finished — tap for the full book.
class _LogRow extends StatelessWidget {
  const _LogRow({required this.entry, required this.store});

  final LogEntry entry;
  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    final book = entry.book;
    final day = entry.finishedAt.day;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showBookSheet(context, book, store),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Discretion-safe spine: genre colors, its own star pattern.
            SizedBox(
              width: 34,
              height: 50,
              child: StardustTile(
                seedText: book.title,
                themeText: book.genre ?? uncategorized,
                borderRadius: 7,
                child: Center(
                  child: Text(
                    book.title.isEmpty ? '' : book.title.substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      fontFamily: 'Lora',
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      shadows: [Shadow(color: Color(0x66000000), blurRadius: 6)],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Lora',
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    book.authorLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: MPalette.inkSoft),
                  ),
                  if (entry.rating > 0 || entry.isReread) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (entry.rating > 0) _Stars(rating: entry.rating),
                        if (entry.rating > 0 && entry.isReread)
                          const SizedBox(width: 8),
                        if (entry.isReread)
                          const Text(
                            'reread',
                            style: TextStyle(
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                              color: MPalette.inkSoft,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            // The day within the month header's month — "what I read when".
            Text(
              '$day',
              style: const TextStyle(
                fontFamily: 'Lora',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: MPalette.inkSoft,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A five-star rating: filled gold up to [rating], hairline outlines after.
/// The app stores ratings (Goodreads import) but has never shown them — the
/// log is the first place they surface.
class _Stars extends StatelessWidget {
  const _Stars({required this.rating});

  final int rating;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Padding(
            padding: const EdgeInsets.only(right: 1.5),
            child: Icon(
              i <= rating ? Icons.star : Icons.star_border,
              size: 14,
              color: i <= rating ? MPalette.gold : MPalette.line,
            ),
          ),
      ],
    );
  }
}
