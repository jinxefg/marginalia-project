import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../catalog/catalog.dart';
import '../catalog/genre_lookup.dart';
import '../catalog/genres.dart';
import '../import/goodreads_csv.dart';
import '../models/models.dart';
import '../store/store.dart';
import '../theme.dart';

/// The library: one tab per Goodreads-style shelf (status), and inside each
/// shelf the books grouped by genre with a cover-forward grid.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.store, required this.catalog});

  final MarginaliaStore store;
  final BookCatalog catalog;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _autoTagging = false;

  MarginaliaStore get store => widget.store;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Library'),
          actions: [
            ListenableBuilder(
              listenable: store,
              builder: (context, _) {
                final untagged = store.books.where((b) => b.genre == null).length;
                if (untagged == 0) return const SizedBox.shrink();
                return IconButton(
                  tooltip: 'Find genres for $untagged book${untagged == 1 ? '' : 's'}',
                  icon: _autoTagging
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome_outlined),
                  onPressed: _autoTagging ? null : _autoTagGenres,
                );
              },
            ),
            IconButton(
              tooltip: 'Import Goodreads library (CSV export)',
              icon: const Icon(Icons.upload_file_outlined),
              onPressed: () => _importGoodreads(context),
            ),
          ],
          bottom: TabBar(
            labelStyle: const TextStyle(fontWeight: FontWeight.w600),
            tabs: [
              for (final s in _shelves)
                Tab(
                  child: ListenableBuilder(
                    listenable: store,
                    builder: (context, _) {
                      final n = store.books.where((b) => b.status == s.status).length;
                      return Text(n == 0 ? s.label : '${s.label} · $n');
                    },
                  ),
                ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openAddBook(context),
          icon: const Icon(Icons.add),
          label: const Text('Add book'),
        ),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            if (store.books.isEmpty) return _emptyLibrary(context);
            return TabBarView(
              children: [
                for (final s in _shelves)
                  _ShelfView(
                    store: store,
                    status: s.status,
                    emptyHint: s.emptyHint,
                  ),
              ],
            );
          },
        ),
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
            const Icon(Icons.menu_book_outlined, size: 56, color: MPalette.inkSoft),
            const SizedBox(height: 16),
            const Text(
              'No books yet.\nAdd one by search, import your Goodreads library,\nor import Kindle highlights from the Quotes tab.',
              textAlign: TextAlign.center,
              style: TextStyle(color: MPalette.inkSoft, height: 1.5),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => _importGoodreads(context),
              icon: const Icon(Icons.upload_file_outlined),
              label: const Text('Import Goodreads CSV'),
            ),
          ],
        ),
      ),
    );
  }

  /// Look up a genre for every uncategorized book. Catalog misses just stay
  /// uncategorized; a re-run only retries those.
  Future<void> _autoTagGenres() async {
    final targets = store.books.where((b) => b.genre == null).toList();
    if (targets.isEmpty) return;
    setState(() => _autoTagging = true);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(
      content: Text('Looking up genres for ${targets.length} book${targets.length == 1 ? '' : 's'}…'),
    ));
    final lookup = GenreLookup();
    var tagged = 0;
    // Small batches: fast enough for a few hundred books, polite to both APIs.
    for (var i = 0; i < targets.length; i += 4) {
      final batch = targets.skip(i).take(4).toList();
      final genres = await Future.wait(batch.map(lookup.lookup));
      for (var j = 0; j < batch.length; j++) {
        if (genres[j] != null) {
          await store.setGenre(batch[j], genres[j]);
          tagged++;
        }
      }
    }
    if (mounted) setState(() => _autoTagging = false);
    messenger.showSnackBar(SnackBar(
      content: Text(
        tagged == targets.length
            ? 'Done — found genres for all $tagged.'
            : 'Found genres for $tagged of ${targets.length}. '
                'The rest stay in Uncategorized — set them from the book page.',
      ),
    ));
  }

  Future<void> _importGoodreads(BuildContext context) async {
    const typeGroup = XTypeGroup(label: 'Goodreads export', extensions: ['csv']);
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
    final (added, updated, notesAdded) = await store.importGoodreadsBooks(items);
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

class _Shelf {
  const _Shelf(this.status, this.label, this.emptyHint);
  final BookStatus status;
  final String label;
  final String emptyHint;
}

const _shelves = [
  _Shelf(BookStatus.reading, 'Reading', 'Nothing on the go.\nOpen a book and mark it "Reading".'),
  _Shelf(BookStatus.wantToRead, 'To read', 'The to-read pile is empty —\na rare and suspicious state.'),
  _Shelf(BookStatus.finished, 'Read', 'No finished books yet.\nThey land here when you mark one "Finished".'),
];

/// One status shelf: its books grouped into genre sections.
class _ShelfView extends StatelessWidget {
  const _ShelfView({required this.store, required this.status, required this.emptyHint});

  final MarginaliaStore store;
  final BookStatus status;
  final String emptyHint;

  @override
  Widget build(BuildContext context) {
    final books = store.books.where((b) => b.status == status).toList();
    if (books.isEmpty) {
      return Center(
        child: Text(
          emptyHint,
          textAlign: TextAlign.center,
          style: const TextStyle(color: MPalette.inkSoft, height: 1.6),
        ),
      );
    }

    // Genre sections, alphabetical, Uncategorized last.
    final byGenre = <String, List<Book>>{};
    for (final b in books) {
      byGenre.putIfAbsent(b.genre ?? _uncategorized, () => []).add(b);
    }
    final genres = byGenre.keys.toList()
      ..sort((a, b) {
        if (a == _uncategorized) return 1;
        if (b == _uncategorized) return -1;
        return a.toLowerCase().compareTo(b.toLowerCase());
      });
    for (final g in genres) {
      byGenre[g]!.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }

    return CustomScrollView(
      slivers: [
        for (final g in genres) ...[
          SliverToBoxAdapter(child: _GenreHeader(genre: g, count: byGenre[g]!.length)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 130,
                mainAxisExtent: 232,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
              ),
              itemCount: byGenre[g]!.length,
              itemBuilder: (context, i) => _BookCell(book: byGenre[g]![i], store: store),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}

const _uncategorized = 'Uncategorized';

class _GenreHeader extends StatelessWidget {
  const _GenreHeader({required this.genre, required this.count});

  final String genre;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            genre,
            style: const TextStyle(
              fontFamily: 'Lora',
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: MPalette.ink,
            ),
          ),
          const SizedBox(width: 8),
          Text('$count', style: const TextStyle(fontSize: 13, color: MPalette.inkSoft)),
          const SizedBox(width: 12),
          const Expanded(child: Divider()),
        ],
      ),
    );
  }
}

/// A book on the shelf: cover with title/author beneath. Coverless books get
/// a typeset placeholder so imports without cover art still look shelved.
class _BookCell extends StatelessWidget {
  const _BookCell({required this.book, required this.store});

  final Book book;
  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => BookSheet(book: book, store: store),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 2 / 3,
                child: BookCover(url: book.coverUrl, title: book.title, expand: true),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.25),
          ),
          const SizedBox(height: 2),
          Text(
            book.authorLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: MPalette.inkSoft),
          ),
        ],
      ),
    );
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

  /// Fill the parent (grid cells) instead of a fixed [width].
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final w = expand ? null : width;
    final h = expand ? null : width * 1.5;
    final placeholder = Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: MPalette.creamDeep,
        border: Border.all(color: MPalette.line),
        borderRadius: BorderRadius.circular(6),
      ),
      child: title == null || !expand
          ? Icon(Icons.book_outlined, size: (expand ? 24 : width * 0.5), color: MPalette.inkSoft)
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

/// Book detail sheet: change status/genre, log a session, keep notes.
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
              final quoteCount = store.quotes.where((q) => q.bookId == book.id).length;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BookCover(url: book.coverUrl, width: 56),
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
                            Text(book.authorLine, style: const TextStyle(color: MPalette.inkSoft)),
                            if (quoteCount > 0) ...[
                              const SizedBox(height: 4),
                              Text(
                                '$quoteCount quote${quoteCount == 1 ? '' : 's'} saved',
                                style: const TextStyle(fontSize: 12.5, color: MPalette.inkSoft),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SegmentedButton<BookStatus>(
                    segments: const [
                      ButtonSegment(value: BookStatus.wantToRead, label: Text('To read')),
                      ButtonSegment(value: BookStatus.reading, label: Text('Reading')),
                      ButtonSegment(value: BookStatus.finished, label: Text('Finished')),
                    ],
                    selected: {book.status},
                    onSelectionChanged: (s) => store.setStatus(book, s.first),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text('Genre', style: TextStyle(color: MPalette.inkSoft)),
                      const SizedBox(width: 10),
                      ActionChip(
                        label: Text(book.genre ?? 'Set a genre'),
                        avatar: Icon(
                          book.genre == null ? Icons.add : Icons.local_offer_outlined,
                          size: 16,
                          color: MPalette.sageDeep,
                        ),
                        onPressed: () => _pickGenre(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _logSession(context),
                    icon: const Icon(Icons.timer_outlined),
                    label: const Text('Log reading session'),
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
                        icon: const Icon(Icons.add, size: 18),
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

  Future<void> _logSession(BuildContext context) async {
    final controller = TextEditingController();
    final pages = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log a session'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Pages read'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(controller.text.trim())),
            child: const Text('Log'),
          ),
        ],
      ),
    );
    if (pages != null && pages > 0) {
      await store.logSession(book, pages);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Logged $pages pages')),
        );
      }
    }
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
              style: TextStyle(fontFamily: 'Lora', fontSize: 20, fontWeight: FontWeight.w600),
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
                    decoration: const InputDecoration(hintText: 'Or type your own…'),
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
                icon: const Icon(Icons.clear, size: 18),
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
  const _NoteCard({required this.note, required this.onEdit, required this.onDelete});

  final Note note;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final when = MaterialLocalizations.of(context).formatMediumDate(note.createdAt);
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
                    note.source == Sources.goodreads ? '$when · from Goodreads' : when,
                    style: const TextStyle(fontSize: 12, color: MPalette.inkSoft),
                  ),
                ),
                IconButton(
                  tooltip: 'Edit',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit_outlined, size: 18, color: MPalette.inkSoft),
                  onPressed: onEdit,
                ),
                IconButton(
                  tooltip: 'Delete',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline, size: 18, color: MPalette.inkSoft),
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
  const NoteSheet({super.key, required this.store, required this.book, this.note});

  final MarginaliaStore store;
  final Book book;

  /// Editing an existing note when set; writing a new one when null.
  final Note? note;

  @override
  State<NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<NoteSheet> {
  late final TextEditingController _text =
      TextEditingController(text: widget.note?.text ?? '');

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
              style: const TextStyle(fontFamily: 'Lora', fontSize: 20, fontWeight: FontWeight.w600),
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
            FilledButton(
              onPressed: _save,
              child: const Text('Save'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Search the catalog and add a result to the library.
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
        setState(() => _error = 'Search failed — check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _add(CatalogBook cb) async {
    await widget.store.addBook(Book(
      id: newId(),
      title: cb.title,
      authors: cb.authors,
      isbn13: cb.isbn13,
      coverUrl: cb.coverUrl,
      pageCount: cb.pageCount,
      genre: cb.genre,
      source: Sources.catalog,
    ));
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added "${cb.title}"')),
      );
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
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: _search,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_searching) const LinearProgressIndicator(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!, style: const TextStyle(color: MPalette.terracottaDark)),
                ),
              Expanded(
                child: ListView.separated(
                  itemCount: _results.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final cb = _results[i];
                    return ListTile(
                      leading: BookCover(url: cb.coverUrl, width: 36),
                      title: Text(cb.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        [cb.authorLine, if (cb.genre != null) cb.genre!].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.add_circle_outline),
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
