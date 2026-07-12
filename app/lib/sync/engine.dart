import '../models/models.dart';
import '../store/store.dart';
import 'remote.dart';

/// What one sync round did — surfaced in the Account screen.
class SyncReport {
  const SyncReport({this.pushed = 0, this.pulled = 0, this.notesSkipped = false});

  final int pushed;
  final int pulled;

  /// True when the backend has no notes table yet (schema predates the
  /// notes migration). Notes stayed local; everything else synced.
  final bool notesSkipped;

  bool get changedAnything => pushed > 0 || pulled > 0;
}

/// Full-state merge sync. Every round pulls all remote rows, resolves each
/// id, and pushes only the rows where the local copy won (or the remote has
/// never seen). Fine at personal-library scale — thousands of rows, four
/// GETs — and it means there is no cursor state that can drift or corrupt.
///
/// Resolution rules:
///  - events: append-only union by id. No conflicts possible.
///  - books/quotes/notes: last-write-wins on the client-supplied `updatedAt`.
///    Equal timestamps mean "same write" and are left alone.
///  - quote/note deletions: tombstones (id → deletedAt). A tombstone beats a
///    row it postdates; a row saved after the tombstone resurrects it.
class SyncEngine {
  SyncEngine(this.store, this.remote);

  final MarginaliaStore store;
  final SyncRemote remote;

  Future<SyncReport> sync() async {
    final remoteBooks = await remote.fetchBooks();
    final remoteQuotes = await remote.fetchQuotes();
    final remoteEvents = await remote.fetchEvents();

    // Notes degrade gracefully on a backend that hasn't run the notes
    // migration yet: skip them this round, sync everything else.
    List<RemoteRow>? remoteNotes;
    try {
      remoteNotes = await remote.fetchNotes();
    } on MissingCollectionException {
      remoteNotes = null;
    }

    var pulled = 0;

    // --- Books: LWW by updatedAt. (No local book deletion exists yet, but a
    // remote tombstone is honored so the schema can grow into it.)
    final pushBooks = <RemoteRow>[];
    final booksById = {for (final b in store.books) b.id: b};
    final remoteBookIds = <String>{};
    for (final row in remoteBooks) {
      remoteBookIds.add(row.id);
      final local = booksById[row.id];
      if (row.deleted) {
        if (local != null) {
          if (row.updatedAt.isAfter(local.updatedAt)) {
            store.books.remove(local);
            pulled++;
          } else {
            pushBooks.add(_bookRow(local));
          }
        }
        continue;
      }
      if (local == null) {
        store.books.add(Book.fromJson(row.data));
        pulled++;
      } else if (row.updatedAt.isAfter(local.updatedAt)) {
        store.books[store.books.indexOf(local)] = Book.fromJson(row.data);
        pulled++;
      } else if (local.updatedAt.isAfter(row.updatedAt)) {
        pushBooks.add(_bookRow(local));
      }
    }
    pushBooks.addAll([
      for (final b in store.books)
        if (!remoteBookIds.contains(b.id)) _bookRow(b),
    ]);

    // A finished book may have arrived from a peer without its finished event
    // ever existing (a device on a pre-heal build). Heal now, before the event
    // union below — the new events (deterministic ids, so this converges) fall
    // straight into the push so every device's counter catches up.
    final healed = store.reconcileFinishedStars();

    // --- Quotes and notes: identical LWW + tombstone semantics.
    final (pushQuotes, quotesPulled) = _mergeDeletable<Quote>(
      remoteRows: remoteQuotes,
      local: store.quotes,
      tombstones: store.quoteTombstones,
      idOf: (q) => q.id,
      updatedAtOf: (q) => q.updatedAt,
      fromJson: Quote.fromJson,
      toRow: _quoteRow,
    );
    pulled += quotesPulled;

    var pushNotes = const <RemoteRow>[];
    if (remoteNotes != null) {
      final (push, notesPulled) = _mergeDeletable<Note>(
        remoteRows: remoteNotes,
        local: store.notes,
        tombstones: store.noteTombstones,
        idOf: (n) => n.id,
        updatedAtOf: (n) => n.updatedAt,
        fromJson: Note.fromJson,
        toRow: _noteRow,
      );
      pushNotes = push;
      pulled += notesPulled;
    }

    // --- Events: union by id.
    final localEventIds = {for (final e in store.events) e.id};
    final remoteEventIds = <String>{};
    var eventsPulled = false;
    for (final row in remoteEvents) {
      remoteEventIds.add(row.id);
      if (localEventIds.contains(row.id)) continue;
      final e = ReadingEvent.fromJson(row.data);
      if (e != null) {
        store.events.add(e);
        pulled++;
        eventsPulled = true;
      }
    }
    final pushEvents = [
      for (final e in store.events)
        if (!remoteEventIds.contains(e.id))
          RemoteRow(id: e.id, data: e.toJson(), updatedAt: e.at.toUtc()),
    ];
    if (eventsPulled) {
      store.events.sort((a, b) => a.at.compareTo(b.at));
      store.quotes.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    }

    if (pushBooks.isNotEmpty) await remote.upsertBooks(pushBooks);
    if (pushQuotes.isNotEmpty) await remote.upsertQuotes(pushQuotes);
    if (pushNotes.isNotEmpty) await remote.upsertNotes(pushNotes);
    if (pushEvents.isNotEmpty) await remote.insertEvents(pushEvents);

    if (pulled > 0 || healed) await store.persistAfterSync();

    return SyncReport(
      pushed: pushBooks.length + pushQuotes.length + pushNotes.length + pushEvents.length,
      pulled: pulled,
      notesSkipped: remoteNotes == null,
    );
  }

  /// One deletable collection's merge round: resolve every remote row
  /// against the local list + tombstones (mutating both), return the rows
  /// the local side won and how many changes were pulled in.
  (List<RemoteRow>, int) _mergeDeletable<T>({
    required List<RemoteRow> remoteRows,
    required List<T> local,
    required Map<String, DateTime> tombstones,
    required String Function(T) idOf,
    required DateTime Function(T) updatedAtOf,
    required T Function(Map<String, dynamic>) fromJson,
    required RemoteRow Function(T) toRow,
  }) {
    final push = <RemoteRow>[];
    var pulled = 0;
    final byId = {for (final x in local) idOf(x): x};
    final remoteIds = <String>{};
    for (final row in remoteRows) {
      remoteIds.add(row.id);
      final tomb = tombstones[row.id];
      final mine = byId[row.id];
      if (row.deleted) {
        if (mine != null) {
          if (row.updatedAt.isAfter(updatedAtOf(mine))) {
            local.remove(mine);
            tombstones[row.id] = row.updatedAt;
            pulled++;
          } else {
            // Saved again after the remote deletion: local copy wins.
            push.add(toRow(mine));
          }
        } else if (tomb == null) {
          // Deleted elsewhere, never seen here — remember that.
          tombstones[row.id] = row.updatedAt;
        }
        continue;
      }
      if (tomb != null) {
        if (tomb.isAfter(row.updatedAt)) {
          push.add(_tombstoneRow(row.id, tomb));
        } else {
          // Re-saved elsewhere after our deletion: resurrect.
          local.add(fromJson(row.data));
          tombstones.remove(row.id);
          pulled++;
        }
        continue;
      }
      if (mine == null) {
        local.add(fromJson(row.data));
        pulled++;
      } else if (row.updatedAt.isAfter(updatedAtOf(mine))) {
        local[local.indexOf(mine)] = fromJson(row.data);
        pulled++;
      } else if (updatedAtOf(mine).isAfter(row.updatedAt)) {
        push.add(toRow(mine));
      }
    }
    push.addAll([
      for (final x in local)
        if (!remoteIds.contains(idOf(x))) toRow(x),
    ]);
    // Tombstones the remote has no row for at all (deleted before the first
    // sync): push them anyway so a device that DOES hold the item deletes it.
    push.addAll([
      for (final e in tombstones.entries)
        if (!remoteIds.contains(e.key)) _tombstoneRow(e.key, e.value),
    ]);
    return (push, pulled);
  }

  RemoteRow _bookRow(Book b) =>
      RemoteRow(id: b.id, data: b.toJson(), updatedAt: b.updatedAt.toUtc());

  RemoteRow _quoteRow(Quote q) =>
      RemoteRow(id: q.id, data: q.toJson(), updatedAt: q.updatedAt.toUtc());

  RemoteRow _noteRow(Note n) =>
      RemoteRow(id: n.id, data: n.toJson(), updatedAt: n.updatedAt.toUtc());

  RemoteRow _tombstoneRow(String id, DateTime at) =>
      RemoteRow(id: id, data: {'id': id}, updatedAt: at.toUtc(), deleted: true);
}
