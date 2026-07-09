import 'storage_io.dart' if (dart.library.js_interop) 'storage_web.dart'
    as platform;

/// Minimal persistence seam: the store serializes to one JSON document.
/// v0 keeps it in a single file (browser localStorage on web); if sync ever
/// lands, this is the interface a synced backend replaces.
abstract class Storage {
  Future<String?> read();
  Future<void> write(String contents);
}

/// The right Storage for the platform we're running on:
/// a documents-directory JSON file on io targets, localStorage on web.
Storage defaultStorage() => platform.createStorage();

class InMemoryStorage implements Storage {
  String? _doc;

  @override
  Future<String?> read() async => _doc;

  @override
  Future<void> write(String contents) async => _doc = contents;
}
