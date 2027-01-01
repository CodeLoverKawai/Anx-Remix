import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/models/reading_time.dart';
import 'package:anx_reader/service/statistics/extended_insights_calculator.dart';
import 'package:anx_reader/service/statistics/reading_insights_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

Book _makeBook({
  required int id,
  required String title,
  String author = 'Author',
  String filePath = 'file/book.epub',
  double pct = 0.5,
  double rating = 0.0,
  DateTime? updateTime,
}) {
  final ts = updateTime ?? DateTime(2026, 6, 15);
  return Book(
    id: id,
    title: title,
    coverPath: '',
    filePath: filePath,
    lastReadPosition: '',
    readingPercentage: pct,
    author: author,
    isDeleted: false,
    rating: rating,
    createTime: ts,
    updateTime: ts,
  );
}

void main() {
  test('computeYearlyHistory groups by year, finds best year and YoY delta',
      () {
    final books = [
      _makeBook(id: 1, title: 'Dune', pct: 1.0, updateTime: DateTime(2025, 11, 2)),
      _makeBook(id: 2, title: 'Foundation', pct: 1.0, updateTime: DateTime(2026, 4, 10)),
    ];
    final records = [
      ReadingTime(bookId: 1, date: '2025-02-01', readingTime: 3600),
      ReadingTime(bookId: 1, date: '2025-02-02', readingTime: 3600),
      ReadingTime(bookId: 2, date: '2026-03-01', readingTime: 10800),
    ];

    final summary = computeYearlyHistory(
      records: records,
      scopedRecords: records,
      books: books,
    );

    expect(summary.years.length, 2);
    expect(summary.years[0].year, 2025);
    expect(summary.years[0].totalSeconds, 7200);
    expect(summary.years[0].activeDays, 2);
    expect(summary.years[0].topBookTitle, 'Dune');
    expect(summary.years[1].year, 2026);
    expect(summary.years[1].totalSeconds, 10800);
    expect(summary.bestYear?.year, 2026);
    expect(summary.yoyDeltaPercent, closeTo(50.0, 0.1));
  });

  test('computeMonthlyComparison compares same-day pacing', () {
    final today = DateTime(2026, 6, 15);
    final records = [
      ReadingTime(bookId: 1, date: '2026-05-10', readingTime: 2000),
      ReadingTime(bookId: 1, date: '2026-05-25', readingTime: 5000),
      ReadingTime(bookId: 1, date: '2026-06-12', readingTime: 3000),
    ];

    final summary = computeMonthlyComparison(records: records, today: today);
    expect(summary.currentMonthSeconds, 3000);
    expect(summary.prevMonthSameDaySeconds, 2000);
    expect(summary.prevMonthFullSeconds, 7000);
    expect(summary.pacingDeltaPercent, closeTo(50.0, 0.1));
  });

  test('computeMonthlyGoalCalendar classifies met, partial, none, and future',
      () {
    final today = DateTime(2026, 6, 3);
    final records = [
      ReadingTime(bookId: 1, date: '2026-06-01', readingTime: 1800), // met
      ReadingTime(bookId: 1, date: '2026-06-02', readingTime: 600), // partial
    ];

    final cal = computeMonthlyGoalCalendar(
      records: records,
      goalMinutes: 30,
      today: today,
    );

    expect(cal.metDaysCount, 1);
    expect(cal.activeDaysCount, 2);
    expect(cal.dayStatuses[0], GoalDayStatus.met);
    expect(cal.dayStatuses[1], GoalDayStatus.partial);
    expect(cal.dayStatuses[2], GoalDayStatus.none);
    expect(cal.dayStatuses[3], GoalDayStatus.future);
  });

  test('computeFormatDistribution, almostFinished, stalled, estimatedFinish, ratings',
      () {
    final today = DateTime(2026, 6, 15);
    final b1 = _makeBook(
      id: 1,
      title: 'Almost',
      filePath: 'file/a.epub',
      pct: 0.85,
      rating: 5.0,
      updateTime: DateTime(2026, 6, 14),
    );
    final b2 = _makeBook(
      id: 2,
      title: 'Stalled',
      filePath: 'file/b.pdf',
      pct: 0.40,
      rating: 4.0,
      updateTime: DateTime(2026, 4, 1),
    );
    final records = [
      ReadingTime(bookId: 1, date: '2026-06-14', readingTime: 3400),
      ReadingTime(bookId: 2, date: '2026-04-01', readingTime: 1200),
    ];

    final formats = computeFormatDistribution(
      books: [b1, b2],
      scopedRecords: records,
    );
    expect(formats.first.format, 'EPUB');
    expect(formats.length, 2);

    final almost = computeAlmostFinishedBooks(books: [b1, b2]);
    expect(almost.map((b) => b.id), [1]);

    final stalled = computeStalledBooks(
      books: [b1, b2],
      scopedRecords: records,
      today: today,
    );
    expect(stalled.map((s) => s.book.id), [2]);
    expect(stalled.first.daysInactive, greaterThanOrEqualTo(70));

    final est = computeEstimatedFinishBooks(
      books: [b1, b2],
      scopedRecords: records,
    );
    expect(est.first.book.id, 1);
    expect(est.first.estimatedRemainingSeconds, closeTo(600, 10));

    final ratings = computeRatingDistribution(books: [b1, b2]);
    expect(ratings.ratedCount, 2);
    expect(ratings.averageRating, 4.5);
    expect(ratings.countsByStar[5], 1);
    expect(ratings.countsByStar[4], 1);
  });

  test('computeNotesActivity, spacedFlashbacks, annualChallenge, milestones',
      () {
    final today = DateTime(2026, 6, 15);
    final b1 = _makeBook(
      id: 1,
      title: 'Dune',
      pct: 1.0,
      updateTime: DateTime(2026, 5, 1),
    );
    final notes = [
      BookNote(
        id: 1,
        bookId: 1,
        content: 'Fear is the mind-killer.',
        cfi: 'c1',
        chapter: 'Ch 1',
        type: 'highlight',
        color: '66CCFF',
        createTime: DateTime(2025, 6, 14),
        updateTime: DateTime(2025, 6, 14),
      ),
      BookNote(
        id: 2,
        bookId: 1,
        content: 'Recent note.',
        cfi: 'c2',
        chapter: 'Ch 2',
        type: 'highlight',
        color: '66CCFF',
        createTime: DateTime(2026, 6, 12),
        updateTime: DateTime(2026, 6, 12),
      ),
    ];

    final activity = computeNotesActivity(
      notes: notes,
      books: [b1],
      today: today,
    );
    expect(activity.totalCount, 2);
    expect(activity.last7DaysCount, 1);
    expect(activity.colorCounts['66CCFF'], 2);

    final flashbacks = computeSpacedFlashbacks(
      notes: notes,
      books: [b1],
      today: today,
    );
    expect(flashbacks.first.bucket, FlashbackBucket.year);

    final challenge = computeAnnualChallenge(
      books: [b1],
      goalBooks: 12,
      today: today,
    );
    expect(challenge.completedBooks, 1);
    expect(challenge.goalBooks, 12);

    final records = [
      ReadingTime(bookId: 1, date: '2026-06-14', readingTime: 40000),
    ];
    final recSummary = computeReadingRecords(
      records: records,
      books: [b1],
      today: today,
    );
    final milestones = computeMilestones(
      records: records,
      recordsSummary: recSummary,
      notesCount: 30,
    );
    expect(milestones.unlockedCount, greaterThanOrEqualTo(4));
  });
}
