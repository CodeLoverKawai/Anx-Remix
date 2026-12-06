import 'package:anx_reader/dao/web_book_storage_codec.dart';
import 'package:anx_reader/models/book.dart';
import 'package:web/web.dart' as web;

const String _storageKey = 'anx_web_books_v1';

/// Persists `BookDao.webBooks` in `window.localStorage` so standalone Web
/// sessions keep library metadata and reading progress across page reloads.
class WebBookStorage {
  static List<Book> load() {
    try {
      final raw = web.window.localStorage.getItem(_storageKey);
      return decodeWebBooks(raw);
    } catch (_) {
      return <Book>[];
    }
  }

  static void save(List<Book> books) {
    try {
      web.window.localStorage.setItem(_storageKey, encodeWebBooks(books));
    } catch (_) {
      // Ignore quota or private-mode storage errors gracefully.
    }
  }
}
