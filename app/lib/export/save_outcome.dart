/// What came of a save request.
enum SaveOutcome {
  /// The file was handed off (downloaded on web, written on desktop).
  saved,

  /// The user dismissed the save dialog.
  canceled,

  /// No save mechanism on this platform/build (e.g. a bare mobile target
  /// with no file picker). Should never happen on the web PWA or desktop.
  unsupported,
}
