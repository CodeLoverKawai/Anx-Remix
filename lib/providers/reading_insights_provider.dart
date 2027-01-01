import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/dao/book_note.dart';
import 'package:anx_reader/dao/reading_time.dart';
import 'package:anx_reader/dao/tag.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/providers/prefs.dart';
import 'package:anx_reader/service/statistics/extended_insights_calculator.dart';
import 'package:anx_reader/service/statistics/reading_insights_calculator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ReadingInsightsData {
  const ReadingInsightsData({
    required this.dailyGoal,
    required this.records,
    required this.habits,
    required this.topAuthors,
    required this.topTags,
    required this.yearlyHistory,
    required this.monthlyComparison,
    required this.annualProjection,
    required this.monthlyGoalCalendar,
    required this.formatDistribution,
    required this.almostFinishedBooks,
    required this.stalledBooks,
    required this.estimatedFinishBooks,
    required this.ratingDistribution,
    required this.notesActivity,
    required this.spacedFlashbacks,
    required this.annualChallenge,
    required this.milestones,
    required this.rereadStats,
  });

  final DailyGoalSummary dailyGoal;
  final ReadingRecordsSummary records;
  final ReadingHabitsSummary habits;
  final List<RankedReadingBucket> topAuthors;
  final List<RankedReadingBucket> topTags;
  final YearlyHistorySummary yearlyHistory;
  final MonthlyComparisonSummary monthlyComparison;
  final AnnualProjectionSummary annualProjection;
  final MonthlyGoalCalendarSummary monthlyGoalCalendar;
  final List<FormatDistributionItem> formatDistribution;
  final List<Book> almostFinishedBooks;
  final List<StalledBookItem> stalledBooks;
  final List<EstimatedFinishItem> estimatedFinishBooks;
  final RatingDistributionSummary ratingDistribution;
  final NotesActivitySummary notesActivity;
  final List<SpacedFlashbackItem> spacedFlashbacks;
  final AnnualChallengeSummary annualChallenge;
  final MilestonesSummary milestones;
  final RereadStatsSummary rereadStats;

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
    yearlyHistory: YearlyHistorySummary(
      years: [
        YearlyReadingStat(
          year: 2024,
          totalSeconds: 180000,
          activeDays: 90,
          averageDailySeconds: 2000,
          booksTouched: 8,
          completedBooks: 5,
          topBookTitle: 'Dune',
          topBookSeconds: 54000,
        ),
        YearlyReadingStat(
          year: 2025,
          totalSeconds: 240000,
          activeDays: 120,
          averageDailySeconds: 2000,
          booksTouched: 12,
          completedBooks: 8,
          topBookTitle: 'Foundation',
          topBookSeconds: 60000,
        ),
      ],
      bestYear: YearlyReadingStat(
        year: 2025,
        totalSeconds: 240000,
        activeDays: 120,
        averageDailySeconds: 2000,
        booksTouched: 12,
        completedBooks: 8,
        topBookTitle: 'Foundation',
        topBookSeconds: 60000,
      ),
      yoyDeltaPercent: 33.3,
      totalAllTimeSeconds: 420000,
    ),
    monthlyComparison: MonthlyComparisonSummary(
      currentMonthSeconds: 28800,
      prevMonthSameDaySeconds: 21600,
      prevMonthFullSeconds: 43200,
      pacingDeltaPercent: 33.3,
      dayOfMonth: 15,
    ),
    annualProjection: AnnualProjectionSummary(
      year: 2026,
      last30DaysDailyAvgSeconds: 2400,
      yearToDateSeconds: 180000,
      projectedYearSeconds: 360000,
      completedBooksThisYear: 6,
      projectedBooksThisYear: 14,
      remainingDaysInYear: 120,
    ),
    monthlyGoalCalendar: MonthlyGoalCalendarSummary(
      year: 2026,
      month: 12,
      firstWeekday: 2,
      daysInMonth: 31,
      dayStatuses: [
        GoalDayStatus.met,
        GoalDayStatus.partial,
        GoalDayStatus.met,
        GoalDayStatus.none,
        GoalDayStatus.met,
      ],
      metDaysCount: 12,
      activeDaysCount: 18,
      goalMinutes: 30,
    ),
    formatDistribution: [
      FormatDistributionItem(
        format: 'EPUB',
        bookCount: 18,
        readingSeconds: 120000,
      ),
      FormatDistributionItem(
        format: 'PDF',
        bookCount: 5,
        readingSeconds: 36000,
      ),
    ],
    almostFinishedBooks: [],
    stalledBooks: [],
    estimatedFinishBooks: [],
    ratingDistribution: RatingDistributionSummary(
      countsByStar: {1: 0, 2: 1, 3: 2, 4: 5, 5: 7},
      ratedCount: 15,
      averageRating: 4.2,
      topRatedBooks: [],
    ),
    notesActivity: NotesActivitySummary(
      totalCount: 42,
      last7DaysCount: 5,
      last30DaysCount: 18,
      colorCounts: {'66CCFF': 20, 'FFDD00': 14, 'FF7777': 8},
      topBooks: [
        TopAnnotatedBook(bookTitle: 'Dune', noteCount: 16),
      ],
    ),
    spacedFlashbacks: [],
    annualChallenge: AnnualChallengeSummary(
      year: 2026,
      goalBooks: 12,
      completedBooks: 8,
      expectedByNow: 7,
      paceDelta: 1,
      progress: 0.67,
    ),
    milestones: MilestonesSummary(
      milestones: [
        ReadingMilestone(
          id: 'hours_10',
          titleEs: '10h leídas',
          titleEn: '10h read',
          currentValue: 42,
          targetValue: 10,
          unlocked: true,
        ),
        ReadingMilestone(
          id: 'hours_50',
          titleEs: '50h leídas',
          titleEn: '50h read',
          currentValue: 42,
          targetValue: 50,
          unlocked: false,
        ),
      ],
      unlockedCount: 1,
    ),
    rereadStats: RereadStatsSummary(
      totalRereads: 4,
      rereadBooksCount: 2,
      rereadsThisYear: 2,
      rereadRatePercent: 12.5,
      topBooks: [],
      rereadsByYear: {2025: 2, 2026: 2},
    ),
  );
}

final readingInsightsProvider =
    FutureProvider<ReadingInsightsData>((ref) async {
  final goalMinutes = ref.watch(
    prefsProvider.select((p) => p.dailyReadingGoalMinutes),
  );
  final annualGoal = ref.watch(
    prefsProvider.select((p) => p.annualBookGoal),
  );
  final safeIds = ref.watch(
    prefsProvider.select((p) => p.safeBookIds),
  );
  ref.watch(prefsProvider.select((p) => p.bookRereadHistoryRaw));
  final rereadHistory = Prefs().allRereadHistory;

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
  final notes = await bookNoteDao.selectAllScopedNotes();

  final now = DateTime.now();
  final recordsSummary = computeReadingRecords(
    records: records,
    books: books,
    today: now,
  );
  final rereadStats = computeRereadStats(
    books: books,
    rereadHistory: rereadHistory,
    today: now,
  );

  return ReadingInsightsData(
    dailyGoal: computeDailyGoal(
      records: records,
      goalMinutes: goalMinutes,
      today: now,
    ),
    records: recordsSummary,
    habits: computeReadingHabits(records),
    topAuthors: computeTopAuthors(records: scopedRecords, books: books),
    topTags: computeTopTags(
      records: scopedRecords,
      tags: tags,
      bookIdToTagIds: bookTagMap,
    ),
    yearlyHistory: computeYearlyHistory(
      records: records,
      scopedRecords: scopedRecords,
      books: books,
    ),
    monthlyComparison: computeMonthlyComparison(
      records: records,
      today: now,
    ),
    annualProjection: computeAnnualProjection(
      records: records,
      books: books,
      today: now,
    ),
    monthlyGoalCalendar: computeMonthlyGoalCalendar(
      records: records,
      goalMinutes: goalMinutes,
      today: now,
    ),
    formatDistribution: computeFormatDistribution(
      books: books,
      scopedRecords: scopedRecords,
    ),
    almostFinishedBooks: computeAlmostFinishedBooks(books: books),
    stalledBooks: computeStalledBooks(
      books: books,
      scopedRecords: scopedRecords,
      today: now,
    ),
    estimatedFinishBooks: computeEstimatedFinishBooks(
      books: books,
      scopedRecords: scopedRecords,
    ),
    ratingDistribution: computeRatingDistribution(books: books),
    notesActivity: computeNotesActivity(
      notes: notes,
      books: books,
      today: now,
    ),
    spacedFlashbacks: computeSpacedFlashbacks(
      notes: notes,
      books: books,
      today: now,
    ),
    annualChallenge: computeAnnualChallenge(
      books: books,
      goalBooks: annualGoal,
      today: now,
    ),
    milestones: computeMilestones(
      records: records,
      recordsSummary: recordsSummary,
      notesCount: notes.length,
      totalRereads: rereadStats.totalRereads,
    ),
    rereadStats: rereadStats,
  );
});
