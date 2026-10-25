import 'dart:convert';
import 'dart:js_interop';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web/web.dart' as web;

class WebBridge {
  static bool _initialized = false;

  static void init(WidgetRef ref) {
    if (!AnxPlatform.isWeb || _initialized) return;
    _initialized = true;

    AnxLog.info('[WebBridge] Initializing web postMessage listener');

    web.window.addEventListener(
      'message',
      (web.MessageEvent event) {
        try {
          final dynamic rawData = event.data;
          if (rawData == null) return;
          Map<String, dynamic> msg;
          if (rawData is String) {
            msg = jsonDecode(rawData) as Map<String, dynamic>;
          } else {
            try {
              msg = jsonDecode(rawData.toString()) as Map<String, dynamic>;
            } catch (_) {
              return;
            }
          }

          final type = msg['type'];
          AnxLog.info('[WebBridge] Received message from host: $type');

          if (type == 'anx-sync-books' && msg['books'] is List) {
            final List<dynamic> bookList = msg['books'];
            BookDao.webBooks = bookList.map((item) {
              final raw = item is Map ? item : jsonDecode(jsonEncode(item));
              int parsedId = 1;
              if (raw['id'] is int) {
                parsedId = raw['id'];
              } else if (raw['id'] != null) {
                parsedId = int.tryParse(raw['id'].toString()) ??
                    raw['id'].toString().hashCode.abs();
              }
              return Book(
                id: parsedId,
                title: raw['title']?.toString() ?? 'Sin título',
                author: raw['author']?.toString() ?? 'Desconocido',
                coverPath: raw['coverPath']?.toString() ??
                    raw['cover']?.toString() ??
                    '',
                filePath: raw['filePath']?.toString() ?? '',
                lastReadPosition: raw['lastReadPosition']?.toString() ?? '',
                readingPercentage: (raw['readingPercentage'] is num)
                    ? (raw['readingPercentage'] as num).toDouble()
                    : 0.0,
                rating: (raw['rating'] is num)
                    ? (raw['rating'] as num).toDouble()
                    : 0.0,
                isDeleted: false,
                description: raw['description']?.toString() ?? '',
                createTime: DateTime.tryParse(raw['createTime']?.toString() ?? '') ??
                    DateTime.now(),
                updateTime: DateTime.tryParse(raw['updateTime']?.toString() ?? '') ??
                    DateTime.now(),
              );
            }).toList();

            AnxLog.info('[WebBridge] Synced ${BookDao.webBooks.length} books from host');
            ref.read(bookListProvider.notifier).refresh();
          } else if (type == 'anx-book-imported' && msg['book'] != null) {
            final raw = msg['book'] is Map
                ? msg['book']
                : jsonDecode(jsonEncode(msg['book']));
            int parsedId = 1;
            if (raw['id'] is int) {
              parsedId = raw['id'];
            } else if (raw['id'] != null) {
              parsedId = int.tryParse(raw['id'].toString()) ??
                  raw['id'].toString().hashCode.abs();
            }
            final newBook = Book(
              id: parsedId,
              title: raw['title']?.toString() ?? 'Sin título',
              author: raw['author']?.toString() ?? 'Desconocido',
              coverPath: raw['coverPath']?.toString() ??
                  raw['cover']?.toString() ??
                  '',
              filePath: raw['filePath']?.toString() ?? '',
              lastReadPosition: raw['lastReadPosition']?.toString() ?? '',
              readingPercentage: (raw['readingPercentage'] is num)
                  ? (raw['readingPercentage'] as num).toDouble()
                  : 0.0,
              rating: (raw['rating'] is num)
                  ? (raw['rating'] as num).toDouble()
                  : 0.0,
              isDeleted: false,
              description: raw['description']?.toString() ?? '',
              createTime: DateTime.tryParse(raw['createTime']?.toString() ?? '') ??
                  DateTime.now(),
              updateTime: DateTime.tryParse(raw['updateTime']?.toString() ?? '') ??
                  DateTime.now(),
            );
            BookDao.webBooks.removeWhere((b) => b.filePath == newBook.filePath);
            BookDao.webBooks.insert(0, newBook);
            AnxLog.info('[WebBridge] Book imported from host: ${newBook.title}');
            ref.read(bookListProvider.notifier).refresh();
          }
        } catch (e, st) {
          AnxLog.severe('[WebBridge] Error handling message: $e\n$st');
        }
      }.toJS,
    );

    // Ask parent window for books
    requestBooks();
  }

  static void requestBooks() {
    if (!AnxPlatform.isWeb) return;
    try {
      final payload = jsonEncode({'type': 'anx-request-books'});
      web.window.parent?.postMessage(payload.toJS, '*'.toJS);
    } catch (e) {
      AnxLog.warning('[WebBridge] Failed to postMessage requestBooks: $e');
    }
  }

  static void importBook() {
    if (!AnxPlatform.isWeb) return;
    try {
      AnxLog.info('[WebBridge] Requesting host importBook');
      final payload = jsonEncode({'type': 'anx-request-import'});
      web.window.parent?.postMessage(payload.toJS, '*'.toJS);
    } catch (e) {
      AnxLog.warning('[WebBridge] Failed to postMessage importBook: $e');
    }
  }

  static void openBook(Book book) {
    if (!AnxPlatform.isWeb) return;
    try {
      AnxLog.info('[WebBridge] Requesting host openBook: ${book.title}');
      final payload = jsonEncode({
        'type': 'anx-open-book',
        'id': book.id,
        'filePath': book.filePath,
        'title': book.title,
        'author': book.author,
        'lastReadPosition': book.lastReadPosition,
        'readingPercentage': book.readingPercentage,
      });
      web.window.parent?.postMessage(payload.toJS, '*'.toJS);
    } catch (e) {
      AnxLog.warning('[WebBridge] Failed to postMessage openBook: $e');
    }
  }

  static void deleteBook(Book book) {
    if (!AnxPlatform.isWeb) return;
    try {
      AnxLog.info('[WebBridge] Requesting host deleteBook: ${book.title}');
      final payload = jsonEncode({
        'type': 'anx-delete-book',
        'id': book.id,
        'filePath': book.filePath,
      });
      web.window.parent?.postMessage(payload.toJS, '*'.toJS);
    } catch (e) {
      AnxLog.warning('[WebBridge] Failed to postMessage deleteBook: $e');
    }
  }

  static void updateProgress(Book book, double percentage, String cfi) {
    if (!AnxPlatform.isWeb) return;
    try {
      final payload = jsonEncode({
        'type': 'anx-update-progress',
        'id': book.id,
        'filePath': book.filePath,
        'percentage': percentage,
        'cfi': cfi,
      });
      web.window.parent?.postMessage(payload.toJS, '*'.toJS);
    } catch (e) {
      AnxLog.warning('[WebBridge] Failed to postMessage updateProgress: $e');
    }
  }
}
