import 'package:anx_reader/dao/web_book_storage_codec.dart';
import 'package:anx_reader/models/book.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WebBookStorageCodec', () {
    test('round-trips a list of Books through JSON', () {
      final created = DateTime.utc(2026, 1, 10, 8, 30);
      final updated = DateTime.utc(2026, 10, 25, 14, 0);
      final books = [
        Book(
          id: 7,
          title: 'Dune',
          coverPath: 'cover/dune.jpg',
          filePath: 'file/dune.epub',
          lastReadPosition: 'epubcfi(/6/4)',
          readingPercentage: 0.42,
          author: 'Frank Herbert',
          isDeleted: false,
          description: 'Arrakis',
          rating: 5.0,
          groupId: 2,
          md5: 'deadbeef',
          createTime: created,
          updateTime: updated,
        ),
      ];

      final encoded = encodeWebBooks(books);
      final decoded = decodeWebBooks(encoded);

      expect(decoded.length, 1);
      final b = decoded.first;
      expect(b.id, 7);
      expect(b.title, 'Dune');
      expect(b.author, 'Frank Herbert');
      expect(b.coverPath, 'cover/dune.jpg');
      expect(b.filePath, 'file/dune.epub');
      expect(b.lastReadPosition, 'epubcfi(/6/4)');
      expect(b.readingPercentage, 0.42);
      expect(b.isDeleted, isFalse);
      expect(b.description, 'Arrakis');
      expect(b.rating, 5.0);
      expect(b.groupId, 2);
      expect(b.md5, 'deadbeef');
      expect(b.createTime, created);
      expect(b.updateTime, updated);
    });

    test('returns empty list for null, empty, or malformed JSON', () {
      expect(decodeWebBooks(null), isEmpty);
      expect(decodeWebBooks(''), isEmpty);
      expect(decodeWebBooks('not-json'), isEmpty);
      expect(decodeWebBooks('{"not":"a-list"}'), isEmpty);
    });
  });
}
