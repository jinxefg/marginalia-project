import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'storage.dart';

Storage createStorage() => IndexedDbStorage();

/// Browser persistence backed by IndexedDB.
///
/// The v0 web store was localStorage: synchronous, and capped at ~5MB. A full
/// Goodreads import (hundreds of books plus reviews, notes, and events) blew
/// past that cap — `setItem` threw QuotaExceededError, the write was silently
/// lost, and on reload the library looked "gone." IndexedDB has no practical
/// size limit, so the whole library JSON doc lives in one record here.
///
/// The migration is deliberately non-destructive:
///  - The first read copies the old localStorage doc into IndexedDB when
///    IndexedDB is still empty, then reads IndexedDB from then on.
///  - It NEVER deletes the localStorage copy. That old doc stays as a backup
///    she can fall back to if anything about the new store goes wrong.
///  - If IndexedDB can't be opened at all (private-mode quirks, an ancient
///    browser), every call degrades to localStorage so the app still runs.
class IndexedDbStorage implements Storage {
  IndexedDbStorage({
    this.dbName = 'marginalia',
    this.storeName = 'kv',
    this.docKey = 'doc',
    this.legacyKey = 'marginalia.doc',
  });

  final String dbName;
  final String storeName;
  final String docKey;

  /// The old localStorage key the v0 web build wrote to.
  final String legacyKey;

  // Opened once and reused; a failed open is retried on the next call.
  Future<web.IDBDatabase>? _dbFuture;

  Future<web.IDBDatabase> _db() => _dbFuture ??= _open();

  Future<web.IDBDatabase> _open() async {
    final request = web.window.indexedDB.open(dbName, 1);
    // Runs on first open (and any future version bump): create the store.
    request.onupgradeneeded = (web.Event _) {
      final db = request.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(storeName)) {
        db.createObjectStore(storeName);
      }
    }.toJS;
    try {
      final result = await _awaitRequest(request);
      return result as web.IDBDatabase;
    } catch (e) {
      // Don't cache a broken open — let the next read/write try again.
      _dbFuture = null;
      rethrow;
    }
  }

  @override
  Future<String?> read() async {
    final web.IDBDatabase db;
    try {
      db = await _db();
    } catch (e) {
      debugPrint('marginalia: IndexedDB open failed, reading localStorage: $e');
      return web.window.localStorage.getItem(legacyKey);
    }

    final primary = await _get(db);
    // Only touch localStorage when IndexedDB has nothing yet.
    final legacy =
        primary != null ? null : web.window.localStorage.getItem(legacyKey);
    final resolved = resolveWebDoc(primary, legacy);

    if (resolved.migrateLegacy && resolved.doc != null) {
      // Carry the old doc forward. localStorage is left intact as a backup.
      try {
        await _put(db, resolved.doc!);
        debugPrint('marginalia: migrated localStorage doc into IndexedDB');
      } catch (e) {
        // Migration failing isn't fatal: we still return the legacy doc, and
        // the next save will try to write it into IndexedDB again.
        debugPrint('marginalia: legacy migration write failed: $e');
      }
    }
    return resolved.doc;
  }

  @override
  Future<void> write(String contents) async {
    final web.IDBDatabase db;
    try {
      db = await _db();
    } catch (e) {
      // Last resort so the app stays usable — but a bulk library may exceed
      // the localStorage cap here, which is exactly the bug IndexedDB fixes.
      debugPrint('marginalia: IndexedDB open failed, writing localStorage: $e');
      web.window.localStorage.setItem(legacyKey, contents);
      return;
    }
    await _put(db, contents);
  }

  Future<String?> _get(web.IDBDatabase db) async {
    final tx = db.transaction(storeName.toJS, 'readonly');
    final result = await _awaitRequest(tx.objectStore(storeName).get(docKey.toJS));
    if (result == null) return null;
    return (result as JSString).toDart;
  }

  Future<void> _put(web.IDBDatabase db, String contents) async {
    final tx = db.transaction(storeName.toJS, 'readwrite');
    await _awaitRequest(
      tx.objectStore(storeName).put(contents.toJS, docKey.toJS),
    );
    // Don't report success until the transaction actually commits.
    await _awaitTransaction(tx);
  }

  /// Bridges an [web.IDBRequest]'s success/error events to a [Future].
  Future<JSAny?> _awaitRequest(web.IDBRequest request) {
    final completer = Completer<JSAny?>();
    request.onsuccess = (web.Event _) {
      if (!completer.isCompleted) completer.complete(request.result);
    }.toJS;
    request.onerror = (web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(
          StateError(request.error?.message ?? 'IndexedDB request failed'),
        );
      }
    }.toJS;
    return completer.future;
  }

  /// Resolves when a readwrite transaction commits; rejects on abort/error,
  /// so a write is durable before we call it done.
  Future<void> _awaitTransaction(web.IDBTransaction tx) {
    final completer = Completer<void>();
    tx.oncomplete = (web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }.toJS;
    final onFail = (web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(
          StateError(tx.error?.message ?? 'IndexedDB transaction failed'),
        );
      }
    }.toJS;
    tx.onerror = onFail;
    tx.onabort = onFail;
    return completer.future;
  }
}
