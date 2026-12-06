import 'dart:convert';

import 'package:anx_reader/models/book.dart';

/// Serializes [books] into a JSON string for Web localStorage persistence.
String encodeWebBooks(List<Book> books) {
  final list = books
      .map(
        (b) => {
          'id': b.id,
          'title': b.title,
          'coverPath': b.coverPath,
          'filePath': b.filePath,
          'lastReadPosition': b.lastReadPosition,
          'readingPercentage': b.readingPercentage,
          'author': b.author,
          'isDeleted': b.isDeleted,
          'description': b.description,
          'rating': b.rating,
          'groupId': b.groupId,
          'md5': b.md5,
          'createTime': b.createTime.toIso8601String(),
          'updateTime': b.updateTime.toIso8601String(),
        },
      )
      .toList(growable: false);
  return jsonEncode(list);
}

/// Deserializes a JSON string from Web localStorage into a list of [Book]s.
List<Book> decodeWebBooks(String? rawJson) {
  if (rawJson == null || rawJson.trim().isEmpty) {
    return <Book>[];
  }
  try {
    final dynamic decoded = jsonDecode(rawJson);
    if (decoded is! List) return <Book>[];

    final books = <Book>[];
    final now = DateTime.now();
    for (final item in decoded) {
      if (item is! Map) continue;
      books.add(
        Book(
          id: (item['id'] is int) ? item['id'] as int : 1,
          title: item['title']?.toString() ?? 'Untitled',
          coverPath: item['coverPath']?.toString() ?? '',
          filePath: item['filePath']?.toString() ?? '',
          lastReadPosition: item['lastReadPosition']?.toString() ?? '',
          readingPercentage: (item['readingPercentage'] is num)
              ? (item['readingPercentage'] as num).toDouble()
              : 0.0,
          author: item['author']?.toString() ?? 'Unknown',
          isDeleted: item['isDeleted'] == true,
          description: item['description']?.toString(),
          rating: (item['rating'] is num)
              ? (item['rating'] as num).toDouble()
              : 0.0,
          groupId: (item['groupId'] is int) ? item['groupId'] as int : 0,
          md5: item['md5']?.toString(),
          createTime:
              DateTime.tryParse(item['createTime']?.toString() ?? '') ?? now,
          updateTime:
              DateTime.tryParse(item['updateTime']?.toString() ?? '') ?? now,
        ),
      );
    }
    return books;
  } catch (_) {
    return <Book>[];
  }
}
