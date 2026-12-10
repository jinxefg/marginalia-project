import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'save_outcome.dart';

/// Browser: build a Blob from the UTF-8 bytes, point a hidden `<a download>`
/// at an object URL, and click it. This is the one download path that works
/// across every browser the PWA runs in. (On an iOS home-screen PWA the file
/// may open in a preview you then "Save to Files" from rather than saving
/// straight away — a share-sheet path is the planned follow-up.)
Future<SaveOutcome> saveFile({
  required String suggestedName,
  required String contents,
  required String mimeType,
}) async {
  final bytes = Uint8List.fromList(utf8.encode(contents));
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = suggestedName
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  // Revoking immediately can abort the download in some browsers; give it a
  // beat, then free the blob so a big library export doesn't leak memory.
  Timer(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
  return SaveOutcome.saved;
}
