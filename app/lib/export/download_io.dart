import 'dart:io';

import 'package:file_selector/file_selector.dart';

import 'save_outcome.dart';

/// Desktop/VM: a native "save as" dialog, then write the file. On a target
/// with no file picker the plugin throws [UnimplementedError] — reported as
/// [SaveOutcome.unsupported] rather than crashing the export.
Future<SaveOutcome> saveFile({
  required String suggestedName,
  required String contents,
  required String mimeType,
}) async {
  try {
    final location = await getSaveLocation(suggestedName: suggestedName);
    if (location == null) return SaveOutcome.canceled;
    await File(location.path).writeAsString(contents, flush: true);
    return SaveOutcome.saved;
  } on UnimplementedError {
    return SaveOutcome.unsupported;
  }
}
