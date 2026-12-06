import 'package:anx_reader/models/book.dart';

/// No-op Web book persistence on non-Web platforms.
class WebBookStorage {
  static List<Book> load() => <Book>[];

  static void save(List<Book> books) {}
}
