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

class AnnualProjectionTile extends StatisticsDashboardTileBase {
  const AnnualProjectionTile();

  @override
  StatisticsDashboardTileMetadata get metadata =>
      StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.annualProjection,
        title: tileStr(
          null,
          es: 'Proyección anual',
          en: 'Annual Projection',
        ),
        description: tileStr(
          null,
          es: 'Estima horas y libros al cierre del año según tu ritmo reciente.',
          en: 'Projects year-end hours and finished books from your 30-day pace.',
        ),
        columnSpan: 2,
        rowSpan: 2,
        icon: Icons.trending_up_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.trending_up_rounded);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) =>
          _AnnualProjectionContent(summary: data.annualProjection),
    );
  }
}

class _AnnualProjectionContent extends StatelessWidget {
  const _AnnualProjectionContent({required this.summary});

  final AnnualProjectionSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final projectedHours = (summary.projectedYearSeconds / 3600.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tileStr(
            context,
            es: 'Proyección ${summary.year}',
            en: '${summary.year} Forecast',
          ),
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const Spacer(),
        Text(
          '~${projectedHours.toStringAsFixed(0)}h',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: colors.primary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          tileStr(
            context,
            es: '~${summary.projectedBooksThisYear} libros estimados',
            en: '~${summary.projectedBooksThisYear} projected books',
          ),
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const Spacer(),
        Text(
          tileStr(
            context,
            es: 'Ritmo 30d: ${convertSeconds(summary.last30DaysDailyAvgSeconds)}/día',
            en: '30d pace: ${convertSeconds(summary.last30DaysDailyAvgSeconds)}/day',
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
