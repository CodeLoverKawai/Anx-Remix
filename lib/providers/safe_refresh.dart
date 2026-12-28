import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/heatmap_data.dart';
import 'package:anx_reader/providers/last_read_book_provider.dart';
import 'package:anx_reader/providers/notes_statistics.dart';
import 'package:anx_reader/providers/random_highlight_provider.dart';
import 'package:anx_reader/providers/reading_completion_provider.dart';
import 'package:anx_reader/providers/reading_duration_trend_provider.dart';
import 'package:anx_reader/providers/reading_insights_provider.dart';
import 'package:anx_reader/providers/reading_streak_provider.dart';
import 'package:anx_reader/providers/statictics_summary_value.dart';
import 'package:anx_reader/providers/statistic_data.dart';
import 'package:anx_reader/providers/total_reading_time.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Invalidates statistics and notes providers via a [ProviderContainer]
/// (safe to call from `dispose()` as well as active widgets).
void invalidateBunkerStatsProviders(ProviderContainer container) {
  container.invalidate(totalReadingTimeProvider);
  container.invalidate(heatmapDataProvider);
  container.invalidate(lastReadBookProvider);
  container.invalidate(readingCompletionProvider);
  container.invalidate(readingInsightsProvider);
  container.invalidate(readingStreakProvider);
  container.invalidate(readingDurationTrendProvider);
  container.invalidate(randomHighlightProvider);
  container.invalidate(statisticDataProvider);
  container.invalidate(staticticsSummaryValueProvider);
  container.invalidate(notesStatisticsProvider);
  container.invalidate(bookIdAndNotesProvider);
}

/// Refreshes bookshelf, statistics, and notes providers whenever books are
/// moved into or out of the Bunker (or when entering/exiting Bunker mode)
/// so hidden books disappear/reappear everywhere immediately.
Future<void> refreshSafeDependentProviders(WidgetRef ref) async {
  await ref.read(bookListProvider.notifier).refresh();
  ref.invalidate(totalReadingTimeProvider);
  ref.invalidate(heatmapDataProvider);
  ref.invalidate(lastReadBookProvider);
  ref.invalidate(readingCompletionProvider);
  ref.invalidate(readingInsightsProvider);
  ref.invalidate(readingStreakProvider);
  ref.invalidate(readingDurationTrendProvider);
  ref.invalidate(randomHighlightProvider);
  ref.invalidate(statisticDataProvider);
  ref.invalidate(staticticsSummaryValueProvider);
  ref.invalidate(notesStatisticsProvider);
  ref.invalidate(bookIdAndNotesProvider);
}
