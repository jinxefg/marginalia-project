import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/import/kindle_clippings.dart';

const usHighlight = '''
The Dispossessed (Ursula K. Le Guin)
- Your Highlight on page 42 | location 640-642 | Added on Sunday, March 3, 2024 11:15:32 PM

You cannot buy the revolution. You can only be the revolution.
==========
''';

const ukNote = '''
Piranesi (Clarke, Susanna)
- Your Note on location 1204 | Added on Saturday, 3 March 2012 10:47:24

The house as memory palace?
==========
''';

const bookmark = '''
Piranesi (Clarke, Susanna)
- Your Bookmark on page 77 | location 1100 | Added on Sunday, March 3, 2024 9:01:02 AM

==========
''';

const oldFirmware = '''
1984 (Signet Classics) (Orwell, George)
- Highlight on Page 12 | Loc. 170-72 | Added on Saturday, March 03, 2012, 11:15 PM

War is peace.
==========
''';

void main() {
  group('parseMyClippings', () {
    test('parses a modern US-format highlight', () {
      final c = parseMyClippings(usHighlight).single;
      expect(c.type, ClippingType.highlight);
      expect(c.title, 'The Dispossessed');
      expect(c.author, 'Ursula K. Le Guin');
      expect(c.page, '42');
      expect(c.location, '640-642');
      expect(c.text, 'You cannot buy the revolution. You can only be the revolution.');
      expect(c.addedAt, DateTime(2024, 3, 3, 23, 15, 32));
    });

    test('parses UK 24h dates and flips "Last, First" authors', () {
      final c = parseMyClippings(ukNote).single;
      expect(c.type, ClippingType.note);
      expect(c.author, 'Susanna Clarke');
      expect(c.location, '1204');
      expect(c.page, isNull);
      expect(c.addedAt, DateTime(2012, 3, 3, 10, 47, 24));
    });

    test('keeps bookmarks (no text) and old-firmware Loc. syntax', () {
      final clippings = parseMyClippings(bookmark + oldFirmware);
      expect(clippings, hasLength(2));
      expect(clippings[0].type, ClippingType.bookmark);
      expect(clippings[0].text, isEmpty);
      final old = clippings[1];
      expect(old.type, ClippingType.highlight);
      expect(old.title, '1984 (Signet Classics)');
      expect(old.author, 'George Orwell');
      expect(old.page, '12');
      expect(old.location, '170-72');
    });

    test('handles BOM and CRLF line endings', () {
      final raw = '﻿${usHighlight.replaceAll('\n', '\r\n')}';
      final c = parseMyClippings(raw).single;
      expect(c.title, 'The Dispossessed');
      expect(c.text, contains('revolution'));
    });

    test('preserves multi-line highlight text', () {
      const raw = '''
Some Book (Someone)
- Your Highlight on page 1 | location 10 | Added on Sunday, March 3, 2024 1:00:00 PM

First line.
Second line.
==========
''';
      expect(parseMyClippings(raw).single.text, 'First line.\nSecond line.');
    });

    test('skips malformed entries but keeps the good ones', () {
      const junk = '''
Just a stray line with no metadata
==========
''';
      final clippings = parseMyClippings(junk + usHighlight);
      expect(clippings, hasLength(1));
      expect(clippings.single.title, 'The Dispossessed');
    });

    test('empty input yields nothing', () {
      expect(parseMyClippings(''), isEmpty);
      expect(parseMyClippings('=========='), isEmpty);
    });

    test('roman-numeral pages parse', () {
      const raw = '''
Preface Book (Author Name)
- Your Highlight on page xi | location 55 | Added on Sunday, March 3, 2024 1:00:00 PM

Front matter wisdom.
==========
''';
      expect(parseMyClippings(raw).single.page, 'xi');
    });

    test('AM/PM conversion: 12 AM is hour 0, 12 PM is hour 12', () {
      DateTime? at(String time) => parseClippingDate(
          'Added on Sunday, March 3, 2024 $time');
      expect(at('12:05:00 AM')!.hour, 0);
      expect(at('12:05:00 PM')!.hour, 12);
    });
  });

  group('splitTitleAuthor', () {
    test('takes the LAST parenthetical as author', () {
      final (title, author) = splitTitleAuthor('1984 (Signet Classics) (Orwell, George)');
      expect(title, '1984 (Signet Classics)');
      expect(author, 'George Orwell');
    });

    test('no parenthetical means empty author', () {
      final (title, author) = splitTitleAuthor('My Clippings Test Doc');
      expect(title, 'My Clippings Test Doc');
      expect(author, isEmpty);
    });

    test('author without comma is kept verbatim', () {
      final (_, author) = splitTitleAuthor('Book (bell hooks)');
      expect(author, 'bell hooks');
    });
  });

  group('dedupeHighlights', () {
    KindleClipping h(String title, String text) => KindleClipping(
          title: title,
          author: '',
          type: ClippingType.highlight,
          text: text,
        );

    test('drops the shorter version when a highlight was extended', () {
      final result = dedupeHighlights([
        h('Book', 'You cannot buy the revolution.'),
        h('Book', 'You cannot buy the revolution. You can only be the revolution.'),
      ]);
      expect(result, hasLength(1));
      expect(result.single.text, endsWith('be the revolution.'));
    });

    test('collapses exact duplicates, keeps first', () {
      final a = h('Book', 'Same text.');
      final b = h('Book', 'Same text.');
      final result = dedupeHighlights([a, b]);
      expect(result, hasLength(1));
      expect(identical(result.single, a), isTrue);
    });

    test('same text in different books is NOT deduped', () {
      final result = dedupeHighlights([
        h('Book One', 'Call me Ishmael.'),
        h('Book Two', 'Call me Ishmael.'),
      ]);
      expect(result, hasLength(2));
    });

    test('notes and bookmarks pass through untouched', () {
      const note = KindleClipping(
        title: 'Book',
        author: '',
        type: ClippingType.note,
        text: 'You cannot buy',
      );
      final result = dedupeHighlights([
        note,
        h('Book', 'You cannot buy the revolution.'),
      ]);
      expect(result, hasLength(2));
    });
  });
}
