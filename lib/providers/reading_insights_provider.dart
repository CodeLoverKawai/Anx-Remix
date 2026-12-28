import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/dao/reading_time.dart';
import 'package:anx_reader/dao/tag.dart';
import 'package:anx_reader/providers/prefs.dart';
import 'package:anx_reader/service/statistics/reading_insights_calculator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ReadingInsightsData {
  const ReadingInsightsData({
    required this.dailyGoal,
    required this.records,
    required this.habits,
    required this.topAuthors,
    required this.topTags,
  });

  final DailyGoalSummary dailyGoal;
  final ReadingRecordsSummary records;
  final ReadingHabitsSummary habits;
  final List<RankedReadingBucket> topAuthors;
  final List<RankedReadingBucket> topTags;

  static const ReadingInsightsData mock = ReadingInsightsData(
    dailyGoal: DailyGoalSummary(
      todaySeconds: 1200,
      goalMinutes: 30,
      progress: 0.67,
      isGoalMetToday: false,
      daysMetLast7: 4,
      last7MetFlags: [true, false, true, true, false, true, false],
    ),
    records: ReadingRecordsSummary(
      activeDaysCount: 18,
      averageDailySeconds: 1920,
      bestDayDate: null,
      bestDaySeconds: 5400,
      currentStreak: 4,
      longestStreak: 12,
      completedBooksCount: 6,
    ),
    habits: ReadingHabitsSummary(
      weekdaySeconds: {
        1: 1200,
        2: 1800,
        3: 900,
        4: 2400,
        5: 1500,
        6: 3600,
        7: 2700,
      },
      peakWeekday: 6,
      timeOfDaySeconds: {
        ReadingTimeOfDay.night: 600,
        ReadingTimeOfDay.morning: 1800,
        ReadingTimeOfDay.afternoon: 2400,
        ReadingTimeOfDay.evening: 4200,
      },
      peakTimeOfDay: ReadingTimeOfDay.evening,
      hasHourlyTimestamps: true,
    ),
    topAuthors: [
      RankedReadingBucket(label: 'Frank Herbert', seconds: 7200, bookCount: 2),
      RankedReadingBucket(label: 'Isaac Asimov', seconds: 4800, bookCount: 1),
    ],
    topTags: [
      RankedReadingBucket(label: 'Sci-Fi', seconds: 9600, bookCount: 3),
    ],
  );
}

final readingInsightsProvider =
    FutureProvider<ReadingInsightsData>((ref) async {
  final goalMinutes = ref.watch(
    prefsProvider.select((p) => p.dailyReadingGoalMinutes),
  );

  final safeIds = ref.watch(
    prefsProvider.select((p) => p.safeBookIds),
  );

  final inBunker = BunkerScope.isActive;
  final records = await readingTimeDao.selectAllReadingTime();
  final scopedRecords = inBunker
      ? records
      : (safeIds.isEmpty
          ? records
          : records.where((r) => !safeIds.contains(r.bookId)).toList());
  final books = (await bookDao.selectNotDeleteBooks())
      .where((b) => inBunker ? safeIds.contains(b.id) : !safeIds.contains(b.id))
      .toList();
  final tags = await tagDao.fetchAllTags();
  final rawBookTagMap = await bookTagDao.bookIdToTagIds();
  final bookTagMap = {
    for (final entry in rawBookTagMap.entries)
      if (inBunker
          ? safeIds.contains(entry.key)
          : !safeIds.contains(entry.key))
        entry.key: entry.value,
  };

  final now = DateTime.now();
  return ReadingInsightsData(
    dailyGoal: computeDailyGoal(
      records: records,
      goalMinutes: goalMinutes,
      today: now,
    ),
    records: computeReadingRecords(
      records: records,
      books: books,
      today: now,
    ),
    habits: computeReadingHabits(records),
    topAuthors: computeTopAuthors(records: scopedRecords, books: books),
    topTags: computeTopTags(
      records: scopedRecords,
      tags: tags,
      bookIdToTagIds: bookTagMap,
    ),
  );
});
