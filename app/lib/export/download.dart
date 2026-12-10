/// Save a text file to wherever the platform puts downloads.
///
/// One seam, two implementations (mirrors `store/storage.dart`):
///   • web  — a Blob + a clicked `<a download>`; the browser saves it.
///   • io   — a native "save as" dialog, then write the file.
///
/// `saveFile({suggestedName, contents, mimeType}) -> Future<SaveOutcome>`.
library;

export 'save_outcome.dart';
export 'download_io.dart' if (dart.library.js_interop) 'download_web.dart';
