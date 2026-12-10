/// Restore a library from a JSON backup (see `export/library_export.dart`).
///
/// The export writes the whole library — [MarginaliaStore.toDocument] — inside
/// a small envelope. Restore reads that file back in and *merges* it into the
/// current library using the exact same resolution rules the sync engine uses
/// (see `sync/engine.dart`), so:
///   • It is non-destructive. Nothing already on this device is thrown away;
///     a book/quote/note is only replaced when the backup's copy is strictly
///     newer (last-write-wins on `updatedAt`), and a live row is only removed
///     when the backup carries a tombstone that postdates it.
///   • It is idempotent. Importing the same backup twice is a no-op the second
///     time — ids are stable, events union by id, and equal timestamps mean
///     "same write" and are left alone.
///
/// Everything here is pure Dart over the store's public collections — no
/// Flutter, no file I/O — so it unit-tests without a widget or a browser. The
/// UI (picking the file, reading its text) lives in `ui/restore_card.dart`.
library;

import 'dart:convert';

import '../models/models.dart';
import '../store/store.dart';

/// Thrown when the chosen file isn't a Marginalia backup we can read. The
/// [message] is user-facing — safe to drop straight into a SnackBar.
class RestoreException implements Exception {
  const RestoreException(this.message);
  final String message;
  @override
  String toString() => 'RestoreException: $message';
}

/// What one restore did — surfaced to the user after the merge.
class RestoreResult {
  const RestoreResult({
    this.booksAdded = 0,
    this.booksUpdated = 0,
    this.quotesAdded = 0,
    this.quotesUpdated = 0,
    this.quotesDeleted = 0,
    this.notesAdded = 0,
    this.notesUpdated = 0,
    this.notesDeleted = 0,
    this.eventsAdded = 0,
    this.exportedAt,
  });

  final int booksAdded;
  final int booksUpdated;
  final int quotesAdded;
  final int quotesUpdated;
  final int quotesDeleted;
  final int notesAdded;
  final int notesUpdated;
  final int notesDeleted;
  final int eventsAdded;

  /// When the backup was taken (from the envelope), or null for a bare
  /// library document without an envelope.
  final DateTime? exportedAt;

  bool get changedAnything =>
      booksAdded > 0 ||
      booksUpdated > 0 ||
      quotesAdded > 0 ||
      quotesUpdated > 0 ||
      quotesDeleted > 0 ||
      notesAdded > 0 ||
      notesUpdated > 0 ||
      notesDeleted > 0 ||
      eventsAdded > 0;
}

/// Parse [jsonText] as a Marginalia backup and merge it into [store],
/// persisting the result. Throws [RestoreException] (with a user-facing
/// message) when the file isn't a backup we can read; otherwise never throws.
Future<RestoreResult> restoreBackupJson(
  MarginaliaStore store,
  String jsonText,
) async {
  final (library, exportedAt) = _extractLibrary(jsonText);

  // Parse the inner library into models. A malformed inner document is a bad
  // backup, not a crash — surface it as a friendly RestoreException.
  final List<Book> books;
  final List<Quote> quotes;
  final List<Note> notes;
  final List incomingEvents;
  final incQuoteTombs = <String, DateTime>{};
  final incNoteTombs = <String, DateTime>{};
  try {
    books = [
      for (final j in (library['books'] as List? ?? const []))
        Book.fromJson((j as Map).cast<String, dynamic>()),
    ];
    quotes = [
      for (final j in (library['quotes'] as List? ?? const []))
        Quote.fromJson((j as Map).cast<String, dynamic>()),
    ];
    notes = [
      for (final j in (library['notes'] as List? ?? const []))
        Note.fromJson((j as Map).cast<String, dynamic>()),
    ];
    incomingEvents = library['events'] as List? ?? const [];
    (library['quoteTombstones'] as Map? ?? const {}).forEach(
      (id, at) => incQuoteTombs[id as String] = DateTime.parse(at as String),
    );
    (library['noteTombstones'] as Map? ?? const {}).forEach(
      (id, at) => incNoteTombs[id as String] = DateTime.parse(at as String),
    );
  } catch (e) {
    throw const RestoreException(
      "Couldn't read the library inside that backup — the file looks "
      'damaged or from an incompatible version.',
    );
  }

  final (booksAdded, booksUpdated) = _mergeBooks(store.books, books);

  final q = _mergeDeletable<Quote>(
    local: store.quotes,
    localTombstones: store.quoteTombstones,
    incoming: quotes,
    incomingTombstones: incQuoteTombs,
    idOf: (x) => x.id,
    updatedAtOf: (x) => x.updatedAt,
  );
  final n = _mergeDeletable<Note>(
    local: store.notes,
    localTombstones: store.noteTombstones,
    incoming: notes,
    incomingTombstones: incNoteTombs,
    idOf: (x) => x.id,
    updatedAtOf: (x) => x.updatedAt,
  );

  final eventsAdded = _mergeEvents(store.events, incomingEvents);

  // A restored book may be `finished` without its finished event (an old
  // backup, say). Heal so the sky counter matches the Read shelf — same
  // deterministic backfill the sync path runs.
  final healed = store.reconcileFinishedStars();

  final result = RestoreResult(
    booksAdded: booksAdded,
    booksUpdated: booksUpdated,
    quotesAdded: q.added,
    quotesUpdated: q.updated,
    quotesDeleted: q.deleted,
    notesAdded: n.added,
    notesUpdated: n.updated,
    notesDeleted: n.deleted,
    eventsAdded: eventsAdded,
    exportedAt: exportedAt,
  );

  if (result.changedAnything || healed) {
    // Keep the store's invariants: events oldest-first, quotes newest-saved.
    store.events.sort((a, b) => a.at.compareTo(b.at));
    store.quotes.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    await store.persistAfterSync();
  }
  return result;
}

/// Pull the inner library document out of the file, validating as we go.
/// Accepts both the enveloped backup (`{app, kind, library: {...}}`) and a
/// bare library document (`{version, books, ...}`, e.g. hand-extracted).
/// Returns the library map and the backup's `exportedAt` (null when bare).
(Map<String, dynamic>, DateTime?) _extractLibrary(String jsonText) {
  final Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } catch (_) {
    throw const RestoreException("That file isn't valid JSON.");
  }
  if (decoded is! Map) {
    throw const RestoreException(
      "That doesn't look like a Marginalia backup.",
    );
  }
  final map = decoded.cast<String, dynamic>();

  final app = map['app'];
  if (app != null && app != 'marginalia') {
    throw RestoreException(
      'That backup is from a different app ($app), not Marginalia.',
    );
  }

  DateTime? exportedAt;
  final rawExportedAt = map['exportedAt'];
  if (rawExportedAt is String) {
    exportedAt = DateTime.tryParse(rawExportedAt);
  }

  final lib = map['library'];
  if (lib is Map) {
    return (lib.cast<String, dynamic>(), exportedAt);
  }
  // Bare library document — identify it by its own collections.
  if (map.containsKey('books') ||
      map.containsKey('quotes') ||
      map.containsKey('notes') ||
      map.containsKey('version')) {
    return (map, exportedAt);
  }
  throw const RestoreException(
    "That doesn't look like a Marginalia backup — there's no library data "
    'inside.',
  );
}

/// Books: last-write-wins by `updatedAt`, add-if-absent. No book deletion
/// exists, so there are no book tombstones. Returns (added, updated).
(int, int) _mergeBooks(List<Book> local, List<Book> incoming) {
  final byId = {for (final b in local) b.id: b};
  var added = 0, updated = 0;
  for (final inc in incoming) {
    final mine = byId[inc.id];
    if (mine == null) {
      local.add(inc);
      byId[inc.id] = inc;
      added++;
    } else if (inc.updatedAt.toUtc().isAfter(mine.updatedAt.toUtc())) {
      local[local.indexOf(mine)] = inc;
      byId[inc.id] = inc;
      updated++;
    }
    // Equal or older incoming → local copy stands (idempotent).
  }
  return (added, updated);
}

class _DelResult {
  int added = 0;
  int updated = 0;
  int deleted = 0;
}

/// One deletable collection (quotes or notes): merge the backup's live rows
/// and tombstones into [local] + [localTombstones] with LWW + tombstone
/// semantics identical to the sync engine. Mutates both in place.
_DelResult _mergeDeletable<T>({
  required List<T> local,
  required Map<String, DateTime> localTombstones,
  required List<T> incoming,
  required Map<String, DateTime> incomingTombstones,
  required String Function(T) idOf,
  required DateTime Function(T) updatedAtOf,
}) {
  final res = _DelResult();
  final byId = {for (final x in local) idOf(x): x};

  // 1) Incoming live rows.
  for (final inc in incoming) {
    final id = idOf(inc);
    final incAt = updatedAtOf(inc).toUtc();
    final localTomb = localTombstones[id];

    // A local tombstone that postdates this row keeps it deleted. Equal
    // timestamps resurrect (the save wins the tie, matching the sync engine).
    if (localTomb != null && localTomb.isAfter(incAt)) continue;
    if (localTomb != null) localTombstones.remove(id); // resurrected

    final mine = byId[id];
    if (mine == null) {
      local.add(inc);
      byId[id] = inc;
      res.added++;
    } else if (incAt.isAfter(updatedAtOf(mine).toUtc())) {
      local[local.indexOf(mine)] = inc;
      byId[id] = inc;
      res.updated++;
    }
  }

  // 2) Incoming tombstones.
  incomingTombstones.forEach((id, incTombRaw) {
    final incTomb = incTombRaw.toUtc();
    final mine = byId[id];
    if (mine != null) {
      // Delete the live local row only if the tombstone postdates it;
      // a newer local edit survives (the row wins).
      if (incTomb.isAfter(updatedAtOf(mine).toUtc())) {
        local.remove(mine);
        byId.remove(id);
        localTombstones[id] = incTomb;
        res.deleted++;
      }
    } else {
      // No live row here: record or advance the tombstone.
      final localTomb = localTombstones[id];
      if (localTomb == null || incTomb.isAfter(localTomb)) {
        localTombstones[id] = incTomb;
      }
    }
  });

  return res;
}

/// Events: append-only union by id. Unknown/forward-compat event types are
/// skipped (see [ReadingEvent.fromJson]). Returns how many were added.
int _mergeEvents(List<ReadingEvent> local, List incomingJson) {
  final ids = {for (final e in local) e.id};
  var added = 0;
  for (final j in incomingJson) {
    final e = ReadingEvent.fromJson((j as Map).cast<String, dynamic>());
    if (e == null) continue;
    if (ids.add(e.id)) {
      local.add(e);
      added++;
    }
  }
  return added;
}
