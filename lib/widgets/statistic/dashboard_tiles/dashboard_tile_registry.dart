import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_base.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/almost_finished_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/annual_challenge_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/annual_projection_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/books_total_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/completion_progress_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/continue_reading_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/daily_goal_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/estimated_finish_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/format_distribution_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/library_totals_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/milestones_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/monthly_comparison_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/monthly_goal_calendar_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/notes_activity_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/notes_total_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/period_summary_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/random_highlight_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/rating_distribution_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/reading_days_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/reading_duration_trend_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/reading_habits_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/reading_records_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/reading_streak_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/reread_stats_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/spaced_flashback_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/stalled_books_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/top_authors_tags_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/top_book_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/total_time_tile.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/yearly_history_tile.dart';

/// Types of dashboard tiles that can appear in the statistics dashboard.
enum StatisticsDashboardTileType {
  totalTime,
  libraryTotals,
  periodSummary,
  booksTotal,
  readingDaysTotal,
  notesTotal,
  readingStreak,
  randomHighlight,
  readingDurationLast7,
  readingDurationLast30,
  completionProgress,
  topBook,
  continueReading,
  dailyGoal,
  readingRecords,
  readingHabits,
  topAuthorsTags,
  yearlyHistory,
  monthlyComparison,
  annualProjection,
  monthlyGoalCalendar,
  formatDistribution,
  almostFinished,
  stalledBooks,
  estimatedFinish,
  ratingDistribution,
  notesActivity,
  spacedFlashback,
  annualChallenge,
  milestones,
  rereadStats,
}

/// Default order for dashboard tiles when the user has not customized the layout.
const List<StatisticsDashboardTileType> defaultStatisticsDashboardTiles = [
  StatisticsDashboardTileType.yearlyHistory,
  StatisticsDashboardTileType.dailyGoal,
  StatisticsDashboardTileType.annualChallenge,
  StatisticsDashboardTileType.rereadStats,
  StatisticsDashboardTileType.monthlyComparison,
  StatisticsDashboardTileType.readingRecords,
  StatisticsDashboardTileType.readingHabits,
  StatisticsDashboardTileType.topAuthorsTags,
  StatisticsDashboardTileType.readingDaysTotal,
  StatisticsDashboardTileType.booksTotal,
  StatisticsDashboardTileType.periodSummary,
  StatisticsDashboardTileType.topBook,
  StatisticsDashboardTileType.readingStreak,
  StatisticsDashboardTileType.randomHighlight,
  StatisticsDashboardTileType.completionProgress,
  StatisticsDashboardTileType.readingDurationLast7,
  StatisticsDashboardTileType.readingDurationLast30,
];

final Map<StatisticsDashboardTileType, StatisticsDashboardTileBase>
    dashboardTileRegistry = {
  StatisticsDashboardTileType.totalTime: const TotalTimeTile(),
  StatisticsDashboardTileType.libraryTotals: const LibraryTotalsTile(),
  StatisticsDashboardTileType.periodSummary: const PeriodSummaryTile(),
  StatisticsDashboardTileType.booksTotal: const BooksTotalTile(),
  StatisticsDashboardTileType.readingDaysTotal: const ReadingDaysTile(),
  StatisticsDashboardTileType.notesTotal: const NotesTotalTile(),
  StatisticsDashboardTileType.readingStreak: const ReadingStreakTile(),
  StatisticsDashboardTileType.randomHighlight: const RandomHighlightTile(),
  StatisticsDashboardTileType.readingDurationLast7: ReadingDurationLast7Tile(),
  StatisticsDashboardTileType.readingDurationLast30:
      ReadingDurationLast30Tile(),
  StatisticsDashboardTileType.completionProgress:
      const CompletionProgressTile(),
  StatisticsDashboardTileType.topBook: const TopBookTile(),
  StatisticsDashboardTileType.continueReading: const ContinueReadingTile(),
  StatisticsDashboardTileType.dailyGoal: const DailyGoalTile(),
  StatisticsDashboardTileType.readingRecords: const ReadingRecordsTile(),
  StatisticsDashboardTileType.readingHabits: const ReadingHabitsTile(),
  StatisticsDashboardTileType.topAuthorsTags: const TopAuthorsTagsTile(),
  StatisticsDashboardTileType.yearlyHistory: const YearlyHistoryTile(),
  StatisticsDashboardTileType.monthlyComparison: const MonthlyComparisonTile(),
  StatisticsDashboardTileType.annualProjection: const AnnualProjectionTile(),
  StatisticsDashboardTileType.monthlyGoalCalendar:
      const MonthlyGoalCalendarTile(),
  StatisticsDashboardTileType.formatDistribution:
      const FormatDistributionTile(),
  StatisticsDashboardTileType.almostFinished: const AlmostFinishedTile(),
  StatisticsDashboardTileType.stalledBooks: const StalledBooksTile(),
  StatisticsDashboardTileType.estimatedFinish: const EstimatedFinishTile(),
  StatisticsDashboardTileType.ratingDistribution:
      const RatingDistributionTile(),
  StatisticsDashboardTileType.notesActivity: const NotesActivityTile(),
  StatisticsDashboardTileType.spacedFlashback: const SpacedFlashbackTile(),
  StatisticsDashboardTileType.annualChallenge: const AnnualChallengeTile(),
  StatisticsDashboardTileType.milestones: const MilestonesTile(),
  StatisticsDashboardTileType.rereadStats: const RereadStatsTile(),
};
