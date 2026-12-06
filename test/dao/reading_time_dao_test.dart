import 'package:anx_reader/dao/reading_time.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  setUp(() async {
    await openTestDatabase();
  });

  tearDown(() async {
    await closeTestDatabase();
  });

  test('insertReadingSession aggregates same-day sessions for the same book',
      () async {
    final day1 = DateTime.utc(2026, 10, 20, 10, 0);
    final day1Later = DateTime.utc(2026, 10, 20, 18, 30);
    final day2 = DateTime.utc(2026, 10, 21, 9, 0);

    await readingTimeDao.insertReadingSession(
      bookId: 1,
      readingTime: 300,
      startedAt: day1,
    );
    await readingTimeDao.insertReadingSession(
      bookId: 1,
      readingTime: 200,
      startedAt: day1Later,
    );
    await readingTimeDao.insertReadingSession(
      bookId: 2,
      readingTime: 600,
      startedAt: day2,
    );

    expect(await readingTimeDao.selectTotalReadingTime(), 1100);
    expect(await readingTimeDao.selectTotalReadingTimeByBookId(1), 500);
    expect(await readingTimeDao.selectTotalReadingTimeByBookId(2), 600);
    expect(await readingTimeDao.selectTotalNumberOfBook(), 2);
    expect(await readingTimeDao.selectTotalNumberOfDate(), 2);
  });
}
