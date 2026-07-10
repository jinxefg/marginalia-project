/// Rough reading-time estimates from page counts. Pure Dart.
///
/// The constant is the widely used casual-reading average (~40 pages/hour,
/// i.e. 1.5 min/page). It's an orientation figure, not a promise — the UI
/// always prefixes with ≈.
library;

const double _pagesPerHour = 40;

/// "≈ 8h" / "≈ 2h 30m" / "≈ 45m" for [pages] pages, or null when the
/// estimate would be meaningless (no pages).
String? timeToRead(int? pages) {
  if (pages == null || pages <= 0) return null;
  final minutes = (pages / _pagesPerHour * 60).round();
  if (minutes < 60) return '≈ ${minutes < 5 ? 5 : minutes}m';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  // Round to the nearest half hour above 60m — false precision reads silly.
  if (m < 15) return '≈ ${h}h';
  if (m < 45) return '≈ ${h}h 30m';
  return '≈ ${h + 1}h';
}

/// Time left in a book given total pages and pages already logged.
String? timeLeft({required int? pageCount, required int pagesLogged}) {
  if (pageCount == null || pageCount <= 0) return null;
  final remaining = pageCount - pagesLogged;
  if (remaining <= 0) return null;
  final t = timeToRead(remaining);
  return t == null ? null : '$t left';
}
