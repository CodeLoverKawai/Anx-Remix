import 'package:anx_reader/providers/reading_insights_provider.dart';
import 'package:anx_reader/service/statistics/extended_insights_calculator.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_base.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_metadata.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_registry.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/tile_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class MonthlyGoalCalendarTile extends StatisticsDashboardTileBase {
  const MonthlyGoalCalendarTile();

  @override
  StatisticsDashboardTileMetadata get metadata =>
      StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.monthlyGoalCalendar,
        title: tileStr(
          null,
          es: 'Calendario de metas',
          en: 'Goal Calendar',
        ),
        description: tileStr(
          null,
          es: 'Días del mes actual donde cumpliste tu meta diaria de lectura.',
          en: 'Monthly mini calendar highlighting daily reading goal completion.',
        ),
        columnSpan: 2,
        rowSpan: 2,
        icon: Icons.calendar_month_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.calendar_month_rounded);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) =>
          _MonthlyGoalCalendarContent(summary: data.monthlyGoalCalendar),
    );
  }
}

class _MonthlyGoalCalendarContent extends StatelessWidget {
  const _MonthlyGoalCalendarContent({required this.summary});

  final MonthlyGoalCalendarSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final monthLabel = DateFormat.MMM(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(DateTime(summary.year, summary.month, 1));

    final leadingBlanks = (summary.firstWeekday - 1).clamp(0, 6);
    final cells = <GoalDayStatus?>[
      ...List<GoalDayStatus?>.filled(leadingBlanks, null),
      ...summary.dayStatuses,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${tileStr(context, es: 'Metas', en: 'Goals')} · $monthLabel',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '${summary.metDaysCount}/${summary.daysInMonth}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.bold,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: 3,
              mainAxisSpacing: 3,
            ),
            itemCount: cells.length,
            itemBuilder: (context, index) {
              final status = cells[index];
              if (status == null) {
                return const SizedBox.shrink();
              }
              Color bg;
              switch (status) {
                case GoalDayStatus.met:
                  bg = colors.tertiary;
                  break;
                case GoalDayStatus.partial:
                  bg = colors.primary.withValues(alpha: 0.45);
                  break;
                case GoalDayStatus.none:
                  bg = colors.outlineVariant.withValues(alpha: 0.35);
                  break;
                case GoalDayStatus.future:
                  bg = colors.outlineVariant.withValues(alpha: 0.12);
                  break;
              }
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        Text(
          tileStr(
            context,
            es: '${summary.metDaysCount} cumplidos · ${summary.activeDaysCount} activos',
            en: '${summary.metDaysCount} met · ${summary.activeDaysCount} active',
          ),
          style: theme.textTheme.labelSmall
              ?.copyWith(color: colors.onSurfaceVariant),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
