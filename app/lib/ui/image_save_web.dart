import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Trigger a browser download of the PNG via a transient object URL + anchor.
Future<String?> saveCardPng(Uint8List bytes, String filename) async {
  try {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'image/png'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..setAttribute('download', filename);
    anchor.click();
    web.URL.revokeObjectURL(url);
    return 'Saved to your downloads';
  } catch (_) {
    return null;
  }
}
