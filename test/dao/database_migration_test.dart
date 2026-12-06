import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/test_db.dart';

void main() {
  late Database db;

  setUp(() async {
    db = await openTestDatabase();
  });

  tearDown(() async {
    await closeTestDatabase();
  });

  test('v0 -> v9 migration creates all expected tables', () async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final tables = rows.map((r) => r['name'] as String).toSet();

    expect(
      tables,
      containsAll([
        'tb_books',
        'tb_notes',
        'tb_themes',
        'tb_styles',
        'tb_reading_time',
        'tb_groups',
        'tb_dictionaries',
      ]),
    );
  });

  test('v0 -> v9 migration adds all evolved columns to tb_books and tb_notes',
      () async {
    final bookCols = (await db.rawQuery('PRAGMA table_info(tb_books)'))
        .map((r) => r['name'] as String)
        .toSet();
    expect(bookCols, containsAll(['rating', 'group_id', 'file_md5']));

    final noteCols = (await db.rawQuery('PRAGMA table_info(tb_notes)'))
        .map((r) => r['name'] as String)
        .toSet();
    expect(noteCols, contains('reader_note'));

    final dictCols = (await db.rawQuery('PRAGMA table_info(tb_dictionaries)'))
        .map((r) => r['name'] as String)
        .toSet();
    expect(dictCols, contains('md5'));
  });

  test('v0 -> v9 seeds 2 default themes and the Root group (id = 0)', () async {
    final themes = await db.query('tb_themes');
    expect(themes.length, 2);

    final groups = await db.query('tb_groups', where: 'id = 0');
    expect(groups.length, 1);
    expect(groups.first['name'], 'Root');
  });
}
