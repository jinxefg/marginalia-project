import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:marginalia/catalog/catalog.dart';

const olBody = '''
{"docs": [{
  "title": "The Dispossessed",
  "author_name": ["Ursula K. Le Guin"],
  "cover_i": 12345,
  "isbn": ["0060512750", "9780060512750"],
  "number_of_pages_median": 387
}]}
''';

const gbBody = '''
{"items": [{"volumeInfo": {
  "title": "Piranesi",
  "authors": ["Susanna Clarke"],
  "pageCount": 272,
  "industryIdentifiers": [
    {"type": "ISBN_10", "identifier": "1635575635"},
    {"type": "ISBN_13", "identifier": "9781635575637"}
  ],
  "imageLinks": {"thumbnail": "http://books.google.com/thumb.jpg"}
}}]}
''';

http.Client clientFor(Map<String, String> hostBodies, {int status = 200}) =>
    MockClient((req) async {
      final body = hostBodies[req.url.host];
      if (body == null) return http.Response('not found', 404);
      return http.Response(body, status,
          headers: {'content-type': 'application/json'});
    });

void main() {
  test('Open Library results map covers, isbn13, and pages', () async {
    final catalog = OpenLibraryCatalog(clientFor({'openlibrary.org': olBody}));
    final book = (await catalog.search('dispossessed')).single;
    expect(book.title, 'The Dispossessed');
    expect(book.authorLine, 'Ursula K. Le Guin');
    expect(book.isbn13, '9780060512750');
    expect(book.coverUrl, 'https://covers.openlibrary.org/b/id/12345-M.jpg');
    expect(book.pageCount, 387);
  });

  test('Google Books results pick ISBN_13 and force https covers', () async {
    final catalog = GoogleBooksCatalog(clientFor({'www.googleapis.com': gbBody}));
    final book = (await catalog.search('piranesi')).single;
    expect(book.isbn13, '9781635575637');
    expect(book.coverUrl, startsWith('https://'));
    expect(book.pageCount, 272);
  });

  test('merged catalog prefers Open Library', () async {
    final catalog = MergedCatalog(
      OpenLibraryCatalog(clientFor({'openlibrary.org': olBody})),
      GoogleBooksCatalog(clientFor({'www.googleapis.com': gbBody})),
    );
    final results = await catalog.search('anything');
    expect(results.single.title, 'The Dispossessed');
  });

  test('merged catalog falls back to Google Books on primary error', () async {
    final catalog = MergedCatalog(
      OpenLibraryCatalog(clientFor(const {})), // 404s
      GoogleBooksCatalog(clientFor({'www.googleapis.com': gbBody})),
    );
    final results = await catalog.search('anything');
    expect(results.single.title, 'Piranesi');
  });

  test('merged catalog falls back when primary is merely empty', () async {
    final catalog = MergedCatalog(
      OpenLibraryCatalog(clientFor({'openlibrary.org': jsonEncode({'docs': []})})),
      GoogleBooksCatalog(clientFor({'www.googleapis.com': gbBody})),
    );
    final results = await catalog.search('anything');
    expect(results.single.title, 'Piranesi');
  });
}
