import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/models/reading_time.dart';
import 'package:anx_reader/service/statistics/book_detail_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('computeBookDetailStats calculates sessions, streaks, ETA, and notes',
      () {
    final book = Book(
      id: 7,
      title: 'Dune',
      coverPath: '',
      filePath: 'file/dune.epub',
      lastReadPosition: '',
      readingPercentage: 0.5,
      author: 'Frank Herbert',
      isDeleted: false,
      rating: 4.5,
      createTime: DateTime(2026, 1, 1),
      updateTime: DateTime(2026, 6, 15),
    );
    final sessions = [
      ReadingTime(bookId: 7, date: '2026-06-13', readingTime: 1800),
      ReadingTime(bookId: 7, date: '2026-06-14', readingTime: 3600),
      ReadingTime(bookId: 7, date: '2026-06-15', readingTime: 1800),
    ];
    final notes = [
      BookNote(
        id: 1,
        bookId: 7,
        content: 'Spice must flow',
        cfi: 'c1',
        chapter: 'Ch 1',
        type: 'highlight',
        color: '66CCFF',
        readerNote: 'Great quote',
        updateTime: DateTime(2026, 6, 15),
      ),
      BookNote(
        id: 2,
        bookId: 7,
        content: '',
        cfi: 'c2',
        chapter: 'Ch 2',
        type: 'bookmark',
        color: 'FFDD00',
        updateTime: DateTime(2026, 6, 14),
      ),
    ];

    final stats = computeBookDetailStats(
      book: book,
      sessions: sessions,
      notes: notes,
      today: DateTime(2026, 6, 15),
    );

    expect(stats.totalSeconds, 7200);
    expect(stats.activeDays, 3);
    expect(stats.averageDaySeconds, 2400);
    expect(stats.bestDaySeconds, 3600);
    expect(stats.bestDayDate, DateTime(2026, 6, 14));
    expect(stats.longestStreak, 3);
    expect(stats.currentStreak, 3);
    expect(stats.estimatedRemainingSeconds, 7200);
    expect(stats.notesTotal, 2);
    expect(stats.highlightsCount, 1);
    expect(stats.notesWithCommentCount, 1);
    expect(stats.bookmarksCount, 1);
    expect(stats.recentNotes.length, 1);

    final chart14 = buildBookChartSeries(
      dailySeries: stats.dailySeries,
      days: 14,
      today: DateTime(2026, 6, 15),
    );
    expect(chart14.dates.length, 14);
    expect(chart14.cumulative.last, 7200);
  });
}
