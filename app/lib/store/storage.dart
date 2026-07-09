import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Minimal persistence seam: the store serializes to one JSON document.
/// v0 keeps it in a single file; if sync ever lands, this is the interface
/// a synced backend replaces.
abstract class Storage {
  Future<String?> read();
  Future<void> write(String contents);
}

class InMemoryStorage implements Storage {
  String? _doc;

  @override
  Future<String?> read() async => _doc;

  @override
  Future<void> write(String contents) async => _doc = contents;
}

class JsonFileStorage implements Storage {
  JsonFileStorage([this._fileName = 'marginalia.json']);

  final String _fileName;
  File? _file;

  Future<File> _resolve() async {
    if (_file != null) return _file!;
    final dir = await getApplicationDocumentsDirectory();
    return _file = File('${dir.path}/$_fileName');
  }

  @override
  Future<String?> read() async {
    final f = await _resolve();
    if (!await f.exists()) return null;
    return f.readAsString();
  }

  @override
  Future<void> write(String contents) async {
    final f = await _resolve();
    // Write-then-rename so a crash mid-write can't corrupt the library.
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(contents, flush: true);
    await tmp.rename(f.path);
  }
}
