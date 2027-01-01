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

class FormatDistributionTile extends StatisticsDashboardTileBase {
  const FormatDistributionTile();

  @override
  StatisticsDashboardTileMetadata get metadata =>
      StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.formatDistribution,
        title: tileStr(
          null,
          es: 'Formatos de lectura',
          en: 'Book Formats',
        ),
        description: tileStr(
          null,
          es: 'Distribución de tu biblioteca y tiempo por formato (EPUB, PDF, MD...).',
          en: 'Breakdown of your library and reading time by file format.',
        ),
        columnSpan: 2,
        rowSpan: 2,
        icon: Icons.pie_chart_outline_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.pie_chart_outline_rounded);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) =>
          _FormatDistributionContent(items: data.formatDistribution),
    );
  }
}

class _FormatDistributionContent extends StatelessWidget {
  const _FormatDistributionContent({required this.items});

  final List<FormatDistributionItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = [
      colors.primary,
      colors.tertiary,
      colors.secondary,
      colors.error,
    ];

    if (items.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tileStr(context, es: 'Formatos', en: 'Formats'),
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          Text(
            tileStr(context, es: 'Sin libros', en: 'No books'),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
          const Spacer(),
        ],
      );
    }

    final top = items.take(4).toList();
    final totalBooks = items.fold<int>(0, (s, e) => s + e.bookCount);
    final totalSecs = items.fold<int>(0, (s, e) => s + e.readingSeconds);
    final useTime = totalSecs > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tileStr(context, es: 'Formatos', en: 'Formats'),
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            height: 10,
            child: Row(
              children: List.generate(top.length, (i) {
                final item = top[i];
                final weight = useTime
                    ? max(1, item.readingSeconds)
                    : max(1, item.bookCount);
                return Expanded(
                  flex: weight,
                  child: Container(color: palette[i % palette.length]),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(min(3, top.length), (i) {
              final item = top[i];
              final pct = useTime
                  ? (item.readingSeconds / totalSecs * 100).round()
                  : (item.bookCount / max(1, totalBooks) * 100).round();
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: palette[i % palette.length],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${item.format} (${item.bookCount})',
                        style: theme.textTheme.labelSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      useTime && item.readingSeconds > 0
                          ? convertSeconds(item.readingSeconds)
                          : '$pct%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}
