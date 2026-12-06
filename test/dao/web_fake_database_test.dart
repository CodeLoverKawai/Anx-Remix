import 'package:anx_reader/dao/web_fake_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WebFakeDatabase', () {
    late WebFakeDatabase db;

    setUp(() {
      db = WebFakeDatabase();
    });

    test('reports open state and empty path', () {
      expect(db.isOpen, isTrue);
      expect(db.path, ':memory:');
      expect(db.database, same(db));
    });

    test('returns empty lists for query and rawQuery', () async {
      expect(await db.query('tb_books'), isEmpty);
      expect(await db.rawQuery('SELECT * FROM tb_books'), isEmpty);
    });

    test('returns 0 for insert, update, delete, and raw variants', () async {
      expect(await db.insert('tb_books', {'title': 'Test'}), 0);
      expect(await db.rawInsert('INSERT INTO tb_books VALUES (1)'), 0);
      expect(await db.update('tb_books', {'title': 'Updated'}), 0);
      expect(await db.rawUpdate('UPDATE tb_books SET title = "X"'), 0);
      expect(await db.delete('tb_books'), 0);
      expect(await db.rawDelete('DELETE FROM tb_books'), 0);
      await db.execute('CREATE TABLE t (id INT)');
    });

    test('executes transaction callback with WebFakeTransaction', () async {
      final result = await db.transaction<String>((txn) async {
        expect(txn, isA<WebFakeTransaction>());
        expect(await txn.query('tb_books'), isEmpty);
        expect(await txn.insert('tb_books', {'title': 'A'}), 0);
        expect(await txn.update('tb_books', {'title': 'B'}), 0);
        expect(await txn.delete('tb_books'), 0);
        await txn.execute('SELECT 1');
        return 'ok';
      });
      expect(result, 'ok');
    });

    test('supports batch operations and commit returning empty list', () async {
      final batch = db.batch();
      expect(batch, isA<WebFakeBatch>());
      batch.insert('tb_books', {'title': 'A'});
      batch.update('tb_books', {'title': 'B'});
      batch.delete('tb_books');
      batch.query('tb_books');
      batch.execute('SELECT 1');
      expect(await batch.commit(), isEmpty);
    });

    test('close completes without error', () async {
      await expectLater(db.close(), completes);
    });
  });
}
