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

class YearlyHistoryTile extends StatisticsDashboardTileBase {
  const YearlyHistoryTile();

  @override
  StatisticsDashboardTileMetadata get metadata =>
      StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.yearlyHistory,
        title: tileStr(
          null,
          es: 'Histórico por años',
          en: 'Yearly History',
        ),
        description: tileStr(
          null,
          es: 'Evolución anual de horas leídas, días activos y libros por año.',
          en: 'Year-by-year reading hours, active days, and top books.',
        ),
        columnSpan: 4,
        rowSpan: 2,
        icon: Icons.timeline_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.timeline_rounded);
  }

  @override
  Size flipSize(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Size(
      min(520.0, screen.width * 0.92),
      min(540.0, screen.height * 0.82),
    );
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) => _YearlyHistoryCompact(summary: data.yearlyHistory),
    );
  }

  @override
  Widget buildFlipSide(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    final detail = AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) => _YearlyHistoryDetail(summary: data.yearlyHistory),
    );

    final theme = Theme.of(context);
    final size = flipSize(context);

    return Container(
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: Row(
              children: [
                Icon(metadata.icon, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        metadata.title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                      Text(
                        metadata.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer
                              .withValues(alpha: 0.85),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: detail,
            ),
          ),
        ],
      ),
    );
  }
}

class _YearlyHistoryCompact extends StatelessWidget {
  const _YearlyHistoryCompact({required this.summary});

  final YearlyHistorySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final years = summary.years;

    if (years.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tileStr(context, es: 'Histórico por años', en: 'Yearly History'),
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          Center(
            child: Text(
              tileStr(
                context,
                es: 'Sin registros anuales aún',
                en: 'No yearly records yet',
              ),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
          const Spacer(),
        ],
      );
    }

    // Show up to the most recent 6 years in the compact tile
    final visible =
        years.length > 6 ? years.sublist(years.length - 6) : years;
    final maxSecs = visible.fold<int>(
      1,
      (prev, e) => max(prev, e.totalSeconds),
    );
    final bestYear = summary.bestYear;
    final yoy = summary.yoyDeltaPercent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tileStr(
                  context,
                  es: 'Histórico por años',
                  en: 'Yearly History',
                ),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (yoy != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: (yoy >= 0 ? colors.tertiary : colors.error)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${yoy >= 0 ? '+' : ''}${yoy.toStringAsFixed(0)}% YoY',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: yoy >= 0 ? colors.tertiary : colors.error,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: visible.map((stat) {
              final ratio = (stat.totalSeconds / maxSecs).clamp(0.08, 1.0);
              final isBest = bestYear != null && stat.year == bestYear.year;
              final hours = stat.totalSeconds / 3600.0;
              final hourLabel = hours >= 10
                  ? '${hours.round()}h'
                  : '${hours.toStringAsFixed(1)}h';

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        hourLabel,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight:
                              isBest ? FontWeight.bold : FontWeight.w500,
                          color: isBest
                              ? colors.primary
                              : colors.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: ratio,
                            widthFactor: 0.65,
                            child: Container(
                              decoration: BoxDecoration(
                                color: isBest
                                    ? colors.primary
                                    : colors.primary.withValues(alpha: 0.42),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(6),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${stat.year}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight:
                              isBest ? FontWeight.bold : FontWeight.normal,
                          color: isBest
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            if (bestYear != null)
              Expanded(
                child: Text(
                  tileStr(
                    context,
                    es: 'Mejor año: ${bestYear.year} (${convertSeconds(bestYear.totalSeconds)})',
                    en: 'Best year: ${bestYear.year} (${convertSeconds(bestYear.totalSeconds)})',
                  ),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            Text(
              tileStr(
                context,
                es: 'Toca para detalle',
                en: 'Tap for details',
              ),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _YearlyHistoryDetail extends StatelessWidget {
  const _YearlyHistoryDetail({required this.summary});

  final YearlyHistorySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final yearsDesc = summary.years.reversed.toList();

    if (yearsDesc.isEmpty) {
      return Center(
        child: Text(
          tileStr(
            context,
            es: 'Aún no hay historial anual de lectura.',
            en: 'No yearly reading history yet.',
          ),
        ),
      );
    }

    final maxSecs = yearsDesc.fold<int>(1, (p, e) => max(p, e.totalSeconds));

    return ListView.separated(
      itemCount: yearsDesc.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final stat = yearsDesc[index];
        final isBest =
            summary.bestYear != null && stat.year == summary.bestYear!.year;
        final pct = (stat.totalSeconds / maxSecs).clamp(0.0, 1.0);

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isBest
                  ? colors.primary.withValues(alpha: 0.6)
                  : colors.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '${stat.year}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isBest ? colors.primary : null,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (isBest) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.emoji_events_rounded,
                        size: 16, color: colors.primary),
                  ],
                  const Spacer(),
                  Text(
                    convertSeconds(stat.totalSeconds),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: pct,
                  minHeight: 6,
                  backgroundColor: colors.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    tileStr(
                      context,
                      es: '${stat.activeDays} días activos',
                      en: '${stat.activeDays} active days',
                    ),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  Text(
                    tileStr(
                      context,
                      es: 'Prom: ${convertSeconds(stat.averageDailySeconds)}/día',
                      en: 'Avg: ${convertSeconds(stat.averageDailySeconds)}/day',
                    ),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  Text(
                    tileStr(
                      context,
                      es: '${stat.booksTouched} libros · ${stat.completedBooks} terminados',
                      en: '${stat.booksTouched} books · ${stat.completedBooks} finished',
                    ),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
              if (stat.topBookTitle != null &&
                  stat.topBookTitle!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  tileStr(
                    context,
                    es: 'Top: ${stat.topBookTitle} (${convertSeconds(stat.topBookSeconds)})',
                    en: 'Top: ${stat.topBookTitle} (${convertSeconds(stat.topBookSeconds)})',
                  ),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
