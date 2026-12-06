import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/models/book.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

Book _makeBook({
  int id = -1,
  String title = 'Dune',
  String author = 'Frank Herbert',
  String filePath = 'file/dune.epub',
  bool isDeleted = false,
  String? md5,
}) {
  final now = DateTime.utc(2026, 10, 25);
  return Book(
    id: id,
    title: title,
    coverPath: 'cover/dune.png',
    filePath: filePath,
    lastReadPosition: '',
    readingPercentage: 0.25,
    author: author,
    isDeleted: isDeleted,
    rating: 4.5,
    md5: md5,
    createTime: now,
    updateTime: now,
  );
}

void main() {
  setUp(() async {
    await openTestDatabase();
  });

  tearDown(() async {
    await closeTestDatabase();
  });

  test('save inserts a new book and updates an existing book', () async {
    final id = await bookDao.save(_makeBook(title: 'Foundation'));
    expect(id, greaterThan(0));

    final fetched = await bookDao.selectBookById(id);
    expect(fetched.title, 'Foundation');
    expect(fetched.author, 'Frank Herbert');

    await bookDao.save(fetched.copyWith(title: 'Foundation and Empire'));
    final updated = await bookDao.selectBookById(id);
    expect(updated.title, 'Foundation and Empire');
  });

  test('selectNotDeleteBooks filters soft-deleted books', () async {
    await bookDao.save(_makeBook(title: 'Active Book', isDeleted: false));
    await bookDao.save(_makeBook(title: 'Deleted Book', isDeleted: true));

    final active = await bookDao.selectNotDeleteBooks();
    final all = await bookDao.selectAllBooks();

    expect(active.map((b) => b.title), ['Active Book']);
    expect(all.length, 2);
  });

  test('getBookByMd5 and updateBookMd5 round-trip MD5 hashes', () async {
    final id = await bookDao.save(_makeBook(title: 'Neuromancer'));
    expect(await bookDao.getBookByMd5('abc123'), isNull);

    await bookDao.updateBookMd5(id, 'abc123');
    final found = await bookDao.getBookByMd5('abc123');
    expect(found, isNotNull);
    expect(found!.id, id);
  });

  test('searchBooks matches title or author and selectBooksByIds fetches subset',
      () async {
    final id1 = await bookDao.save(
      _makeBook(title: 'Clean Architecture', author: 'Robert Martin'),
    );
    await bookDao.save(
      _makeBook(title: 'Design Patterns', author: 'Gang of Four'),
    );

    final byTitle = await bookDao.searchBooks('Clean');
    expect(byTitle.map((b) => b.id), [id1]);

    final byAuthor = await bookDao.searchBooks('Four');
    expect(byAuthor.length, 1);
    expect(byAuthor.first.title, 'Design Patterns');

    final subset = await bookDao.selectBooksByIds([id1]);
    expect(subset.length, 1);
    expect(subset.first.id, id1);
  });
}
