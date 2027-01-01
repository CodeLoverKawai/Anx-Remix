import 'dart:math';

import 'package:anx_reader/providers/reading_insights_provider.dart';
import 'package:anx_reader/service/statistics/extended_insights_calculator.dart';
import 'package:anx_reader/utils/date/convert_seconds.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_base.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_metadata.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_registry.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/tile_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MonthlyComparisonTile extends StatisticsDashboardTileBase {
  const MonthlyComparisonTile();

  @override
  StatisticsDashboardTileMetadata get metadata =>
      StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.monthlyComparison,
        title: tileStr(
          null,
          es: 'Mes vs mes pasado',
          en: 'Month vs Last Month',
        ),
        description: tileStr(
          null,
          es: 'Compara tu lectura de este mes con el mismo día del mes anterior.',
          en: 'Compares this month reading pace against last month at the same day.',
        ),
        columnSpan: 2,
        rowSpan: 2,
        icon: Icons.compare_arrows_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.compare_arrows_rounded);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) =>
          _MonthlyComparisonContent(summary: data.monthlyComparison),
    );
  }
}

class _MonthlyComparisonContent extends StatelessWidget {
  const _MonthlyComparisonContent({required this.summary});

  final MonthlyComparisonSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final delta = summary.pacingDeltaPercent;
    final maxSecs = max(
      1,
      max(summary.currentMonthSeconds, summary.prevMonthSameDaySeconds),
    );

    final isUp = (delta ?? 0) >= 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tileStr(
                  context,
                  es: 'Mes vs pasado',
                  en: 'Monthly Pace',
                ),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (delta != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: (isUp ? colors.tertiary : colors.error)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${isUp ? '+' : ''}${delta.toStringAsFixed(0)}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isUp ? colors.tertiary : colors.error,
                    fontWeight: FontWeight.bold,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
        const Spacer(),
        _BarLine(
          label: tileStr(context, es: 'Este mes', en: 'This month'),
          value: convertSeconds(summary.currentMonthSeconds),
          fraction: summary.currentMonthSeconds / maxSecs,
          color: colors.primary,
        ),
        const SizedBox(height: 8),
        _BarLine(
          label: tileStr(
            context,
            es: 'Mes ant. (día ${summary.dayOfMonth})',
            en: 'Last mo. (day ${summary.dayOfMonth})',
          ),
          value: convertSeconds(summary.prevMonthSameDaySeconds),
          fraction: summary.prevMonthSameDaySeconds / maxSecs,
          color: colors.secondary,
        ),
        const Spacer(),
        Text(
          tileStr(
            context,
            es: 'Total mes ant.: ${convertSeconds(summary.prevMonthFullSeconds)}',
            en: 'Last mo. full: ${convertSeconds(summary.prevMonthFullSeconds)}',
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

class _BarLine extends StatelessWidget {
  const _BarLine({
    required this.label,
    required this.value,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String value;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              value,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.bold,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction.clamp(0.0, 1.0),
            minHeight: 6,
            color: color,
            backgroundColor:
                theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }
}
