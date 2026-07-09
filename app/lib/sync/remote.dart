/// The wire-level seam between the merge engine and whatever backend holds
/// the synced copy. Pure Dart so the engine is unit-testable with an
/// in-memory fake; `SupabaseRemote` is the real implementation.
library;

class RemoteRow {
  const RemoteRow({
    required this.id,
    required this.data,
    required this.updatedAt,
    this.deleted = false,
  });

  final String id;
  final Map<String, dynamic> data;

  /// Client-supplied logical timestamp (NOT a server write time) — both
  /// sides of a conflict compare the same clock domain.
  final DateTime updatedAt;

  final bool deleted;
}

abstract class SyncRemote {
  Future<List<RemoteRow>> fetchBooks();
  Future<List<RemoteRow>> fetchQuotes();
  Future<List<RemoteRow>> fetchEvents();

  Future<void> upsertBooks(List<RemoteRow> rows);
  Future<void> upsertQuotes(List<RemoteRow> rows);

  /// Events are append-only: insert new ids, never overwrite existing ones.
  Future<void> insertEvents(List<RemoteRow> rows);
}
