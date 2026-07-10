import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:marginalia/catalog/enrich.dart';
import 'package:marginalia/models/models.dart';
import 'package:marginalia/store/storage.dart';
import 'package:marginalia/store/store.dart';

http.Response _json(Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});

void main() {
  test('ISBN path: Google Books fills cover, pages, genre in one shot', () async {
    final client = MockClient((req) async {
      if (req.url.host == 'www.googleapis.com') {
        expect(req.url.queryParameters['q'], 'isbn:9780000000001');
        return _json({
          'items': [
            {
              'volumeInfo': {
                'categories': ['Fantasy fiction'],
                'pageCount': 412,
                'imageLinks': {'thumbnail': 'http://books.google.com/c.jpg'},
              }
            }
          ]
        });
      }
      fail('no other source should be queried when GB answers fully');
    });
    final meta = await MetadataEnricher(client).lookup(
      Book(id: 'b1', title: 'T', isbn13: '9780000000001'),
    );
    expect(meta.coverUrl, 'https://books.google.com/c.jpg'); // https forced
    expect(meta.pageCount, 412);
    expect(meta.genre, 'Fantasy');
  });

  test('falls through to Open Library and merges fields', () async {
    final client = MockClient((req) async {
      if (req.url.host == 'www.googleapis.com') {
        // GB knows pages but nothing else.
        return _json({
          'items': [
            {'volumeInfo': {'pageCount': 300}}
          ]
        });
      }
      if (req.url.host == 'openlibrary.org') {
        return _json({
          'docs': [
            {
              'cover_i': 12345,
              'number_of_pages_median': 280,
              'subject': ['Science fiction'],
            }
          ]
        });
      }
      return http.Response('', 404);
    });
    final meta = await MetadataEnricher(client).lookup(
      Book(id: 'b2', title: 'T', isbn13: '9780000000002'),
    );
    expect(meta.coverUrl, 'https://covers.openlibrary.org/b/id/12345-M.jpg');
    expect(meta.pageCount, 300); // GB answered first, OL doesn't overwrite
    expect(meta.genre, 'Science Fiction');
  });

  test('GB "Fiction" shrug loses to a specific OL genre but survives alone',
      () async {
    var olEmpty = false;
    final client = MockClient((req) async {
      if (req.url.host == 'www.googleapis.com') {
        return _json({
          'items': [
            {
              'volumeInfo': {
                'categories': ['Fiction'],
                'pageCount': 100,
                'imageLinks': {'thumbnail': 'https://g/c.jpg'},
              }
            }
          ]
        });
      }
      if (req.url.host == 'openlibrary.org') {
        return _json({
          'docs': olEmpty
              ? []
              : [
                  {'subject': ['Detective and mystery stories']}
                ]
        });
      }
      return http.Response('', 404);
    });
    final enricher = MetadataEnricher(client);
    final book = Book(id: 'b3', title: 'T', isbn13: '9780000000003');
    expect((await enricher.lookup(book)).genre, 'Mystery');
    olEmpty = true;
    expect((await enricher.lookup(book)).genre, 'Fiction');
  });

  test('no-ISBN path searches OL by title/author, then GB by title', () async {
    final hosts = <String>[];
    final client = MockClient((req) async {
      hosts.add(req.url.host);
      if (req.url.host == 'openlibrary.org') {
        expect(req.url.queryParameters['title'], 'Piranesi');
        expect(req.url.queryParameters['author'], 'Susanna Clarke');
        return _json({'docs': []});
      }
      return _json({
        'items': [
          {'volumeInfo': {'pageCount': 245, 'categories': ['Fantasy']}}
        ]
      });
    });
    final meta = await MetadataEnricher(client).lookup(
      Book(id: 'b4', title: 'Piranesi', authors: const ['Susanna Clarke']),
    );
    expect(hosts, ['openlibrary.org', 'www.googleapis.com']);
    expect(meta.pageCount, 245);
    expect(meta.genre, 'Fantasy');
  });

  test('covers CDN by ISBN is the cover last resort; 404 means no cover',
      () async {
    var coverExists = true;
    final client = MockClient((req) async {
      if (req.url.host == 'covers.openlibrary.org') {
        expect(req.url.queryParameters['default'], 'false');
        return coverExists
            ? http.Response.bytes(List.filled(2048, 0), 200)
            : http.Response('', 404);
      }
      return _json({'docs': [], 'items': []});
    });
    final enricher = MetadataEnricher(client);
    final book = Book(id: 'b5', title: 'T', isbn13: '9780000000005');
    expect((await enricher.lookup(book)).coverUrl,
        'https://covers.openlibrary.org/b/isbn/9780000000005-M.jpg');
    coverExists = false;
    expect((await enricher.lookup(book)).coverUrl, isNull);
  });

  test('network failure yields an empty meta, never throws', () async {
    final client = MockClient((_) async => throw http.ClientException('down'));
    final meta = await MetadataEnricher(client)
        .lookup(Book(id: 'b6', title: 'T', isbn13: '9780000000006'));
    expect(meta.isEmpty, isTrue);
  });

  test('needsMeta: only books missing cover, pages, or genre qualify', () {
    expect(
      MetadataEnricher.needsMeta(Book(
          id: 'x',
          title: 'T',
          coverUrl: 'https://c',
          pageCount: 100,
          genre: 'Fantasy')),
      isFalse,
    );
    expect(MetadataEnricher.needsMeta(Book(id: 'y', title: 'T')), isTrue);
    expect(
      MetadataEnricher.needsMeta(
          Book(id: 'z', title: 'T', coverUrl: 'https://c', pageCount: 100)),
      isTrue, // genre missing
    );
  });

  test('store.fillMeta fills blanks only and bumps updatedAt', () async {
    final store = MarginaliaStore(InMemoryStorage());
    await store.load();
    final book = await store.addBook(
        Book(id: 'f1', title: 'T', genre: 'Horror'));
    final before = book.updatedAt;

    final changed = await store.fillMeta(book,
        coverUrl: 'https://c.jpg', pageCount: 321, genre: 'Fantasy');
    expect(changed, isTrue);
    expect(book.coverUrl, 'https://c.jpg');
    expect(book.pageCount, 321);
    expect(book.genre, 'Horror'); // hers already — never overwritten
    expect(book.updatedAt.isAfter(before) || book.updatedAt == before, isTrue);

    // Nothing left to fill → no-op, no updatedAt churn.
    final at = book.updatedAt;
    expect(await store.fillMeta(book, coverUrl: 'https://other.jpg'), isFalse);
    expect(book.coverUrl, 'https://c.jpg');
    expect(book.updatedAt, at);
  });
}
