import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/dao/book_note.dart';
import 'package:anx_reader/dao/reading_time.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_db.dart';

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    await openTestDatabase();
  });

  tearDown(() async {
    BunkerScope.isActive = false;
    await closeTestDatabase();
  });

  test('ReadingTimeDao and BookNoteDao hide all stats and notes for Safe books',
      () async {
    final now = DateTime.utc(2026, 12, 20, 10, 0);
    final publicBookId = await bookDao.save(Book(
      id: -1,
      title: 'Public Book',
      coverPath: '',
      filePath: 'file/public.epub',
      lastReadPosition: '',
      readingPercentage: 0.5,
      author: 'Author A',
      isDeleted: false,
      rating: 0,
      createTime: now,
      updateTime: now,
    ));
    final secretBookId = await bookDao.save(Book(
      id: -1,
      title: 'Secret Book',
      coverPath: '',
      filePath: 'file/secret.epub',
      lastReadPosition: '',
      readingPercentage: 0.8,
      author: 'Author B',
      isDeleted: false,
      rating: 0,
      createTime: now,
      updateTime: now,
    ));

    await readingTimeDao.insertReadingSession(
      bookId: publicBookId,
      readingTime: 300,
      startedAt: DateTime.utc(2026, 12, 19, 10, 0),
    );
    await readingTimeDao.insertReadingSession(
      bookId: secretBookId,
      readingTime: 900,
      startedAt: DateTime.utc(2026, 12, 20, 12, 0),
    );

    await bookNoteDao.save(BookNote(
      bookId: publicBookId,
      content: 'Public quote',
      cfi: 'cfi/1',
      chapter: 'Ch 1',
      type: 'highlight',
      color: 'ff0000',
      createTime: now,
      updateTime: now,
    ));
    await bookNoteDao.save(BookNote(
      bookId: secretBookId,
      content: 'Secret quote',
      cfi: 'cfi/2',
      chapter: 'Ch 1',
      type: 'highlight',
      color: '00ff00',
      createTime: now,
      updateTime: now,
    ));

    // Before adding to Safe: both books appear in stats and notes
    expect(await readingTimeDao.selectTotalReadingTime(), 1200);
    expect(await readingTimeDao.selectTotalNumberOfBook(), 2);
    expect(await readingTimeDao.selectTotalNumberOfDate(), 2);
    expect(await readingTimeDao.selectTotalNumberOfNotes(), 2);

    // Move secretBookId into Bunker
    Prefs().addBooksToSafe([secretBookId]);

    // Global time stats (anonymous) keep Bunker reading time
    expect(await readingTimeDao.selectTotalReadingTime(), 1200);
    expect(await readingTimeDao.selectTotalNumberOfDate(), 2);
    expect((await readingTimeDao.selectAllReadingTimeGroupByDay()).length, 2);

    // Book/note-identifying queries must exclude secretBookId completely
    expect(await readingTimeDao.selectTotalNumberOfBook(), 1);
    expect(await readingTimeDao.selectTotalNumberOfNotes(), 1);

    final latest = await readingTimeDao.selectLatestReadingRecord();
    expect(latest?['book_id'], publicBookId);

    final allBookTimes = await readingTimeDao.selectBookReadingTimeOfAll();
    expect(allBookTimes.length, 1);
    expect(allBookTimes.first.keys.first.id, publicBookId);

    // Bunker-only stats show ONLY secretBookId
    expect(await readingTimeDao.selectSafeTotalReadingTime(), 900);
    expect(await readingTimeDao.selectSafeTotalNumberOfDate(), 1);
    expect(await readingTimeDao.selectSafeTotalNumberOfNotes(), 1);
    final bunkerBookTimes = await readingTimeDao.selectSafeBookReadingTimeOfAll();
    expect(bunkerBookTimes.length, 1);
    expect(bunkerBookTimes.first.keys.first.id, secretBookId);
    expect(bunkerBookTimes.first.values.first, 900);

    // BookNoteDao must exclude secretBookId completely
    final noteStats = await bookNoteDao.selectNumberOfNotesAndBooks();
    expect(noteStats['numberOfNotes'], 1);
    expect(noteStats['numberOfBooks'], 1);

    final bookNotesList = await bookNoteDao.selectAllBookIdAndNotes();
    expect(bookNotesList.length, 1);
    expect(bookNotesList.first['bookId'], publicBookId);

    final searchNotes = await bookNoteDao.searchBookNotesAdvanced(keyword: 'quote');
    expect(searchNotes.length, 1);
    expect(searchNotes.first.bookId, publicBookId);

    final randomNote = await bookNoteDao.selectRandomNote();
    expect(randomNote?.bookId, publicBookId);

    // When BunkerScope.isActive is true, ALL standard StatisticPage queries
    // return ONLY Bunker data (books, time, days, heatmap, notes, random quote)
    BunkerScope.isActive = true;
    expect(await readingTimeDao.selectTotalReadingTime(), 900);
    expect(await readingTimeDao.selectTotalNumberOfBook(), 1);
    expect(await readingTimeDao.selectTotalNumberOfDate(), 1);
    expect(await readingTimeDao.selectTotalNumberOfNotes(), 1);
    expect((await readingTimeDao.selectAllReadingTimeGroupByDay()).length, 1);

    final bunkerLatest = await readingTimeDao.selectLatestReadingRecord();
    expect(bunkerLatest?['book_id'], secretBookId);

    final bunkerAllBooks = await readingTimeDao.selectBookReadingTimeOfAll();
    expect(bunkerAllBooks.length, 1);
    expect(bunkerAllBooks.first.keys.first.id, secretBookId);

    final bunkerRandomNote = await bookNoteDao.selectRandomNote();
    expect(bunkerRandomNote?.bookId, secretBookId);

    // Exiting BunkerScope restores public behavior immediately
    BunkerScope.isActive = false;
    expect(await readingTimeDao.selectTotalReadingTime(), 1200);
    expect(await readingTimeDao.selectTotalNumberOfBook(), 1);

    // Removing from Bunker restores book counts
    Prefs().removeBooksFromSafe([secretBookId]);
    expect(await readingTimeDao.selectTotalReadingTime(), 1200);
    expect(await readingTimeDao.selectTotalNumberOfBook(), 2);
    expect(await readingTimeDao.selectSafeTotalReadingTime(), 0);
  });

  test('getCurrentBooks excludes Bunker while getBunkerLocalFiles protects them from sync cleanup',
      () async {
    final now = DateTime.utc(2026, 12, 20, 10, 0);
    await bookDao.save(Book(
      id: -1,
      title: 'Public',
      coverPath: 'cover/public.png',
      filePath: 'file/public.epub',
      lastReadPosition: '',
      readingPercentage: 0,
      author: 'A',
      isDeleted: false,
      rating: 0,
      createTime: now,
      updateTime: now,
    ));
    final secretId = await bookDao.save(Book(
      id: -1,
      title: 'Secret',
      coverPath: 'cover/secret.png',
      filePath: 'file/secret.epub',
      lastReadPosition: '',
      readingPercentage: 0,
      author: 'B',
      isDeleted: false,
      rating: 0,
      createTime: now,
      updateTime: now,
    ));

    Prefs().bunkerLocalOnly = true;
    Prefs().addBooksToSafe([secretId]);

    final syncBooks = await bookDao.getCurrentBooks();
    final syncCovers = await bookDao.getCurrentCover();
    final bunkerFiles = await bookDao.getBunkerLocalFiles();

    expect(syncBooks, ['file/public.epub']);
    expect(syncCovers, ['cover/public.png']);
    expect(bunkerFiles, {'file/secret.epub', 'cover/secret.png'});
  });
}
