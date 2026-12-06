import 'dart:convert';
import 'dart:js_interop';

import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/service/web_bridge_parser.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web/web.dart' as web;

const String _envHostOrigins = String.fromEnvironment('ANX_HOST_ORIGINS');

class WebBridge {
  static bool _initialized = false;
  static WebBridgeOriginPolicy? _originPolicy;

  static WebBridgeOriginPolicy get _policy =>
      _originPolicy ??= WebBridgeOriginPolicy.resolve(
        envOrigins: _envHostOrigins,
        referrer: web.document.referrer,
        locationOrigin: web.window.location.origin,
      );

  static void init(WidgetRef ref) {
    if (!AnxPlatform.isWeb || _initialized) return;
    _initialized = true;

    final policy = _policy;
    AnxLog.info(
      '[WebBridge] Initializing web postMessage listener '
      '(allowed: ${policy.allowedOrigins.join(", ")})',
    );

    web.window.addEventListener(
      'message',
      (web.MessageEvent event) {
        try {
          if (!policy.isAllowed(event.origin)) {
            AnxLog.warning(
              '[WebBridge] Rejected message from untrusted origin: ${event.origin}',
            );
            return;
          }

          if (web.window.parent != web.window &&
              event.source != web.window.parent) {
            return;
          }

          final msg = parseBridgeMessage(event.data?.dartify());
          if (msg == null) return;

          final type = msg['type'];
          AnxLog.info('[WebBridge] Received message from host: $type');

          if (type == 'anx-sync-books' && msg['books'] is List) {
            final List<dynamic> bookList = msg['books'] as List<dynamic>;
            BookDao.webBooks = bookList.map((item) {
              final raw = item is Map
                  ? item
                  : jsonDecode(jsonEncode(item)) as Map<dynamic, dynamic>;
              return parseBridgeBook(raw);
            }).toList();

            BookDao.persistWebBooks();
            AnxLog.info(
              '[WebBridge] Synced ${BookDao.webBooks.length} books from host',
            );
            ref.read(bookListProvider.notifier).refresh();
          } else if (type == 'anx-book-imported' && msg['book'] != null) {
            final raw = msg['book'] is Map
                ? msg['book'] as Map<dynamic, dynamic>
                : jsonDecode(jsonEncode(msg['book'])) as Map<dynamic, dynamic>;
            final newBook = parseBridgeBook(raw);
            BookDao.webBooks.removeWhere((b) => b.filePath == newBook.filePath);
            BookDao.webBooks.insert(0, newBook);
            BookDao.persistWebBooks();
            AnxLog.info('[WebBridge] Book imported from host: ${newBook.title}');
            ref.read(bookListProvider.notifier).refresh();
          }
        } catch (e, st) {
          AnxLog.severe('[WebBridge] Error handling message: $e\n$st');
        }
      }.toJS,
    );

    requestBooks();
  }

  static void _postToHost(Map<String, Object?> data, String actionName) {
    if (!AnxPlatform.isWeb) return;
    final target = _policy.targetOrigin;
    if (target == null) {
      AnxLog.warning(
        '[WebBridge] Skipping $actionName: no valid targetOrigin resolved',
      );
      return;
    }
    try {
      final payload = jsonEncode(data);
      web.window.parent?.postMessage(payload.toJS, target.toJS);
    } catch (e) {
      AnxLog.warning('[WebBridge] Failed to postMessage $actionName: $e');
    }
  }

  static void requestBooks() {
    _postToHost({'type': 'anx-request-books'}, 'requestBooks');
  }

  static void importBook() {
    AnxLog.info('[WebBridge] Requesting host importBook');
    _postToHost({'type': 'anx-request-import'}, 'importBook');
  }

  static void openBook(Book book) {
    AnxLog.info('[WebBridge] Requesting host openBook: ${book.title}');
    _postToHost(
      {
        'type': 'anx-open-book',
        'id': book.id,
        'filePath': book.filePath,
        'title': book.title,
        'author': book.author,
        'lastReadPosition': book.lastReadPosition,
        'readingPercentage': book.readingPercentage,
      },
      'openBook',
    );
  }

  static void deleteBook(Book book) {
    AnxLog.info('[WebBridge] Requesting host deleteBook: ${book.title}');
    _postToHost(
      {
        'type': 'anx-delete-book',
        'id': book.id,
        'filePath': book.filePath,
      },
      'deleteBook',
    );
  }

  static void updateProgress(Book book, double percentage, String cfi) {
    _postToHost(
      {
        'type': 'anx-update-progress',
        'id': book.id,
        'filePath': book.filePath,
        'percentage': percentage,
        'cfi': cfi,
      },
      'updateProgress',
    );
  }
}
