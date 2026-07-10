import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../catalog/catalog.dart';
import '../import/goodreads_csv.dart';
import '../models/models.dart';
import '../store/store.dart';
import '../theme.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, required this.store, required this.catalog});

  final MarginaliaStore store;
  final BookCatalog catalog;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        actions: [
          IconButton(
            tooltip: 'Import Goodreads library (CSV export)',
            icon: const Icon(Icons.upload_file_outlined),
            onPressed: () => _importGoodreads(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddBook(context),
        icon: const Icon(Icons.add),
        label: const Text('Add book'),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          if (store.books.isEmpty) {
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
          final books = store.books.reversed.toList();
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: books.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) => _BookTile(
              book: books[i],
              store: store,
            ),
          );
        },
      ),
    );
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
      builder: (_) => AddBookSheet(store: store, catalog: catalog),
    );
  }
}

class _BookTile extends StatelessWidget {
  const _BookTile({required this.book, required this.store});

  final Book book;
  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    final quoteCount = store.quotes.where((q) => q.bookId == book.id).length;
    final noteCount = store.notes.where((n) => n.bookId == book.id).length;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: BookCover(url: book.coverUrl, width: 44),
        title: Text(
          book.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            book.authorLine,
            if (quoteCount > 0) '$quoteCount quote${quoteCount == 1 ? '' : 's'}',
            if (noteCount > 0) '$noteCount note${noteCount == 1 ? '' : 's'}',
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: _StatusChip(status: book.status),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => BookSheet(book: book, store: store),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final BookStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      BookStatus.wantToRead => ('to read', MPalette.inkSoft),
      BookStatus.reading => ('reading', MPalette.sageDeep),
      BookStatus.finished => ('finished', MPalette.terracottaDark),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: TextStyle(fontSize: 12, color: color)),
    );
  }
}

class BookCover extends StatelessWidget {
  const BookCover({super.key, required this.url, this.width = 44});

  final String? url;
  final double width;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: width,
      height: width * 1.5,
      decoration: BoxDecoration(
        color: MPalette.creamDeep,
        border: Border.all(color: MPalette.line),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Icon(Icons.book_outlined, size: width * 0.5, color: MPalette.inkSoft),
    );
    if (url == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.network(
        url!,
        width: width,
        height: width * 1.5,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }
}

/// Book detail sheet: change status, log a session, keep notes.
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
                  const SizedBox(height: 14),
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
                      subtitle: Text(cb.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis),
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
