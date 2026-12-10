import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../import/library_restore.dart';
import '../store/store.dart';
import '../theme.dart';

/// "Restore from a backup" — the other half of the export card. Pick a
/// `marginalia-backup-*.json` and merge it back into the library. The merge is
/// non-destructive (nothing here is lost; newer copies win) and idempotent
/// (re-importing the same file does nothing), so it's safe to run any time —
/// after a reinstall, to pull one device's library onto another, or just to be
/// sure a backup actually round-trips.
class RestoreCard extends StatefulWidget {
  const RestoreCard({super.key, required this.store});

  final MarginaliaStore store;

  @override
  State<RestoreCard> createState() => _RestoreCardState();
}

class _RestoreCardState extends State<RestoreCard> {
  bool _busy = false;

  MarginaliaStore get store => widget.store;

  Future<void> _restore() async {
    if (_busy) return;

    const typeGroup = XTypeGroup(
      label: 'Marginalia backup',
      extensions: ['json'],
    );
    final file = await openFile(acceptedTypeGroups: const [typeGroup]);
    if (file == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);

    String raw;
    try {
      raw = await file.readAsString();
    } on Exception {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't read that file.")),
      );
      return;
    }

    // A quick safety beat before touching the library.
    if (!mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore from this backup?'),
        content: const Text(
          'This merges the backup into your current library. '
          "Nothing already here is lost — newer copies win, and running it "
          'again does nothing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final result = await restoreBackupJson(store, raw);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_summary(result))));
    } on RestoreException catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text("Couldn't restore that backup: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Human summary of what the merge did.
  String _summary(RestoreResult r) {
    if (!r.changedAnything) {
      return 'Everything in that backup is already in your library.';
    }
    final parts = <String>[
      if (r.booksAdded > 0) '${r.booksAdded} book${_s(r.booksAdded)}',
      if (r.quotesAdded > 0) '${r.quotesAdded} quote${_s(r.quotesAdded)}',
      if (r.notesAdded > 0) '${r.notesAdded} note${_s(r.notesAdded)}',
    ];
    final updated =
        r.booksUpdated + r.quotesUpdated + r.notesUpdated;
    final deleted = r.quotesDeleted + r.notesDeleted;
    final buf = StringBuffer('Restored');
    buf.write(parts.isEmpty ? ' your library' : ' ${parts.join(', ')}');
    if (updated > 0) buf.write(', updated $updated');
    if (deleted > 0) buf.write(', removed $deleted');
    buf.write('.');
    return buf.toString();
  }

  String _s(int n) => n == 1 ? '' : 's';

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(children: [
              Icon(LucideIcons.archiveRestore, color: MPalette.accent),
              SizedBox(width: 12),
              Expanded(
                child: Text('Restore from a backup',
                    style:
                        TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              ),
            ]),
            const Padding(
              padding: EdgeInsets.only(top: 6, bottom: 12),
              child: Text(
                'Bring a full backup (.json) back in. It merges into your '
                'current library — nothing here is lost, and importing the '
                'same file twice is safe.',
                style: TextStyle(color: MPalette.inkSoft, height: 1.4),
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _restore,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Icon(LucideIcons.upload, size: 18),
                label: Text(_busy ? 'Restoring…' : 'Choose a backup file'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
