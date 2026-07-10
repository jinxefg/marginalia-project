/// Bulk metadata enrichment for books already in the library. Goodreads
/// CSV exports carry no covers, genres, or (often) page counts — this
/// fills the gaps from the Internet Archive's Open Library plus Google
/// Books, both keyless. Existing fields are never overwritten: enrichment
/// only fills what's missing.
///
/// Sources, in order of precision:
///   1. Google Books by ISBN — one exact record.
///   2. Open Library search by ISBN — exact, different corpus.
///   3. Open Library search by title + author — fuzzy but broad.
///   4. Open Library covers CDN by ISBN (`default=false` 404s on a miss,
///      so a 200 is a real cover) — covers-only last resort.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'genres.dart';

/// What one lookup found. Any field may be null; the caller merges into
/// the book, filling only blanks.
class BookMeta {
  const BookMeta({this.coverUrl, this.pageCount, this.genre});

  final String? coverUrl;
  final int? pageCount;
  final String? genre;

  bool get isEmpty => coverUrl == null && pageCount == null && genre == null;

  /// Field-wise "first source wins": this, then [other] for the blanks.
  BookMeta merge(BookMeta other) => BookMeta(
        coverUrl: coverUrl ?? other.coverUrl,
        pageCount: pageCount ?? other.pageCount,
        genre: genre ?? other.genre,
      );
}

class MetadataEnricher {
  MetadataEnricher([http.Client? client]) : _client = client ?? http.Client();

  final http.Client _client;

  /// True if [book] is missing anything enrichment can supply.
  static bool needsMeta(Book b) =>
      b.coverUrl == null || b.pageCount == null || b.genre == null;

  /// Best-effort metadata for one book. Stops querying as soon as every
  /// missing field is filled; network failures just yield what was found.
  Future<BookMeta> lookup(Book book) async {
    var meta = const BookMeta();
    // "Fiction" is Google's shrug — held back as a last resort so a more
    // specific genre from Open Library can still win.
    String? shrug;
    bool done() =>
        (book.coverUrl != null || meta.coverUrl != null) &&
        (book.pageCount != null || meta.pageCount != null) &&
        (book.genre != null || meta.genre != null);

    if (book.isbn13 != null) {
      var gb = await _fromGoogleBooks('isbn:${book.isbn13}');
      if (gb.genre == 'Fiction') {
        shrug = 'Fiction';
        gb = BookMeta(coverUrl: gb.coverUrl, pageCount: gb.pageCount);
      }
      meta = meta.merge(gb);
      if (done()) return meta;
      meta = meta.merge(await _fromOpenLibrary(q: 'isbn:${book.isbn13}'));
      if (done()) return meta;
    }
    meta = meta.merge(await _fromOpenLibrary(
      title: book.title,
      author: book.authors.isEmpty ? null : book.authors.first,
    ));
    if (done()) return meta;
    if (book.isbn13 == null) {
      meta = meta.merge(await _fromGoogleBooks('intitle:${book.title}'));
      if (done()) return meta;
    }
    // Covers-only last resort: the OL covers CDN by ISBN.
    if (meta.coverUrl == null && book.coverUrl == null && book.isbn13 != null) {
      meta = meta.merge(await _coverByIsbn(book.isbn13!));
    }
    if (meta.genre == null && shrug != null) {
      meta = meta.merge(BookMeta(genre: shrug));
    }
    return meta;
  }

  Future<BookMeta> _fromGoogleBooks(String query) async {
    try {
      final uri = Uri.https('www.googleapis.com', '/books/v1/volumes', {
        'q': query,
        'maxResults': '3',
        'printType': 'books',
      });
      final res = await _client.get(uri);
      if (res.statusCode != 200) return const BookMeta();
      final doc = jsonDecode(res.body) as Map<String, dynamic>;
      String? cover;
      int? pages;
      final subjects = <String>[];
      for (final item in (doc['items'] as List? ?? const [])) {
        final v = ((item as Map)['volumeInfo'] as Map? ?? const {})
            .cast<String, dynamic>();
        // Google serves covers over http:// by default; force https.
        cover ??= ((v['imageLinks'] as Map?)?['thumbnail'] as String?)
            ?.replaceFirst('http://', 'https://');
        final p = (v['pageCount'] as num?)?.toInt();
        if (pages == null && p != null && p > 0) pages = p;
        subjects.addAll(
            (v['categories'] as List? ?? const []).cast<String>());
      }
      return BookMeta(
        coverUrl: cover,
        pageCount: pages,
        genre: genreFromSubjects(subjects),
      );
    } on Exception {
      return const BookMeta();
    }
  }

  Future<BookMeta> _fromOpenLibrary({
    String? q,
    String? title,
    String? author,
  }) async {
    try {
      final uri = Uri.https('openlibrary.org', '/search.json', {
        'q': ?q,
        'title': ?title,
        'author': ?author,
        'fields': 'cover_i,number_of_pages_median,subject',
        'limit': '3',
      });
      final res = await _client.get(uri);
      if (res.statusCode != 200) return const BookMeta();
      final doc = jsonDecode(res.body) as Map<String, dynamic>;
      String? cover;
      int? pages;
      final subjects = <String>[];
      for (final d in (doc['docs'] as List? ?? const [])) {
        final m = (d as Map).cast<String, dynamic>();
        final coverId = m['cover_i'];
        cover ??= coverId == null
            ? null
            : 'https://covers.openlibrary.org/b/id/$coverId-M.jpg';
        final p = (m['number_of_pages_median'] as num?)?.toInt();
        if (pages == null && p != null && p > 0) pages = p;
        subjects.addAll((m['subject'] as List? ?? const []).cast<String>());
      }
      return BookMeta(
        coverUrl: cover,
        pageCount: pages,
        genre: genreFromSubjects(subjects),
      );
    } on Exception {
      return const BookMeta();
    }
  }

  /// `default=false` makes a missing cover a 404 instead of a 1×1 blank —
  /// a 200 here is a real image, safe to keep as the book's cover URL.
  Future<BookMeta> _coverByIsbn(String isbn13) async {
    try {
      final probe = Uri.parse(
          'https://covers.openlibrary.org/b/isbn/$isbn13-S.jpg?default=false');
      final res = await _client.get(probe);
      if (res.statusCode != 200 || res.bodyBytes.length < 100) {
        return const BookMeta();
      }
      return BookMeta(
        coverUrl: 'https://covers.openlibrary.org/b/isbn/$isbn13-M.jpg',
      );
    } on Exception {
      return const BookMeta();
    }
  }
}
