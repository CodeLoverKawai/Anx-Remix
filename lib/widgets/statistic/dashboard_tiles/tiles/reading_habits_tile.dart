import 'dart:math';

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/providers/reading_insights_provider.dart';
import 'package:anx_reader/service/statistics/reading_insights_calculator.dart';
import 'package:anx_reader/utils/date/convert_seconds.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_base.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_metadata.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class ReadingHabitsTile extends StatisticsDashboardTileBase {
  const ReadingHabitsTile();

  @override
  StatisticsDashboardTileMetadata get metadata {
    final l10n = l10nLocal;
    return StatisticsDashboardTileMetadata(
      type: StatisticsDashboardTileType.readingHabits,
      title: l10n.tileReadingHabitsTitle,
      description: l10n.tileReadingHabitsDescription,
      columnSpan: 4,
      rowSpan: 2,
      icon: Icons.schedule_rounded,
    );
  }

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.schedule_rounded);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) => _ReadingHabitsContent(habits: data.habits),
    );
  }
}

class _ReadingHabitsContent extends StatelessWidget {
  const _ReadingHabitsContent({required this.habits});

  final ReadingHabitsSummary habits;

  String _weekdayShort(BuildContext context, int weekday) {
    // 2024-01-01 is a Monday (weekday == 1).
    final date = DateTime(2024, 1, weekday);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return DateFormat.E(locale).format(date);
  }

  String _timeOfDayLabel(L10n l10n, ReadingTimeOfDay tod) {
    switch (tod) {
      case ReadingTimeOfDay.morning:
        return l10n.tileReadingHabitsMorning;
      case ReadingTimeOfDay.afternoon:
        return l10n.tileReadingHabitsAfternoon;
      case ReadingTimeOfDay.evening:
        return l10n.tileReadingHabitsEvening;
      case ReadingTimeOfDay.night:
        return l10n.tileReadingHabitsNight;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = L10n.of(context);

    final maxSeconds = habits.weekdaySeconds.values.fold<int>(0, max);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              l10n.tileReadingHabitsTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (habits.peakWeekday != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${l10n.tileReadingHabitsPeakDay}: ${_weekdayShort(context, habits.peakWeekday!)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (habits.hasHourlyTimestamps && habits.peakTimeOfDay != null) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.tertiaryContainer.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _timeOfDayLabel(l10n, habits.peakTimeOfDay!),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onTertiaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (maxSeconds == 0)
          Expanded(
            child: Center(
              child: Text(
                l10n.tileReadingHabitsNoData,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(7, (i) {
                final wd = i + 1;
                final seconds = habits.weekdaySeconds[wd] ?? 0;
                final ratio = maxSeconds > 0 ? seconds / maxSeconds : 0.0;
                final isPeak = wd == habits.peakWeekday;
                return Expanded(
                  child: Tooltip(
                    message:
                        '${_weekdayShort(context, wd)}: ${convertSeconds(seconds)}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: ratio > 0 ? max(ratio, 0.08) : 0.04,
                                widthFactor: 0.7,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(6),
                                      bottom: Radius.circular(2),
                                    ),
                                    color: isPeak
                                        ? colors.primary
                                        : colors.primary.withValues(alpha: 0.35),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _weekdayShort(context, wd),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight:
                                  isPeak ? FontWeight.bold : FontWeight.normal,
                              color: isPeak
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}
