import 'package:supabase_flutter/supabase_flutter.dart';

import 'remote.dart';

/// SyncRemote backed by Supabase Postgres. Tables (see supabase/schema.sql)
/// all share the shape (user_id, id, data jsonb, updated_at[, deleted]) with
/// row-level security scoping every query to auth.uid() — the client never
/// filters by user itself.
class SupabaseRemote implements SyncRemote {
  SupabaseRemote(this._client);

  final SupabaseClient _client;

  // Personal-library writes are small, but a first Kindle import can push
  // thousands of quotes/events at once; chunk to keep request bodies sane.
  static const _chunk = 500;

  String get _uid => _client.auth.currentUser!.id;

  Future<List<RemoteRow>> _fetch(String table, {bool deleted = false}) async {
    final rows = await _client
        .from(table)
        .select(deleted ? 'id, data, updated_at, deleted' : 'id, data, updated_at');
    return [
      for (final r in rows)
        RemoteRow(
          id: r['id'] as String,
          data: (r['data'] as Map).cast<String, dynamic>(),
          updatedAt: DateTime.parse(r['updated_at'] as String).toUtc(),
          deleted: (r['deleted'] as bool?) ?? false,
        ),
    ];
  }

  Future<void> _write(String table, List<RemoteRow> rows,
      {required bool deletedColumn, bool ignoreDuplicates = false}) async {
    for (var i = 0; i < rows.length; i += _chunk) {
      final slice = rows.sublist(i, i + _chunk > rows.length ? rows.length : i + _chunk);
      await _client.from(table).upsert(
        [
          for (final r in slice)
            {
              'user_id': _uid,
              'id': r.id,
              'data': r.data,
              'updated_at': r.updatedAt.toUtc().toIso8601String(),
              if (deletedColumn) 'deleted': r.deleted,
            },
        ],
        ignoreDuplicates: ignoreDuplicates,
      );
    }
  }

  @override
  Future<List<RemoteRow>> fetchBooks() => _fetch('books', deleted: true);

  @override
  Future<List<RemoteRow>> fetchQuotes() => _fetch('quotes', deleted: true);

  @override
  Future<List<RemoteRow>> fetchEvents() => _fetch('events');

  @override
  Future<void> upsertBooks(List<RemoteRow> rows) =>
      _write('books', rows, deletedColumn: true);

  @override
  Future<void> upsertQuotes(List<RemoteRow> rows) =>
      _write('quotes', rows, deletedColumn: true);

  @override
  Future<void> insertEvents(List<RemoteRow> rows) =>
      _write('events', rows, deletedColumn: false, ignoreDuplicates: true);
}
