/// Parser for Kindle's `My Clippings.txt` — the highlights file every Kindle
/// keeps at the USB root. There is no official Kindle API; this file is the
/// one legitimate integration, and it feeds Marginalia's quotes-first core.
///
/// Format (one entry, `==========` separator):
///
///   The Dispossessed (Ursula K. Le Guin)
///   - Your Highlight on page 42 | location 640-642 | Added on Sunday, March 3, 2024 11:15:32 PM
///
///   The highlighted text.
///   ==========
///
/// Known variants handled: old firmware ("- Highlight on Page 42 | Loc. 640-42"),
/// location-only entries ("at location 640-642"), notes and bookmarks, UK/24h
/// dates, CRLF endings, stray BOMs, multi-line highlight text.
/// Non-English device languages are NOT handled in v0 (metadata words are
/// localized on those devices).
library;

enum ClippingType { highlight, note, bookmark, unknown }

class KindleClipping {
  const KindleClipping({
    required this.title,
    required this.author,
    required this.type,
    required this.text,
    this.page,
    this.location,
    this.addedAt,
  });

  final String title;

  /// Empty string when the title line had no author parenthetical.
  final String author;
  final ClippingType type;
  final String text;
  final String? page;
  final String? location;
  final DateTime? addedAt;

  /// "page 42 · loc 640-642" — for display on a quote card.
  String get locationLabel {
    final parts = [
      if (page != null) 'page $page',
      if (location != null) 'loc $location',
    ];
    return parts.join(' · ');
  }
}

const _separator = '==========';

final _metaLine = RegExp(
  r'^-\s*(?:Your\s+)?(Highlight|Note|Bookmark|Clip)\b',
  caseSensitive: false,
);
final _pageRe = RegExp(r'\bpage\s+([ivxlcdm\d]+(?:-[ivxlcdm\d]+)?)', caseSensitive: false);
final _locationRe = RegExp(r'\b(?:location|loc\.?)\s+(\d+(?:-\d+)?)', caseSensitive: false);

const _months = {
  'january': 1, 'february': 2, 'march': 3, 'april': 4, 'may': 5, 'june': 6,
  'july': 7, 'august': 8, 'september': 9, 'october': 10, 'november': 11,
  'december': 12,
};

// "Added on Sunday, March 3, 2024 11:15:32 PM" (US)
final _usDate = RegExp(
  r'Added on\s+\w+,\s*(\w+)\s+(\d{1,2}),\s*(\d{4}),?\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(AM|PM)',
  caseSensitive: false,
);
// "Added on Saturday, 3 March 2012 10:47:24" (UK, 24h)
final _ukDate = RegExp(
  r'Added on\s+\w+,\s*(\d{1,2})\s+(\w+)\s+(\d{4}),?\s+(\d{1,2}):(\d{2})(?::(\d{2}))?',
  caseSensitive: false,
);

DateTime? parseClippingDate(String metaLine) {
  final us = _usDate.firstMatch(metaLine);
  if (us != null) {
    final month = _months[us.group(1)!.toLowerCase()];
    if (month == null) return null;
    var hour = int.parse(us.group(4)!) % 12;
    if (us.group(7)!.toUpperCase() == 'PM') hour += 12;
    return DateTime(
      int.parse(us.group(3)!), month, int.parse(us.group(2)!),
      hour, int.parse(us.group(5)!), int.parse(us.group(6) ?? '0'),
    );
  }
  final uk = _ukDate.firstMatch(metaLine);
  if (uk != null) {
    final month = _months[uk.group(2)!.toLowerCase()];
    if (month == null) return null;
    return DateTime(
      int.parse(uk.group(3)!), month, int.parse(uk.group(1)!),
      int.parse(uk.group(4)!), int.parse(uk.group(5)!),
      int.parse(uk.group(6) ?? '0'),
    );
  }
  return null;
}

/// Split "Title (Author)" — the author is the LAST parenthetical, because
/// titles themselves often contain parens ("1984 (Signet Classics) (Orwell, George)").
(String, String) splitTitleAuthor(String line) {
  final m = RegExp(r'^(.*)\(([^()]*)\)\s*$').firstMatch(line.trim());
  if (m == null) return (line.trim(), '');
  final title = m.group(1)!.trim();
  var author = m.group(2)!.trim();
  // Kindle usually writes "Last, First" — flip a single-comma form.
  final comma = author.split(',');
  if (comma.length == 2) {
    author = '${comma[1].trim()} ${comma[0].trim()}'.trim();
  }
  return (title.isEmpty ? line.trim() : title, author);
}

ClippingType _typeOf(String metaLine) {
  final m = _metaLine.firstMatch(metaLine);
  return switch (m?.group(1)!.toLowerCase()) {
    'highlight' || 'clip' => ClippingType.highlight,
    'note' => ClippingType.note,
    'bookmark' => ClippingType.bookmark,
    _ => ClippingType.unknown,
  };
}

String _clean(String s) => s.replaceAll('﻿', '').replaceAll('\r', '');

/// Parse the whole file. Malformed entries are skipped, never thrown on —
/// a half-corrupt clippings file should still import everything readable.
List<KindleClipping> parseMyClippings(String raw) {
  final entries = _clean(raw).split(_separator);
  final out = <KindleClipping>[];
  for (final entry in entries) {
    final lines = entry.split('\n');
    // First non-empty line = title, next = metadata, rest = text.
    var i = 0;
    while (i < lines.length && lines[i].trim().isEmpty) {
      i++;
    }
    if (i >= lines.length) continue;
    final titleLine = lines[i].trim();
    var j = i + 1;
    while (j < lines.length && lines[j].trim().isEmpty) {
      j++;
    }
    if (j >= lines.length) continue;
    final metaLine = lines[j].trim();
    if (!_metaLine.hasMatch(metaLine)) continue;

    final text = lines.sublist(j + 1).join('\n').trim();
    final type = _typeOf(metaLine);
    // Bookmarks have no text by design; anything else without text is noise.
    if (type != ClippingType.bookmark && text.isEmpty) continue;

    final (title, author) = splitTitleAuthor(titleLine);
    out.add(KindleClipping(
      title: title,
      author: author,
      type: type,
      text: text,
      page: _pageRe.firstMatch(metaLine)?.group(1),
      location: _locationRe.firstMatch(metaLine)?.group(1),
      addedAt: parseClippingDate(metaLine),
    ));
  }
  return out;
}

/// Kindle re-records a highlight every time you extend it, leaving the stale
/// shorter version in the file. Drop a highlight when another highlight from
/// the same book fully contains its text (keeping the longest), and collapse
/// exact duplicates.
List<KindleClipping> dedupeHighlights(List<KindleClipping> clippings) {
  final result = <KindleClipping>[];
  final byBook = <String, List<KindleClipping>>{};
  for (final c in clippings) {
    if (c.type == ClippingType.highlight) {
      (byBook[c.title] ??= []).add(c);
    }
  }
  final dropped = <KindleClipping>{};
  for (final group in byBook.values) {
    for (final a in group) {
      for (final b in group) {
        if (identical(a, b) || dropped.contains(a)) continue;
        if (b.text.length > a.text.length && b.text.contains(a.text)) {
          dropped.add(a);
        } else if (b.text == a.text && !dropped.contains(b) && group.indexOf(b) < group.indexOf(a)) {
          dropped.add(a); // exact dupe: keep the first occurrence
        }
      }
    }
  }
  for (final c in clippings) {
    if (!dropped.contains(c)) result.add(c);
  }
  return result;
}
