import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../export/download.dart';
import '../export/library_export.dart';
import '../store/store.dart';
import '../theme.dart';

/// "Back up & export" — one tap saves the whole library off this device.
/// A full JSON backup (lossless, re-importable) plus per-type CSV
/// spreadsheets. Lives on the Account tab; works with no account and no
/// network, since the library is on-device.
class ExportCard extends StatefulWidget {
  const ExportCard({super.key, required this.store});

  final MarginaliaStore store;

  @override
  State<ExportCard> createState() => _ExportCardState();
}

class _ExportCardState extends State<ExportCard> {
  // Which row is mid-save (by its key), so only that one shows a spinner.
  String? _busy;

  MarginaliaStore get store => widget.store;

  Future<void> _save({
    required String key,
    required String suggestedName,
    required String contents,
    required String mimeType,
    required String noun,
  }) async {
    if (_busy != null) return;
    setState(() => _busy = key);
    try {
      final outcome = await saveFile(
        suggestedName: suggestedName,
        contents: contents,
        mimeType: mimeType,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      switch (outcome) {
        case SaveOutcome.saved:
          messenger.showSnackBar(
            SnackBar(content: Text('$noun saved — $suggestedName')),
          );
        case SaveOutcome.canceled:
          break; // the user backed out; no nagging
        case SaveOutcome.unsupported:
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Saving files isn’t supported on this device.'),
            ),
          );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Couldn’t save the $noun: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final books = store.books.length;
        final quotes = store.quotes.length;
        final notes = store.notes.length;
        return Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Row(children: [
                    Icon(LucideIcons.bookOpenText, color: MPalette.accent),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text('Back up & export',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 16)),
                    ),
                  ]),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 6, right: 8, bottom: 2),
                  child: Text(
                    'Save a copy of your whole library off this device. '
                    'The JSON is a complete, re-importable backup; the CSVs '
                    'open in any spreadsheet.',
                    style: TextStyle(color: MPalette.inkSoft, height: 1.4),
                  ),
                ),
                _ExportTile(
                  icon: LucideIcons.libraryBig,
                  title: 'Full backup (.json)',
                  subtitle:
                      'Everything: $books book${_s(books)}, $quotes quote${_s(quotes)}, $notes note${_s(notes)}, and your reading history.',
                  busy: _busy == 'json',
                  enabled: _busy == null,
                  onTap: () => _save(
                    key: 'json',
                    suggestedName: backupJsonFilename(),
                    contents: buildBackupJson(store),
                    mimeType: kJsonMime,
                    noun: 'backup',
                  ),
                ),
                _ExportTile(
                  icon: LucideIcons.bookOpenText,
                  title: 'Books (.csv)',
                  subtitle: books == 0
                      ? 'No books yet.'
                      : 'A spreadsheet of every book.',
                  busy: _busy == 'books',
                  enabled: _busy == null && books > 0,
                  onTap: () => _save(
                    key: 'books',
                    suggestedName: booksCsvFilename(),
                    contents: buildBooksCsv(store),
                    mimeType: kCsvMime,
                    noun: 'books CSV',
                  ),
                ),
                _ExportTile(
                  icon: LucideIcons.quote,
                  title: 'Quotes (.csv)',
                  subtitle: quotes == 0
                      ? 'No quotes yet.'
                      : 'Every saved quote, with its source.',
                  busy: _busy == 'quotes',
                  enabled: _busy == null && quotes > 0,
                  onTap: () => _save(
                    key: 'quotes',
                    suggestedName: quotesCsvFilename(),
                    contents: buildQuotesCsv(store),
                    mimeType: kCsvMime,
                    noun: 'quotes CSV',
                  ),
                ),
                _ExportTile(
                  icon: LucideIcons.stickyNote,
                  title: 'Notes (.csv)',
                  subtitle: notes == 0
                      ? 'No notes yet.'
                      : 'Your marginalia — reviews and notes.',
                  busy: _busy == 'notes',
                  enabled: _busy == null && notes > 0,
                  onTap: () => _save(
                    key: 'notes',
                    suggestedName: notesCsvFilename(),
                    contents: buildNotesCsv(store),
                    mimeType: kCsvMime,
                    noun: 'notes CSV',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _s(int n) => n == 1 ? '' : 's';
}

class _ExportTile extends StatelessWidget {
  const _ExportTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 0),
      leading: Icon(icon,
          color: enabled ? MPalette.accentDeep : MPalette.inkSoft),
      title: Text(title),
      subtitle: Text(subtitle),
      enabled: enabled,
      trailing: busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          : Icon(LucideIcons.download,
              size: 20,
              color: enabled ? MPalette.inkSoft : MPalette.inkSoft.withValues(alpha: 0.4)),
      onTap: enabled ? onTap : null,
    );
  }
}
