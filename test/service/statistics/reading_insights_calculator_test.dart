import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/reading_time.dart';
import 'package:anx_reader/models/tag.dart';
import 'package:anx_reader/service/statistics/reading_insights_calculator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Book _book(
  int id, {
  String title = 'Book',
  String author = 'Author',
  double readingPercentage = 0.0,
}) {
  final now = DateTime.utc(2026, 12, 1);
  return Book(
    id: id,
    title: title,
    coverPath: '',
    filePath: 'file/$id.epub',
    lastReadPosition: '',
    readingPercentage: readingPercentage,
    author: author,
    isDeleted: false,
    rating: 0,
    createTime: now,
    updateTime: now,
  );
}

void main() {
  final today = DateTime(2026, 12, 5); // Saturday (weekday == 6)

  group('computeDailyGoal', () {
    test('calculates today progress and 7-day goal completion flags', () {
      final records = [
        ReadingTime(bookId: 1, date: '2026-12-05', readingTime: 1200), // 20m
        ReadingTime(bookId: 2, date: '2026-12-05', readingTime: 600), // +10m = 30m
        ReadingTime(bookId: 1, date: '2026-12-04', readingTime: 2400), // 40m (met)
        ReadingTime(bookId: 1, date: '2026-12-03', readingTime: 600), // 10m (not met)
        ReadingTime(bookId: 1, date: '2026-11-29', readingTime: 3600), // 60m (met, 6 days ago)
      ];

      final summary = computeDailyGoal(
        records: records,
        goalMinutes: 30,
        today: today,
      );

      expect(summary.todaySeconds, 1800);
      expect(summary.goalMinutes, 30);
      expect(summary.progress, closeTo(1.0, 0.001));
      expect(summary.isGoalMetToday, isTrue);
      expect(summary.daysMetLast7, 3);
      expect(summary.last7MetFlags.length, 7);
      expect(summary.last7MetFlags.last, isTrue); // Dec 5
      expect(summary.last7MetFlags[5], isTrue); // Dec 4
      expect(summary.last7MetFlags[4], isFalse); // Dec 3
      expect(summary.last7MetFlags.first, isTrue); // Nov 29
    });

    test('clamps invalid goalMinutes safely to at least 1 minute', () {
      final summary = computeDailyGoal(
        records: const [],
        goalMinutes: 0,
        today: today,
      );
      expect(summary.goalMinutes, 1);
      expect(summary.progress, 0.0);
      expect(summary.daysMetLast7, 0);
    });
  });

  group('computeReadingRecords', () {
    test('computes average daily seconds, best day, current & longest streaks, and completed books', () {
      final records = [
        // Older 4-day streak: Nov 10..13
        ReadingTime(bookId: 1, date: '2026-11-10', readingTime: 600),
        ReadingTime(bookId: 1, date: '2026-11-11', readingTime: 600),
        ReadingTime(bookId: 1, date: '2026-11-12', readingTime: 4000), // Best day
        ReadingTime(bookId: 1, date: '2026-11-13', readingTime: 600),
        // Current 2-day streak: Dec 4..5
        ReadingTime(bookId: 1, date: '2026-12-04', readingTime: 1000),
        ReadingTime(bookId: 2, date: '2026-12-05', readingTime: 1400),
      ];
      final books = [
        _book(1, readingPercentage: 1.0),
        _book(2, readingPercentage: 0.995),
        _book(3, readingPercentage: 0.45),
      ];

      final summary = computeReadingRecords(
        records: records,
        books: books,
        today: today,
      );

      // Total = 8200 across 6 active days -> avg ~1367
      expect(summary.activeDaysCount, 6);
      expect(summary.averageDailySeconds, 1367);
      expect(summary.bestDayDate, DateTime(2026, 11, 12));
      expect(summary.bestDaySeconds, 4000);
      expect(summary.currentStreak, 2);
      expect(summary.longestStreak, 4);
      expect(summary.completedBooksCount, 2);
    });

    test('handles empty reading history gracefully', () {
      final summary = computeReadingRecords(
        records: const [],
        books: const [],
        today: today,
      );
      expect(summary.averageDailySeconds, 0);
      expect(summary.bestDayDate, isNull);
      expect(summary.bestDaySeconds, 0);
      expect(summary.currentStreak, 0);
      expect(summary.longestStreak, 0);
      expect(summary.completedBooksCount, 0);
    });
  });

  group('computeReadingHabits', () {
    test('aggregates seconds by weekday (1..7) and detects peak weekday and time of day', () {
      final records = [
        // 2026-12-05 is Saturday (6), 21:00 -> evening
        ReadingTime(bookId: 1, date: '2026-12-05T21:15:00', readingTime: 2400),
        // 2026-12-04 is Friday (5), 08:30 -> morning
        ReadingTime(bookId: 1, date: '2026-12-04T08:30:00', readingTime: 900),
        // 2026-12-03 is Thursday (4), 14:00 -> afternoon
        ReadingTime(bookId: 1, date: '2026-12-03T14:00:00', readingTime: 600),
        // 2026-12-02 is Wednesday (3), 01:00 -> night
        ReadingTime(bookId: 1, date: '2026-12-02T01:00:00', readingTime: 300),
      ];

      final habits = computeReadingHabits(records);

      expect(habits.weekdaySeconds[DateTime.saturday], 2400);
      expect(habits.weekdaySeconds[DateTime.friday], 900);
      expect(habits.weekdaySeconds[DateTime.monday], 0);
      expect(habits.peakWeekday, DateTime.saturday);
      expect(habits.hasHourlyTimestamps, isTrue);
      expect(habits.timeOfDaySeconds[ReadingTimeOfDay.evening], 2400);
      expect(habits.timeOfDaySeconds[ReadingTimeOfDay.morning], 900);
      expect(habits.timeOfDaySeconds[ReadingTimeOfDay.afternoon], 600);
      expect(habits.timeOfDaySeconds[ReadingTimeOfDay.night], 300);
      expect(habits.peakTimeOfDay, ReadingTimeOfDay.evening);
    });

    test('sets hasHourlyTimestamps false when records only contain YYYY-MM-DD', () {
      final records = [
        ReadingTime(bookId: 1, date: '2026-12-05', readingTime: 1800),
      ];
      final habits = computeReadingHabits(records);
      expect(habits.hasHourlyTimestamps, isFalse);
      expect(habits.peakWeekday, DateTime.saturday);
    });
  });

  group('computeTopAuthors & computeTopTags', () {
    test('ranks authors and tags by total reading time descending', () {
      final books = [
        _book(1, title: 'Dune', author: 'Frank Herbert'),
        _book(2, title: 'Dune Messiah', author: 'Frank Herbert'),
        _book(3, title: 'Foundation', author: 'Isaac Asimov'),
        _book(4, title: 'No Author', author: '  '),
      ];
      final records = [
        ReadingTime(bookId: 1, date: '2026-12-01', readingTime: 2000),
        ReadingTime(bookId: 2, date: '2026-12-02', readingTime: 1500),
        ReadingTime(bookId: 3, date: '2026-12-03', readingTime: 1800),
        ReadingTime(bookId: 4, date: '2026-12-04', readingTime: 500),
      ];

      final topAuthors = computeTopAuthors(records: records, books: books);
      expect(topAuthors.length, 2); // blank author skipped
      expect(topAuthors.first.label, 'Frank Herbert');
      expect(topAuthors.first.seconds, 3500);
      expect(topAuthors.first.bookCount, 2);
      expect(topAuthors[1].label, 'Isaac Asimov');
      expect(topAuthors[1].seconds, 1800);

      final tags = [
        Tag(id: 10, name: 'Sci-Fi', color: const Color(0xFF3366FF)),
        Tag(id: 11, name: 'Classic', color: const Color(0xFFFF9900)),
      ];
      final bookTagMap = {
        1: [10, 11],
        2: [10],
        3: [10, 11],
      };

      final topTags = computeTopTags(
        records: records,
        tags: tags,
        bookIdToTagIds: bookTagMap,
      );
      expect(topTags.length, 2);
      expect(topTags.first.label, 'Sci-Fi');
      expect(topTags.first.seconds, 5300);
      expect(topTags.first.bookCount, 3);
      expect(topTags[1].label, 'Classic');
      expect(topTags[1].seconds, 3800);
      expect(topTags[1].bookCount, 2);
    });
  });
}
