import 'package:web/web.dart' as web;

import 'storage.dart';

Storage createStorage() => LocalStorage();

/// Browser persistence for the PWA build. localStorage is synchronous and
/// capped (~5MB), but the whole library is one JSON doc and quota is years
/// of reading events away; sync replaces this seam before quota ever bites.
class LocalStorage implements Storage {
  LocalStorage([this._key = 'marginalia.doc']);

  final String _key;

  @override
  Future<String?> read() async => web.window.localStorage.getItem(_key);

  @override
  Future<void> write(String contents) async =>
      web.window.localStorage.setItem(_key, contents);
}
