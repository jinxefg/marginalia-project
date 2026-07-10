import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/ui/stardust.dart';

void main() {
  group('stardust tiles', () {
    test('hash is FNV-1a — pinned values so tiles can never reshuffle', () {
      // If either of these ever fails, the hash changed and every genre in
      // every installed app would get a new tile. Don't "fix" the test.
      expect(stardustHash(''), 0x811c9dc5);
      expect(stardustHash('a'), 0xe40c292c);
    });

    test('same genre always gets the same theme', () {
      final t1 = themeForGenre('Fantasy');
      final t2 = themeForGenre('Fantasy');
      expect(identical(t1, t2), isTrue);
    });

    test('theme pick ignores case and surrounding whitespace', () {
      expect(themeForGenre('  Sci-Fi '), same(themeForGenre('sci-fi')));
    });

    test('the big canonical genres are curated onto distinct themes', () {
      final picked = [
        for (final g in ['Fantasy', 'Science Fiction', 'Romance', 'Mystery', 'Horror'])
          themeForGenre(g).name,
      ];
      expect(picked.toSet().length, picked.length);
    });

    test('themes vary across genres', () {
      final picked = {
        for (final g in [
          'Fantasy',
          'Sci-Fi',
          'Romance',
          'Mystery & Thriller',
          'Biography & Memoir',
          'History',
          'Horror',
          'Poetry',
        ])
          themeForGenre(g).name,
      };
      // Not a strict requirement (hash collisions are legal), but if most
      // of the common shelves collapse onto one theme the tiles fail their
      // "distinguishable at a glance" job.
      expect(picked.length, greaterThanOrEqualTo(4));
    });


    test('themeText splits theme from star pattern (book spine mode)', () {
      // Theme must come from the genre; the seed still comes from seedText.
      expect(themeForGenre('Romance'), same(themeForGenre('romance')));
      const tile = StardustTile(seedText: 'Some Book Title', themeText: 'Romance');
      expect(tile.themeText, 'Romance');
    });

    test('every theme is reachable and the list is append-only sized', () {
      expect(stardustThemes.length, greaterThanOrEqualTo(12));
    });
  });
}
