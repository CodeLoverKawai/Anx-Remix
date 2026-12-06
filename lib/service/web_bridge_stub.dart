import 'package:anx_reader/models/book.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// No-op [WebBridge] implementation for non-Web (VM/native) platforms.
class WebBridge {
  static void init(WidgetRef ref) {}

  static void requestBooks() {}

  static void importBook() {}

  static void openBook(Book book) {}

  static void deleteBook(Book book) {}

  static void updateProgress(Book book, double percentage, String cfi) {}
}
