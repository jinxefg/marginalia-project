import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../catalog/catalog.dart';
import '../catalog/enrich.dart';
import '../catalog/genres.dart';
import '../import/goodreads_csv.dart';
import '../library/shelf_browse.dart';
import '../library/shelves.dart';
import '../models/models.dart';
import '../stats/progress.dart';
import '../stats/reading_time.dart';
import '../store/store.dart';
import '../theme.dart';
import 'stardust.dart';

/// The library: Currently Reading up top as a rich list, then each shelf's
/// genres as a grid of small stardust squares you drill into (build 15,
/// Allysa: squares "with the words still on the color rather than rows" —
/// less chunky, less scrolling to find a shelf).
/// No book covers anywhere on this screen — covers live behind a tap,
/// on the book sheet (discretion rule).
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.store, required this.catalog});

  final MarginaliaStore store;
  final BookCatalog catalog;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _enriching = false;

  MarginaliaStore get store => widget.store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        actions: [
          IconButton(
            tooltip: 'Search, filter & sort a shelf',
            icon: const Icon(LucideIcons.search),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ShelfBrowseScreen(store: store),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              final missing =
                  store.books.where(MetadataEnricher.needsMeta).length;
              if (missing == 0) return const SizedBox.shrink();
              return IconButton(
                tooltip:
                    'Find covers, genres & page counts for $missing book${missing == 1 ? '' : 's'}',
                icon: _enriching
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.sparkles),
                onPressed: _enriching ? null : _enrichLibrary,
              );
            },
          ),
          IconButton(
            tooltip: 'Import Goodreads library (CSV export)',
            icon: const Icon(LucideIcons.upload),
            onPressed: () => _importGoodreads(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        // Both tab FABs coexist in the IndexedStack; default hero tags clash
        // the moment a route is pushed.
        heroTag: 'fab-add-book',
        onPressed: () => _openAddBook(context),
        icon: const Icon(LucideIcons.plus),
        label: const Text('Add book'),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          if (store.books.isEmpty) return _emptyLibrary(context);
          final reading = genreSections(
            store.books.where((b) => b.status == BookStatus.reading),
          ).expand((s) => s.books).toList();
          final dnf = genreSections(
            store.books.where((b) => b.status == BookStatus.dnf),
          ).expand((s) => s.books).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              _sectionHeader('Currently Reading', reading.length),
              if (reading.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Nothing on the go. Open a book and mark it "Reading".',
                    style: TextStyle(color: MPalette.inkSoft),
                  ),
                ),
              for (final b in reading) ...[
                _ReadingCard(book: b, store: store),
                const SizedBox(height: 10),
              ],
              _ShelfGenreGrid(
                store: store,
                status: BookStatus.finished,
                title: 'Read',
              ),
              _ShelfGenreGrid(
                store: store,
                status: BookStatus.wantToRead,
                title: 'Want to Read',
              ),
              if (dnf.isNotEmpty) ...[
                _sectionHeader('Did Not Finish', dnf.length),
                for (final b in dnf) _BookRow(book: b, store: store),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _sectionHeader(String title, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Lora',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: MPalette.ink,
            ),
          ),
          const SizedBox(width: 8),
          if (count > 0)
            Text(
              '$count',
              style: const TextStyle(fontSize: 13, color: MPalette.inkSoft),
            ),
        ],
      ),
    );
  }

  Widget _emptyLibrary(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.bookOpen, size: 56, color: MPalette.inkSoft),
            const SizedBox(height: 16),
            const Text(
              'No books yet.\nAdd one by search, import your Goodreads library,\nor import Kindle highlights from the Quotes tab.',
              textAlign: TextAlign.center,
              style: TextStyle(color: MPalette.inkSoft, height: 1.5),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => _importGoodreads(context),
              icon: const Icon(LucideIcons.upload, size: 18),
              label: const Text('Import Goodreads CSV'),
            ),
          ],
        ),
      ),
    );
  }

  /// Fill covers, page counts, and genres for every book missing any of
  /// them — Open Library (the Internet Archive's catalog) + Google Books.
  /// Misses just stay as they are; a re-run only retries those.
  Future<void> _enrichLibrary() async {
    final targets = store.books.where(MetadataEnricher.needsMeta).toList();
    if (targets.isEmpty) return;
    setState(() => _enriching = true);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Looking up covers, genres & page counts for ${targets.length} '
          'book${targets.length == 1 ? '' : 's'}…',
        ),
      ),
    );
    final enricher = MetadataEnricher();
    var covers = 0, genres = 0, pages = 0;
    // Small batches: fast enough for a few hundred books, polite to both APIs.
    for (var i = 0; i < targets.length; i += 4) {
      final batch = targets.skip(i).take(4).toList();
      final metas = await Future.wait(batch.map(enricher.lookup));
      for (var j = 0; j < batch.length; j++) {
        final b = batch[j];
        final m = metas[j];
        if (m.coverUrl != null && b.coverUrl == null) covers++;
        if (m.pageCount != null && b.pageCount == null) pages++;
        if (m.genre != null && b.genre == null) genres++;
        await store.fillMeta(
          b,
          coverUrl: m.coverUrl,
          pageCount: m.pageCount,
          genre: m.genre,
        );
      }
    }
    if (mounted) setState(() => _enriching = false);
    final found = <String>[
      if (covers > 0) '$covers cover${covers == 1 ? '' : 's'}',
      if (genres > 0) '$genres genre${genres == 1 ? '' : 's'}',
      if (pages > 0) '$pages page count${pages == 1 ? '' : 's'}',
    ];
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          found.isEmpty
              ? 'The catalogs had nothing new for these — details can be '
                    'set from each book\'s page.'
              : 'Found ${found.join(', ')}.',
        ),
      ),
    );
  }

  Future<void> _importGoodreads(BuildContext context) async {
    const typeGroup = XTypeGroup(
      label: 'Goodreads export',
      extensions: ['csv'],
    );
    final file = await openFile(acceptedTypeGroups: const [typeGroup]);
    if (file == null || !context.mounted) return;

    final String raw;
    try {
      raw = await file.readAsString();
    } on Exception {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't read that file.")),
        );
      }
      return;
    }
    final items = parseGoodreadsCsv(raw);
    if (items.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No books found — is that a Goodreads library export? '
              '(goodreads.com → My Books → Import and export)',
            ),
          ),
        );
      }
      return;
    }
    final (added, updated, notesAdded) = await store.importGoodreadsBooks(
      items,
    );
    if (context.mounted) {
      final msg = added == 0 && updated == 0 && notesAdded == 0
          ? 'Everything in that export is already in your library.'
          : 'Imported $added book${added == 1 ? '' : 's'}'
                '${updated > 0 ? ', updated $updated already here' : ''}'
                '${notesAdded > 0 ? ', saved $notesAdded review${notesAdded == 1 ? '' : 's'}/notes' : ''}.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  void _openAddBook(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddBookSheet(store: store, catalog: widget.catalog),
    );
  }
}

/// One shelf's genres: section header + a grid of small stardust squares,
/// one per genre, ordered by popularity (most books first), Uncategorized
/// last. A grid instead of full-width rows: the whole shelf is visible in
/// a glance or two instead of a scroll.
class _ShelfGenreGrid extends StatelessWidget {
  const _ShelfGenreGrid({
    required this.store,
    required this.status,
    required this.title,
  });

  final MarginaliaStore store;
  final BookStatus status;
  final String title;

  @override
  Widget build(BuildContext context) {
    final sections = genreSections(
      store.books.where((b) => b.status == status),
    );
    final total = sections.fold(0, (n, s) => n + s.books.length);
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
                title,
                style: const TextStyle(
                  fontFamily: 'Lora',
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: MPalette.ink,
                ),
              ),
              const SizedBox(width: 8),
              if (total > 0)
                Text(
                  '$total',
                  style: const TextStyle(fontSize: 13, color: MPalette.inkSoft),
                ),
              const Spacer(),
              if (total > 0)
                IconButton(
                  tooltip: 'Search & sort $title',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(LucideIcons.listFilter, size: 18,
                      color: MPalette.inkSoft),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ShelfBrowseScreen(
                        store: store,
                        initialStatus: status,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (sections.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              status == BookStatus.finished
                  ? 'No finished books yet — they land here.'
                  : 'The to-read pile is empty — a rare and suspicious state.',
              style: const TextStyle(color: MPalette.inkSoft),
            ),
          ),
        if (sections.isNotEmpty)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 112,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: sections.length,
            itemBuilder: (context, i) {
              final s = sections[i];
              return _GenreSquare(
                genre: s.genre,
                count: s.books.length,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => GenreBooksScreen(
                      store: store,
                      status: status,
                      shelfTitle: title,
                      genre: s.genre,
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// A small square of the genre's stardust with the name typeset on the
/// color — the album-cover read, several to a row.
class _GenreSquare extends StatelessWidget {
  const _GenreSquare({
    required this.genre,
    required this.count,
    required this.onTap,
  });

  final String genre;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: StardustTile(
          seedText: genre,
          borderRadius: 12,
          dim: true,
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Spacer(),
                Text(
                  genre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Lora',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                    color: Colors.white,
                    shadows: [
                      Shadow(color: Color(0x66000000), blurRadius: 6),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$count book${count == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xE6FFFFFF),
                    shadows: [
                      Shadow(color: Color(0x66000000), blurRadius: 6),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Drill-in: the books of one genre on one shelf. Still cover-free —
/// titles and authors only, covers wait behind the tap.
class GenreBooksScreen extends StatelessWidget {
  const GenreBooksScreen({
    super.key,
    required this.store,
    required this.status,
    required this.shelfTitle,
    required this.genre,
  });

  final MarginaliaStore store;
  final BookStatus status;
  final String shelfTitle;
  final String genre;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(genre, style: const TextStyle(fontSize: 22))),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final books =
              store.books
                  .where(
                    (b) =>
                        b.status == status &&
                        (b.genre ?? uncategorized) == genre,
                  )
                  .toList()
                ..sort(
                  (a, b) =>
                      a.title.toLowerCase().compareTo(b.title.toLowerCase()),
                );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              SizedBox(
                height: 88,
                child: StardustTile(
                  seedText: genre,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Text(
                        '$shelfTitle · ${books.length} book${books.length == 1 ? '' : 's'}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: Colors.white,
                          shadows: [
                            Shadow(color: Color(0x66000000), blurRadius: 6),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final b in books) _BookRow(book: b, store: store),
            ],
          );
        },
      ),
    );
  }
}

/// Search, filter, and sort within one shelf (Allysa, 2026-07-12). One
/// screen: pick a shelf, type to search title/author, filter to a genre, and
/// order by title, author, rating, when you read it, or when you added it —
/// the tools that make a 492-book Read shelf actually browsable.
class ShelfBrowseScreen extends StatefulWidget {
  const ShelfBrowseScreen({super.key, required this.store, this.initialStatus});

  final MarginaliaStore store;
  final BookStatus? initialStatus;

  @override
  State<ShelfBrowseScreen> createState() => _ShelfBrowseScreenState();
}

class _ShelfBrowseScreenState extends State<ShelfBrowseScreen> {
  final _search = TextEditingController();
  late BookStatus _status = widget.initialStatus ?? BookStatus.finished;
  String _query = '';
  String? _genre; // null = all genres
  ShelfSort _sort = ShelfSort.titleAsc;

  MarginaliaStore get store => widget.store;

  static const _shelfLabels = {
    BookStatus.reading: 'Reading',
    BookStatus.finished: 'Read',
    BookStatus.wantToRead: 'Want to Read',
    BookStatus.dnf: 'Did Not Finish',
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _selectShelf(BookStatus status) {
    setState(() {
      _status = status;
      _genre = null; // genres differ per shelf; a stale filter would hide all
      // Read defaults to "recently read"; other shelves have no read date.
      if (_sort == ShelfSort.dateReadDesc && status != BookStatus.finished) {
        _sort = ShelfSort.titleAsc;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Browse', style: TextStyle(fontSize: 22))),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final shelfBooks =
              store.books.where((b) => b.status == _status).toList();
          final genres = shelfGenres(shelfBooks);
          // A filter pointing at a genre this shelf no longer has → clear it.
          final activeGenre =
              (_genre != null && genres.contains(_genre)) ? _genre : null;
          final entries = [
            for (final b in shelfBooks)
              BrowseEntry(
                b,
                rating: store.ratingOf(b.id),
                finishedAt: store.finishedAtOf(b.id),
                addedAt: store.addedAtOf(b.id),
              ),
          ];
          final results = browseShelf(
            entries,
            query: _query,
            genre: activeGenre,
            sort: _sort,
          );

          return Column(
            children: [
              _shelfSelector(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search title or author',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(LucideIcons.x, size: 18),
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                          ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Row(
                  children: [
                    Expanded(child: _sortDropdown()),
                    const SizedBox(width: 12),
                    Expanded(child: _genreDropdown(genres, activeGenre)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${results.length} book${results.length == 1 ? '' : 's'}',
                    style: const TextStyle(fontSize: 12, color: MPalette.inkSoft),
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: results.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                            shelfBooks.isEmpty
                                ? 'Nothing on this shelf yet.'
                                : 'No books match — try a different search or filter.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: MPalette.inkSoft),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                        itemCount: results.length,
                        itemBuilder: (context, i) =>
                            _BookRow(book: results[i], store: store),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _shelfSelector() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          for (final entry in _shelfLabels.entries) ...[
            ChoiceChip(
              label: Text(entry.value),
              selected: _status == entry.key,
              onSelected: (_) => _selectShelf(entry.key),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _sortDropdown() {
    // Read-date sort is only offered on the Read shelf — nowhere else has one.
    final options = [
      for (final s in ShelfSort.values)
        if (s != ShelfSort.dateReadDesc || _status == BookStatus.finished) s,
    ];
    return InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Sort',
        isDense: true,
        border: OutlineInputBorder(),
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<ShelfSort>(
          value: _sort,
          isExpanded: true,
          isDense: true,
          onChanged: (v) => setState(() => _sort = v ?? _sort),
          items: [
            for (final s in options)
              DropdownMenuItem(value: s, child: Text(s.label)),
          ],
        ),
      ),
    );
  }

  Widget _genreDropdown(List<String> genres, String? activeGenre) {
    return InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Genre',
        isDense: true,
        border: OutlineInputBorder(),
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: activeGenre,
          isExpanded: true,
          isDense: true,
          onChanged: (v) => setState(() => _genre = v),
          items: [
            const DropdownMenuItem(value: null, child: Text('All genres')),
            for (final g in genres)
              DropdownMenuItem(value: g, child: Text(g, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}

/// A discreet book row: title + author, no cover.
class _BookRow extends StatelessWidget {
  const _BookRow({required this.book, required this.store});

  final Book book;
  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(
        book.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontFamily: 'Lora',
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        book.authorLine,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13, color: MPalette.inkSoft),
      ),
      trailing: const Icon(
        LucideIcons.chevronRight,
        size: 18,
        color: MPalette.inkSoft,
      ),
      onTap: () => showBookSheet(context, book, store),
    );
  }
}

/// Currently Reading gets the rich treatment: a stardust spine in the
/// book's genre colors (its own star pattern — discretion-safe, no cover),
/// title/author, margins so far, a progress bar when the page count is
/// known, and a gold quick-log button.
class _ReadingCard extends StatelessWidget {
  const _ReadingCard({required this.book, required this.store});

  final Book book;
  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    final notes = store.notesForBook(book.id).length;
    final quotes = store.quotes.where((q) => q.bookId == book.id).length;
    final pages = pagesLoggedForBook(store.events, book.id);
    final total = book.pageCount;
    final progress = readingProgress(pageCount: total, pagesLogged: pages);
    final detail = [
      if (book.genre != null) book.genre!,
      if (quotes > 0) '$quotes quote${quotes == 1 ? '' : 's'}',
      if (notes > 0) '$notes note${notes == 1 ? '' : 's'}',
    ].join(' · ');
    final left = timeLeft(pageCount: total, pagesLogged: pages);
    final progressLine = progress != null
        ? '$pages of $total · ${(progress * 100).round()}%'
              '${left != null ? ' · $left' : ''}'
        : (pages > 0 ? '$pages pages logged so far' : null);

    // A book lying open on the nightstand: its stardust spine runs the full
    // left edge of the card (genre colors, star pattern all its own), and
    // the quick action says what it does in words — the timer glyph read as
    // a status and confused more than it helped (Allysa, 2026-07-10).
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showBookSheet(context, book, store),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 46,
                child: StardustTile(
                  seedText: book.title,
                  themeText: book.genre ?? uncategorized,
                  borderRadius: 0,
                  child: Center(
                    child: Text(
                      book.title.isEmpty
                          ? ''
                          : book.title.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        fontFamily: 'Lora',
                        fontSize: 20,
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
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Lora',
                          fontSize: 17.5,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        book.authorLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: MPalette.inkSoft,
                        ),
                      ),
                      if (progress != null) ...[
                        const SizedBox(height: 9),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 5,
                            backgroundColor: MPalette.line,
                            color: MPalette.accent,
                          ),
                        ),
                      ],
                      if (progressLine != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          progressLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: MPalette.inkSoft,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (detail.isNotEmpty)
                            Expanded(
                              child: Text(
                                detail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: MPalette.inkSoft,
                                ),
                              ),
                            )
                          else
                            const Spacer(),
                          const SizedBox(width: 8),
                          // Gold quick-log, now in words.
                          Material(
                            color: MPalette.gold.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () =>
                                  updateProgressSheet(context, book, store),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.plus,
                                      size: 15,
                                      color: MPalette.goldDeep,
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      'Log pages',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: MPalette.goldDeep,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void showBookSheet(BuildContext context, Book book, MarginaliaStore store) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => BookSheet(book: book, store: store),
  );
}

/// Update where you are in a book. When the page count is known you drag a
/// slider to your current page (the natural "I'm on page 240 now") and we log
/// the forward delta as a reading session; with no page count it falls back to
/// the old "pages read this session" number. Either way one `sessionLogged`
/// event lands, so streaks/stats/the progress bar all move from the same
/// source of truth.
Future<void> updateProgressSheet(
  BuildContext context,
  Book book,
  MarginaliaStore store,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ProgressSheet(book: book, store: store),
  );
}

class _ProgressSheet extends StatefulWidget {
  const _ProgressSheet({required this.book, required this.store});

  final Book book;
  final MarginaliaStore store;

  @override
  State<_ProgressSheet> createState() => _ProgressSheetState();
}

class _ProgressSheetState extends State<_ProgressSheet> {
  final _manual = TextEditingController();

  /// Absolute current-page the slider points at. Only meaningful when the
  /// book has a page count; starts where you already are.
  late int _target;

  int get _logged => pagesLoggedForBook(widget.store.events, widget.book.id);

  @override
  void initState() {
    super.initState();
    final total = widget.book.pageCount;
    _target = total == null ? _logged : _logged.clamp(0, total);
  }

  @override
  void dispose() {
    _manual.dispose();
    super.dispose();
  }

  Future<void> _logPages(int pages) async {
    if (pages <= 0) {
      Navigator.pop(context);
      return;
    }
    await widget.store.logSession(widget.book, pages);
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Logged $pages page${pages == 1 ? '' : 's'}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.book.pageCount;
    final logged = _logged;
    // Slider only when there's forward room to it; otherwise the numeric path.
    final canSlide = total != null && total > 0 && logged < total;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            canSlide ? 'Update progress' : 'Log a session',
            style: const TextStyle(
              fontFamily: 'Lora',
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.book.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13.5, color: MPalette.inkSoft),
          ),
          const SizedBox(height: 18),
          if (canSlide) ..._sliderBody(total) else ..._manualBody(),
        ],
      ),
    );
  }

  List<Widget> _sliderBody(int total) {
    final delta = forwardDeltaTo(pagesLogged: _logged, targetPage: _target);
    final pct = ((_target / total) * 100).round();
    final left = timeLeft(pageCount: total, pagesLogged: _target);
    return [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Page $_target of $total · $pct%',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: MPalette.ink,
            ),
          ),
          if (left != null)
            Text(left,
                style: const TextStyle(fontSize: 12.5, color: MPalette.inkSoft)),
        ],
      ),
      Slider(
        value: _target.toDouble(),
        min: 0,
        max: total.toDouble(),
        divisions: total,
        label: '$_target',
        activeColor: MPalette.accent,
        onChanged: (v) => setState(() => _target = v.round()),
      ),
      Text(
        delta > 0
            ? 'Logs $delta page${delta == 1 ? '' : 's'} read'
            : 'Drag past page $_logged to log a session',
        style: const TextStyle(fontSize: 12.5, color: MPalette.inkSoft),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: delta > 0 ? () => _logPages(delta) : null,
            child: const Text('Update'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _manualBody() {
    final total = widget.book.pageCount;
    return [
      if (total != null && total > 0)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            'All $total pages logged — add more below, or mark it read.',
            style: const TextStyle(fontSize: 12.5, color: MPalette.inkSoft),
          ),
        ),
      TextField(
        controller: _manual,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Pages read this session'),
        onSubmitted: (_) => _logPages(int.tryParse(_manual.text.trim()) ?? 0),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: () => _logPages(int.tryParse(_manual.text.trim()) ?? 0),
            child: const Text('Log'),
          ),
        ],
      ),
    ];
  }
}

class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.url,
    this.title,
    this.width = 44,
    this.expand = false,
  });

  final String? url;

  /// Shown typeset on the placeholder when there's no cover image.
  final String? title;
  final double width;

  /// Fill the parent instead of a fixed [width].
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final w = expand ? null : width;
    final h = expand ? null : width * 1.5;
    final placeholder = Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: MPalette.surface,
        border: Border.all(color: MPalette.line),
        borderRadius: BorderRadius.circular(6),
      ),
      child: title == null || !expand
          ? Icon(
              LucideIcons.book,
              size: (expand ? 24 : width * 0.5),
              color: MPalette.inkSoft,
            )
          : Padding(
              padding: const EdgeInsets.all(8),
              child: Center(
                child: Text(
                  title!,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Lora',
                    fontSize: 12,
                    height: 1.3,
                    color: MPalette.inkSoft,
                  ),
                ),
              ),
            ),
    );
    if (url == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.network(
        url!,
        width: w,
        height: h,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }
}

/// Book detail sheet: the one place the cover shows. Change status/genre,
/// log a session, keep notes.
class BookSheet extends StatelessWidget {
  const BookSheet({super.key, required this.book, required this.store});

  final Book book;
  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              final notes = store.notesForBook(book.id);
              final rating = store.ratingOf(book.id);
              final review = store.reviewOf(book.id);
              final quoteCount = store.quotes
                  .where((q) => q.bookId == book.id)
                  .length;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BookCover(url: book.coverUrl, width: 72),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              book.title,
                              style: const TextStyle(
                                fontFamily: 'Lora',
                                fontSize: 19,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              book.authorLine,
                              style: const TextStyle(color: MPalette.inkSoft),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                if (book.pageCount != null)
                                  '${book.pageCount} pages'
                                      '${timeToRead(book.pageCount) != null ? ' · ${timeToRead(book.pageCount)}' : ''}',
                                if (quoteCount > 0)
                                  '$quoteCount quote${quoteCount == 1 ? '' : 's'} saved',
                              ].join(' · '),
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: MPalette.inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  // Four segments can outgrow a narrow phone; scale down
                  // rather than overflow.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SegmentedButton<BookStatus>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        padding: WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 10),
                        ),
                      ),
                      segments: const [
                        ButtonSegment(
                          value: BookStatus.wantToRead,
                          label: Text('To read'),
                        ),
                        ButtonSegment(
                          value: BookStatus.reading,
                          label: Text('Reading'),
                        ),
                        ButtonSegment(
                          value: BookStatus.finished,
                          label: Text('Finished'),
                        ),
                        ButtonSegment(
                          value: BookStatus.dnf,
                          label: Text('DNF'),
                        ),
                      ],
                      selected: {book.status},
                      onSelectionChanged: (s) => store.setStatus(book, s.first),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text(
                        'Genre',
                        style: TextStyle(color: MPalette.inkSoft),
                      ),
                      const SizedBox(width: 10),
                      ActionChip(
                        label: Text(book.genre ?? 'Set a genre'),
                        avatar: Icon(
                          book.genre == null
                              ? LucideIcons.plus
                              : LucideIcons.bookMarked,
                          size: 16,
                          color: MPalette.accentDeep,
                        ),
                        onPressed: () => _pickGenre(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => updateProgressSheet(context, book, store),
                    icon: const Icon(LucideIcons.plus, size: 18),
                    label: const Text('Log pages read'),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Text(
                        'Rating',
                        style: TextStyle(color: MPalette.inkSoft),
                      ),
                      const SizedBox(width: 10),
                      _StarRating(
                        rating: rating,
                        onRate: (r) => store.rateBook(book, r),
                      ),
                      if (rating > 0) ...[
                        const Spacer(),
                        TextButton(
                          onPressed: () => store.rateBook(book, 0),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: MPalette.inkSoft,
                          ),
                          child: const Text('Clear'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Quick review',
                          style: TextStyle(
                            fontFamily: 'Lora',
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _editReview(context),
                        icon: Icon(
                          review.isEmpty
                              ? LucideIcons.plus
                              : LucideIcons.pencilLine,
                          size: 18,
                        ),
                        label: Text(review.isEmpty ? 'Add' : 'Edit'),
                      ),
                    ],
                  ),
                  if (review.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 2, bottom: 6),
                      child: Text(
                        'No quick take yet — a line or two on how it landed.',
                        style: TextStyle(color: MPalette.inkSoft),
                      ),
                    )
                  else
                    _QuickReviewCard(
                      review: review,
                      onEdit: () => _editReview(context),
                      onClear: () => store.setReview(book, ''),
                    ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Notes',
                          style: TextStyle(
                            fontFamily: 'Lora',
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _editNote(context),
                        icon: const Icon(LucideIcons.plus, size: 18),
                        label: const Text('Add note'),
                      ),
                    ],
                  ),
                  if (notes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 2, bottom: 6),
                      child: Text(
                        'Nothing in the margins of this one yet.',
                        style: TextStyle(color: MPalette.inkSoft),
                      ),
                    ),
                  for (final n in notes) ...[
                    _NoteCard(
                      note: n,
                      onEdit: () => _editNote(context, note: n),
                      onDelete: () => store.deleteNote(n),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 8),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _pickGenre(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => GenrePickerSheet(store: store, book: book),
    );
  }

  Future<void> _editNote(BuildContext context, {Note? note}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => NoteSheet(store: store, book: book, note: note),
    );
  }

  Future<void> _editReview(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => QuickReviewSheet(store: store, book: book),
    );
  }
}

/// A row of five tappable stars. Gold = rated, faint = empty; tap a star to
/// set that rating. Clearing is a separate affordance (the "Clear" button on
/// the book sheet) so a tap can't be an accidental wipe.
class _StarRating extends StatelessWidget {
  const _StarRating({required this.rating, required this.onRate});

  final int rating;
  final ValueChanged<int> onRate;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            constraints: const BoxConstraints(),
            tooltip: '$i star${i == 1 ? '' : 's'}',
            onPressed: () => onRate(i),
            icon: Icon(
              i <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 28,
              color: i <= rating
                  ? MPalette.gold
                  : MPalette.inkSoft.withValues(alpha: 0.4),
            ),
          ),
      ],
    );
  }
}

/// The saved quick review on a book — serif and italic so it reads as a
/// voice, distinct from the plainer notes below it.
class _QuickReviewCard extends StatelessWidget {
  const _QuickReviewCard({
    required this.review,
    required this.onEdit,
    required this.onClear,
  });

  final String review;
  final VoidCallback onEdit;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              review,
              style: const TextStyle(
                fontFamily: 'Lora',
                fontStyle: FontStyle.italic,
                height: 1.45,
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Edit',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    LucideIcons.pencilLine,
                    size: 18,
                    color: MPalette.inkSoft,
                  ),
                  onPressed: onEdit,
                ),
                IconButton(
                  tooltip: 'Clear',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 18,
                    color: MPalette.inkSoft,
                  ),
                  onPressed: onClear,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Pick (or type) a genre for a book. Choices are the canonical list plus
/// any genre already shelved in the library, so custom shelves stay one tap.
class GenrePickerSheet extends StatefulWidget {
  const GenrePickerSheet({super.key, required this.store, required this.book});

  final MarginaliaStore store;
  final Book book;

  @override
  State<GenrePickerSheet> createState() => _GenrePickerSheetState();
}

class _GenrePickerSheetState extends State<GenrePickerSheet> {
  final _custom = TextEditingController();

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  Future<void> _set(String? genre) async {
    await widget.store.setGenre(widget.book, genre);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final inLibrary = {
      for (final b in widget.store.books)
        if (b.genre != null) b.genre!,
    };
    final options = [
      ...kGenres,
      ...(inLibrary.difference(kGenres.toSet()).toList()..sort()),
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Genre',
              style: TextStyle(
                fontFamily: 'Lora',
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.book.title,
              style: const TextStyle(color: MPalette.inkSoft),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in options)
                  ChoiceChip(
                    label: Text(g),
                    selected: widget.book.genre == g,
                    onSelected: (_) => _set(g),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _custom,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      hintText: 'Or type your own…',
                    ),
                    onSubmitted: (v) => _set(v),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => _set(_custom.text),
                  child: const Text('Set'),
                ),
              ],
            ),
            if (widget.book.genre != null) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => _set(null),
                icon: const Icon(LucideIcons.x, size: 18),
                label: const Text('Remove genre'),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.note,
    required this.onEdit,
    required this.onDelete,
  });

  final Note note;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final when = MaterialLocalizations.of(
      context,
    ).formatMediumDate(note.createdAt);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(note.text, style: const TextStyle(height: 1.45)),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    note.source == Sources.goodreads
                        ? '$when · from Goodreads'
                        : when,
                    style: const TextStyle(
                      fontSize: 12,
                      color: MPalette.inkSoft,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Edit',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    LucideIcons.pencilLine,
                    size: 18,
                    color: MPalette.inkSoft,
                  ),
                  onPressed: onEdit,
                ),
                IconButton(
                  tooltip: 'Delete',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 18,
                    color: MPalette.inkSoft,
                  ),
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Write or edit a note on a book.
class NoteSheet extends StatefulWidget {
  const NoteSheet({
    super.key,
    required this.store,
    required this.book,
    this.note,
  });

  final MarginaliaStore store;
  final Book book;

  /// Editing an existing note when set; writing a new one when null.
  final Note? note;

  @override
  State<NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<NoteSheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.note?.text ?? '',
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    if (widget.note == null) {
      await widget.store.addNote(bookId: widget.book.id, text: text);
    } else {
      await widget.store.updateNote(widget.note!, text);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.note == null ? 'Add a note' : 'Edit note',
              style: const TextStyle(
                fontFamily: 'Lora',
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.book.title,
              style: const TextStyle(color: MPalette.inkSoft),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _text,
              autofocus: true,
              maxLines: 8,
              minLines: 4,
              decoration: const InputDecoration(
                hintText: 'Thoughts, reactions, things worth remembering…',
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(onPressed: _save, child: const Text('Save')),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Write or edit a book's quick review — one short free-text take. Unlike
/// notes (a list), a book has exactly one review; saving replaces it, and an
/// emptied field clears it.
class QuickReviewSheet extends StatefulWidget {
  const QuickReviewSheet({
    super.key,
    required this.store,
    required this.book,
  });

  final MarginaliaStore store;
  final Book book;

  @override
  State<QuickReviewSheet> createState() => _QuickReviewSheetState();
}

class _QuickReviewSheetState extends State<QuickReviewSheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.store.reviewOf(widget.book.id),
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.store.setReview(widget.book, _text.text);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Quick review',
              style: TextStyle(
                fontFamily: 'Lora',
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.book.title,
              style: const TextStyle(color: MPalette.inkSoft),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _text,
              autofocus: true,
              maxLines: 6,
              minLines: 3,
              decoration: const InputDecoration(
                hintText: 'A line or two — how did it land?',
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(onPressed: _save, child: const Text('Save')),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Search the catalog and add a result to the library. Search results are
/// the catalog's, not her shelf — covers here are fine (and help pick the
/// right edition).
class AddBookSheet extends StatefulWidget {
  const AddBookSheet({super.key, required this.store, required this.catalog});

  final MarginaliaStore store;
  final BookCatalog catalog;

  @override
  State<AddBookSheet> createState() => _AddBookSheetState();
}

class _AddBookSheetState extends State<AddBookSheet> {
  final _controller = TextEditingController();
  List<CatalogBook> _results = const [];
  bool _searching = false;
  String? _error;

  Future<void> _search() async {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await widget.catalog.search(q);
      if (mounted) setState(() => _results = results);
    } on Exception {
      if (mounted) {
        setState(
          () => _error = 'Search failed — check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _add(CatalogBook cb) async {
    await widget.store.addBook(
      Book(
        id: newId(),
        title: cb.title,
        authors: cb.authors,
        isbn13: cb.isbn13,
        coverUrl: cb.coverUrl,
        pageCount: cb.pageCount,
        genre: cb.genre,
        source: Sources.catalog,
      ),
    );
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Added "${cb.title}"')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TextField(
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  hintText: 'Search by title, author, or ISBN',
                  prefixIcon: const Icon(LucideIcons.search, size: 20),
                  suffixIcon: IconButton(
                    icon: const Icon(LucideIcons.arrowRight),
                    onPressed: _search,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_searching) const LinearProgressIndicator(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: MPalette.accentDeep),
                  ),
                ),
              Expanded(
                child: ListView.separated(
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final cb = _results[i];
                    return ListTile(
                      leading: BookCover(url: cb.coverUrl, width: 36),
                      title: Text(
                        cb.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          cb.authorLine,
                          if (cb.genre != null) cb.genre!,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(LucideIcons.bookPlus),
                      onTap: () => _add(cb),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
