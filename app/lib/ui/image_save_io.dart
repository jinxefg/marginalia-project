import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Write the PNG into the app documents directory and return its path.
Future<String?> saveCardPng(Uint8List bytes, String filename) async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(bytes, flush: true);
    return 'Saved to ${file.path}';
  } catch (_) {
    return null;
  }
}
