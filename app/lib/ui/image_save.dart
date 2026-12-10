import 'dart:typed_data';

import 'image_save_io.dart'
    if (dart.library.js_interop) 'image_save_web.dart' as platform;

/// Save a rendered PNG of the recap card. On web this triggers a browser
/// download; on io targets it writes into the app's documents directory.
/// Returns a short human-readable note about where it went (for a SnackBar),
/// or null if the platform couldn't save.
///
/// The js_interop plumbing lives in the web impl so this import graph stays
/// VM-safe — widget tests (flutter test) run on the VM and must still compile.
Future<String?> saveCardPng(Uint8List bytes, String filename) =>
    platform.saveCardPng(bytes, filename);
