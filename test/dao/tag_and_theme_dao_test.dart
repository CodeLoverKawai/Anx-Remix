import 'dart:ui';

import 'package:anx_reader/dao/tag.dart';
import 'package:anx_reader/dao/theme.dart';
import 'package:anx_reader/models/read_theme.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  setUp(() async {
    await openTestDatabase();
  });

  tearDown(() async {
    await closeTestDatabase();
  });

  group('TagDao & BookTagDao', () {
    test('insertTag deduplicates case-insensitively and masks color to RGB',
        () async {
      final id1 = await tagDao.insertTag('Sci-Fi', color: 0xFF112233);
      final id2 = await tagDao.insertTag('sci-fi', color: 0xFF999999);

      expect(id2, id1);
      final tag = await tagDao.getTagById(id1);
      expect(tag, isNotNull);
      expect(tag!.name, 'Sci-Fi');
      expect(tag.color, const Color(0xFF112233));
    });

    test('book-tag relations add, query, and cascade on deleteTag', () async {
      final tagId = await tagDao.insertTag('Favorites');
      await bookTagDao.addRelation(bookId: 10, tagId: tagId);
      await bookTagDao.addRelation(bookId: 10, tagId: tagId); // idempotent

      expect(await bookTagDao.fetchTagIdsForBook(10), [tagId]);
      expect(await bookTagDao.fetchBookIdsForTag(tagId), [10]);

      await tagDao.deleteTag(tagId);
      expect(await tagDao.getTagById(tagId), isNull);
      expect(await bookTagDao.fetchTagIdsForBook(10), isEmpty);
    });
  });

  group('ThemeDao', () {
    test('seeds 2 default themes and supports insert, update, and delete',
        () async {
      final initial = await themeDao.selectThemes();
      expect(initial.length, 2);

      final id = await themeDao.insertTheme(
        ReadTheme(
          backgroundColor: 'ff101010',
          textColor: 'ffeeeeee',
          backgroundImagePath: '',
        ),
      );

      final inserted = await themeDao.selectReadThemeById(id);
      expect(inserted.backgroundColor, 'ff101010');

      inserted.textColor = 'ffffffff';
      await themeDao.updateTheme(inserted);
      expect((await themeDao.selectReadThemeById(id)).textColor, 'ffffffff');

      await themeDao.deleteTheme(id);
      expect((await themeDao.selectThemes()).length, 2);
    });
  });
}
