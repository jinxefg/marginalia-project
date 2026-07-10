/// Bulk genre lookup for books already in the library (Goodreads CSV
/// imports carry no genre data). Google Books by ISBN first — one precise
/// request — then Open Library title/author search as the fallback. Both
/// keyless; failures just leave the book uncategorized.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'genres.dart';

class GenreLookup {
  GenreLookup([http.Client? client]) : _client = client ?? http.Client();

  final http.Client _client;

  /// Best-effort genre for one book, or null.
  Future<String?> lookup(Book book) async {
    if (book.isbn13 != null) {
      final g = await _fromGoogleBooks('isbn:${book.isbn13}');
      // "Fiction" is Google's shrug — worth keeping only if nothing better.
      if (g != null && g != 'Fiction') return g;
      final ol = await _fromOpenLibrary(book);
      return ol ?? g;
    }
    return await _fromOpenLibrary(book) ??
        await _fromGoogleBooks('intitle:${book.title}');
  }

  Future<String?> _fromGoogleBooks(String query) async {
    try {
      final uri = Uri.https('www.googleapis.com', '/books/v1/volumes', {
        'q': query,
        'maxResults': '3',
        'printType': 'books',
      });
      final res = await _client.get(uri);
      if (res.statusCode != 200) return null;
      final doc = jsonDecode(res.body) as Map<String, dynamic>;
      final subjects = <String>[
        for (final item in (doc['items'] as List? ?? const []))
          ...((((item as Map)['volumeInfo'] as Map?)?['categories'] as List? ??
                  const [])
              .cast<String>()),
      ];
      return genreFromSubjects(subjects);
    } on Exception {
      return null;
    }
  }

  Future<String?> _fromOpenLibrary(Book book) async {
    try {
      final uri = Uri.https('openlibrary.org', '/search.json', {
        'title': book.title,
        if (book.authors.isNotEmpty) 'author': book.authors.first,
        'fields': 'subject',
        'limit': '3',
      });
      final res = await _client.get(uri);
      if (res.statusCode != 200) return null;
      final doc = jsonDecode(res.body) as Map<String, dynamic>;
      final subjects = <String>[
        for (final d in (doc['docs'] as List? ?? const []))
          ...(((d as Map)['subject'] as List? ?? const []).cast<String>()),
      ];
      return genreFromSubjects(subjects);
    } on Exception {
      return null;
    }
  }
}
