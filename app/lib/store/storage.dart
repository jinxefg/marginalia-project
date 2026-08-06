import 'storage_io.dart' if (dart.library.js_interop) 'storage_web.dart'
    as platform;

/// Minimal persistence seam: the store serializes to one JSON document.
/// A single file on io targets; IndexedDB in the browser (localStorage was
/// v0 but its ~5MB cap silently dropped bulk imports — see storage_web.dart).
/// If sync ever fully owns persistence, this is the interface it replaces.
abstract class Storage {
  Future<String?> read();
  Future<void> write(String contents);
}

/// The right Storage for the platform we're running on:
/// a documents-directory JSON file on io targets, IndexedDB on web.
Storage defaultStorage() => platform.createStorage();

/// What a fresh web read should return, and whether the legacy doc needs
/// carrying forward into the new store. [primary] is whatever the new store
/// (IndexedDB) already holds; [legacy] is the old localStorage doc. Prefer
/// the new store when it has anything; otherwise adopt the legacy doc and
/// flag it for a one-time, non-destructive migration.
///
/// Pure and platform-agnostic so the migration decision is unit-testable off
/// the browser; the js_interop plumbing that acts on it lives in the web impl.
({String? doc, bool migrateLegacy}) resolveWebDoc(String? primary, String? legacy) {
  if (primary != null) return (doc: primary, migrateLegacy: false);
  if (legacy != null) return (doc: legacy, migrateLegacy: true);
  return (doc: null, migrateLegacy: false);
}

class InMemoryStorage implements Storage {
  String? _doc;

  @override
  Future<String?> read() async => _doc;

  @override
  Future<void> write(String contents) async => _doc = contents;
}
