/// Book search — covers + metadata without Goodreads (their API is dead).
/// Open Library is primary, Google Books the fallback; both are free and
/// keyless. One interface so the UI never knows which answered.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'genres.dart';

class CatalogBook {
  const CatalogBook({
    required this.title,
    this.authors = const [],
    this.isbn13,
    this.coverUrl,
    this.pageCount,
    this.genre,
  });

  final String title;
  final List<String> authors;
  final String? isbn13;
  final String? coverUrl;
  final int? pageCount;

  /// Canonical shelf genre inferred from the catalog's subject data, when
  /// the API returned any. See genres.dart.
  final String? genre;

  String get authorLine => authors.isEmpty ? 'Unknown author' : authors.join(', ');
}

abstract class BookCatalog {
  Future<List<CatalogBook>> search(String query);
}

class OpenLibraryCatalog implements BookCatalog {
  OpenLibraryCatalog(this._client);
  final http.Client _client;

  @override
  Future<List<CatalogBook>> search(String query) async {
    final uri = Uri.https('openlibrary.org', '/search.json', {
      'q': query,
      'fields': 'title,author_name,cover_i,isbn,number_of_pages_median,subject',
      'limit': '20',
    });
    final res = await _client.get(uri);
    if (res.statusCode != 200) {
      throw CatalogException('Open Library returned ${res.statusCode}');
    }
    final doc = jsonDecode(res.body) as Map<String, dynamic>;
    return [
      for (final d in (doc['docs'] as List? ?? const []))
        _fromDoc((d as Map).cast<String, dynamic>()),
    ];
  }

  CatalogBook _fromDoc(Map<String, dynamic> d) {
    final coverId = d['cover_i'];
    final isbns = (d['isbn'] as List? ?? const []).cast<String>();
    return CatalogBook(
      title: d['title'] as String? ?? 'Untitled',
      authors: (d['author_name'] as List? ?? const []).cast<String>(),
      isbn13: isbns.where((i) => i.length == 13).firstOrNull,
      coverUrl: coverId == null
          ? null
          : 'https://covers.openlibrary.org/b/id/$coverId-M.jpg',
      pageCount: (d['number_of_pages_median'] as num?)?.toInt(),
      genre: genreFromSubjects((d['subject'] as List? ?? const []).cast<String>()),
    );
  }
}

class GoogleBooksCatalog implements BookCatalog {
  GoogleBooksCatalog(this._client);
  final http.Client _client;

  @override
  Future<List<CatalogBook>> search(String query) async {
    final uri = Uri.https('www.googleapis.com', '/books/v1/volumes', {
      'q': query,
      'maxResults': '20',
      'printType': 'books',
    });
    final res = await _client.get(uri);
    if (res.statusCode != 200) {
      throw CatalogException('Google Books returned ${res.statusCode}');
    }
    final doc = jsonDecode(res.body) as Map<String, dynamic>;
    return [
      for (final item in (doc['items'] as List? ?? const []))
        _fromVolume(((item as Map)['volumeInfo'] as Map? ?? const {}).cast<String, dynamic>()),
    ];
  }

  CatalogBook _fromVolume(Map<String, dynamic> v) {
    String? isbn13;
    for (final id in (v['industryIdentifiers'] as List? ?? const [])) {
      if ((id as Map)['type'] == 'ISBN_13') isbn13 = id['identifier'] as String?;
    }
    // Google serves covers over http:// by default; force https.
    final thumb = ((v['imageLinks'] as Map?)?['thumbnail'] as String?)
        ?.replaceFirst('http://', 'https://');
    return CatalogBook(
      title: v['title'] as String? ?? 'Untitled',
      authors: (v['authors'] as List? ?? const []).cast<String>(),
      isbn13: isbn13,
      coverUrl: thumb,
      pageCount: (v['pageCount'] as num?)?.toInt(),
      genre: genreFromSubjects((v['categories'] as List? ?? const []).cast<String>()),
    );
  }
}

/// Open Library first; if it errors or comes back empty, try Google Books.
class MergedCatalog implements BookCatalog {
  MergedCatalog(this._primary, this._fallback);

  MergedCatalog.live([http.Client? client])
      : this(
          OpenLibraryCatalog(client ??= http.Client()),
          GoogleBooksCatalog(client),
        );

  final BookCatalog _primary;
  final BookCatalog _fallback;

  @override
  Future<List<CatalogBook>> search(String query) async {
    try {
      final results = await _primary.search(query);
      if (results.isNotEmpty) return results;
    } on Exception {
      // fall through
    }
    return _fallback.search(query);
  }
}

class CatalogException implements Exception {
  CatalogException(this.message);
  final String message;

  @override
  String toString() => 'CatalogException: $message';
}
