import 'package:anx_reader/service/web_bridge_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WebBridgeOriginPolicy', () {
    test('uses comma-separated ANX_HOST_ORIGINS when provided', () {
      final policy = WebBridgeOriginPolicy.resolve(
        envOrigins: 'https://host.example.com/ , http://localhost:3000',
        referrer: 'https://other.example.com/app',
        locationOrigin: 'https://reader.example.com',
      );

      expect(policy.isAllowed('https://host.example.com'), isTrue);
      expect(policy.isAllowed('http://localhost:3000'), isTrue);
      expect(policy.isAllowed('https://other.example.com'), isFalse);
      expect(policy.isAllowed('https://evil.example.com'), isFalse);
      expect(policy.targetOrigin, 'https://host.example.com');
    });

    test('falls back to document.referrer origin when envOrigins is empty', () {
      final policy = WebBridgeOriginPolicy.resolve(
        envOrigins: '',
        referrer: 'https://portal.example.com/books/123?tab=all',
        locationOrigin: 'https://reader.example.com',
      );

      expect(policy.isAllowed('https://portal.example.com'), isTrue);
      expect(policy.isAllowed('https://reader.example.com'), isFalse);
      expect(policy.targetOrigin, 'https://portal.example.com');
    });

    test('falls back to locationOrigin when envOrigins and referrer are empty',
        () {
      final policy = WebBridgeOriginPolicy.resolve(
        envOrigins: '   ',
        referrer: '',
        locationOrigin: 'https://reader.example.com',
      );

      expect(policy.isAllowed('https://reader.example.com'), isTrue);
      expect(policy.isAllowed('https://evil.example.com'), isFalse);
      expect(policy.targetOrigin, 'https://reader.example.com');
    });

    test('rejects empty, null, or malformed origins', () {
      final policy = WebBridgeOriginPolicy.resolve(
        envOrigins: 'https://host.example.com',
      );

      expect(policy.isAllowed(''), isFalse);
      expect(policy.isAllowed('null'), isFalse);
      expect(policy.isAllowed('*'), isFalse);
      expect(policy.isAllowed('not-a-url'), isFalse);
    });

    test('returns null targetOrigin when no valid origin can be resolved', () {
      final policy = WebBridgeOriginPolicy.resolve(
        envOrigins: '',
        referrer: 'not-a-url',
        locationOrigin: 'null',
      );

      expect(policy.targetOrigin, isNull);
      expect(policy.isAllowed('https://anything.com'), isFalse);
    });
  });

  group('parseBridgeMessage', () {
    test('parses valid JSON string into Map', () {
      final result = parseBridgeMessage('{"type":"anx-sync-books","books":[]}');
      expect(result, isNotNull);
      expect(result!['type'], 'anx-sync-books');
      expect(result['books'], isA<List>());
    });

    test('returns null for invalid JSON or non-object JSON', () {
      expect(parseBridgeMessage(null), isNull);
      expect(parseBridgeMessage('not json'), isNull);
      expect(parseBridgeMessage('[1, 2, 3]'), isNull);
      expect(parseBridgeMessage('"plain string"'), isNull);
    });
  });

  group('parseBridgeBook', () {
    final fixedNow = DateTime.utc(2026, 10, 25, 12, 0, 0);

    test('parses complete payload with int id and coverPath', () {
      final book = parseBridgeBook(
        {
          'id': 42,
          'title': 'Dune',
          'author': 'Frank Herbert',
          'coverPath': 'covers/dune.jpg',
          'filePath': 'books/dune.epub',
          'lastReadPosition': 'epubcfi(/6/2)',
          'readingPercentage': 0.5,
          'rating': 4.5,
          'description': 'Sci-fi classic',
          'createTime': '2026-01-01T00:00:00Z',
          'updateTime': '2026-02-01T00:00:00Z',
        },
        now: () => fixedNow,
      );

      expect(book.id, 42);
      expect(book.title, 'Dune');
      expect(book.author, 'Frank Herbert');
      expect(book.coverPath, 'covers/dune.jpg');
      expect(book.filePath, 'books/dune.epub');
      expect(book.lastReadPosition, 'epubcfi(/6/2)');
      expect(book.readingPercentage, 0.5);
      expect(book.rating, 4.5);
      expect(book.isDeleted, isFalse);
      expect(book.description, 'Sci-fi classic');
      expect(book.createTime, DateTime.utc(2026, 1, 1));
      expect(book.updateTime, DateTime.utc(2026, 2, 1));
    });

    test('handles string ids, cover alias, and missing/invalid optional fields',
        () {
      final numericIdBook = parseBridgeBook(
        {'id': '123', 'cover': 'alt/cover.png'},
        now: () => fixedNow,
      );
      expect(numericIdBook.id, 123);
      expect(numericIdBook.coverPath, 'alt/cover.png');
      expect(numericIdBook.title, 'Untitled');
      expect(numericIdBook.author, 'Unknown');
      expect(numericIdBook.readingPercentage, 0.0);
      expect(numericIdBook.rating, 0.0);
      expect(numericIdBook.createTime, fixedNow);
      expect(numericIdBook.updateTime, fixedNow);

      final slugIdBook = parseBridgeBook(
        {'id': 'slug-abc', 'createTime': 'invalid-date'},
        now: () => fixedNow,
      );
      expect(slugIdBook.id, 'slug-abc'.hashCode.abs());
      expect(slugIdBook.createTime, fixedNow);

      final nullIdBook = parseBridgeBook({}, now: () => fixedNow);
      expect(nullIdBook.id, 1);
    });
  });
}
