import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';

import '../import/kindle_clippings.dart';
import '../models/models.dart';
import '../store/store.dart';
import '../theme.dart';

/// The heart of the app — quotes get top billing, not a buried sub-tab.
class QuotesScreen extends StatelessWidget {
  const QuotesScreen({super.key, required this.store});

  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quotes'),
        actions: [
          IconButton(
            tooltip: 'Import Kindle highlights (My Clippings.txt)',
            icon: const Icon(LucideIcons.upload),
            onPressed: () => _importKindle(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-add-quote', // distinct from the Library FAB's tag
        onPressed: () => _addQuote(context),
        icon: const Icon(LucideIcons.quote),
        label: const Text('Save a quote'),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          if (store.quotes.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.quote, size: 56, color: MPalette.inkSoft),
                    const SizedBox(height: 16),
                    const Text(
                      'Nothing in the margins yet.\nSave a quote, or import your Kindle highlights.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: MPalette.inkSoft, height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => _importKindle(context),
                      icon: const Icon(LucideIcons.upload),
                      label: const Text('Import My Clippings.txt'),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: store.quotes.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) => QuoteCard(quote: store.quotes[i], store: store),
          );
        },
      ),
    );
  }

  Future<void> _importKindle(BuildContext context) async {
    const typeGroup = XTypeGroup(label: 'Kindle clippings', extensions: ['txt']);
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
    final clippings = parseMyClippings(raw);
    final highlights =
        clippings.where((c) => c.type == ClippingType.highlight).length;
    if (highlights == 0) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No highlights found — is that a My Clippings.txt?'),
          ),
        );
      }
      return;
    }
    final (quotesAdded, booksAdded) = await store.importKindleClippings(clippings);
    if (context.mounted) {
      final msg = quotesAdded == 0
          ? 'Everything in that file is already imported.'
          : 'Imported $quotesAdded quote${quotesAdded == 1 ? '' : 's'}'
              '${booksAdded > 0 ? ' across $booksAdded new book${booksAdded == 1 ? '' : 's'}' : ''}.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _addQuote(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddQuoteSheet(store: store),
    );
  }
}

class QuoteCard extends StatelessWidget {
  const QuoteCard({super.key, required this.quote, required this.store});

  final Quote quote;
  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('“${quote.text}”', style: quoteTextStyle),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      if (quote.attribution.isNotEmpty) '— ${quote.attribution}',
                      if (quote.location != null) quote.location!,
                    ].join('  ·  '),
                    style: quoteAttributionStyle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Copy',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(LucideIcons.copy, size: 18, color: MPalette.inkSoft),
                  onPressed: () {
                    final attribution =
                        quote.attribution.isEmpty ? '' : ' — ${quote.attribution}';
                    Clipboard.setData(ClipboardData(text: '“${quote.text}”$attribution'));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Copied')),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Delete',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(LucideIcons.trash2, size: 18, color: MPalette.inkSoft),
                  onPressed: () => store.deleteQuote(quote),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AddQuoteSheet extends StatefulWidget {
  const AddQuoteSheet({super.key, required this.store});

  final MarginaliaStore store;

  @override
  State<AddQuoteSheet> createState() => _AddQuoteSheetState();
}

class _AddQuoteSheetState extends State<AddQuoteSheet> {
  final _text = TextEditingController();
  final _attribution = TextEditingController();
  String? _bookId;

  @override
  Widget build(BuildContext context) {
    final books = widget.store.books;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Save a quote',
              style: TextStyle(fontFamily: 'Lora', fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _text,
              autofocus: true,
              maxLines: 5,
              minLines: 3,
              decoration: const InputDecoration(hintText: 'The line worth keeping…'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _attribution,
              decoration: const InputDecoration(
                hintText: 'Who it’s from (author, book…) — optional',
              ),
            ),
            if (books.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: _bookId,
                decoration: const InputDecoration(hintText: 'Link to a book — optional'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('No book')),
                  for (final b in books)
                    DropdownMenuItem(
                      value: b.id,
                      child: Text(b.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _bookId = v),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () async {
                final text = _text.text.trim();
                if (text.isEmpty) return;
                var attribution = _attribution.text.trim();
                if (attribution.isEmpty && _bookId != null) {
                  final b = widget.store.bookById(_bookId)!;
                  attribution = [if (b.authors.isNotEmpty) b.authorLine, b.title].join(', ');
                }
                await widget.store.addQuote(
                  text: text,
                  attribution: attribution,
                  bookId: _bookId,
                );
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
