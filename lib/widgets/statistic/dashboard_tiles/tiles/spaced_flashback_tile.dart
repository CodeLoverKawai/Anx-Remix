import 'package:anx_reader/providers/reading_insights_provider.dart';
import 'package:anx_reader/service/statistics/extended_insights_calculator.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_base.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_metadata.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_registry.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/tile_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SpacedFlashbackTile extends StatisticsDashboardTileBase {
  const SpacedFlashbackTile();

  @override
  StatisticsDashboardTileMetadata get metadata =>
      StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.spacedFlashback,
        title: tileStr(
          null,
          es: 'Repaso espaciado',
          en: 'Spaced Flashback',
        ),
        description: tileStr(
          null,
          es: 'Trae de vuelta notas de hace 1 semana, 1 mes o 1 año para repasar.',
          en: 'Surfaces highlights from ~1 week, ~1 month, or ~1 year ago.',
        ),
        columnSpan: 2,
        rowSpan: 2,
        icon: Icons.history_edu_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.history_edu_rounded);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) =>
          _SpacedFlashbackContent(items: data.spacedFlashbacks),
    );
  }
}

class _SpacedFlashbackContent extends StatelessWidget {
  const _SpacedFlashbackContent({required this.items});

  final List<SpacedFlashbackItem> items;

  String _bucketLabel(BuildContext context, SpacedFlashbackItem item) {
    switch (item.bucket) {
      case FlashbackBucket.year:
        return tileStr(context, es: 'Hace ~1 año', en: '~1 year ago');
      case FlashbackBucket.month:
        return tileStr(context, es: 'Hace ~1 mes', en: '~1 month ago');
      case FlashbackBucket.week:
        return tileStr(context, es: 'Hace ~1 semana', en: '~1 week ago');
      case FlashbackBucket.archive:
        return item.daysAgo <= 0
            ? tileStr(context, es: 'Hoy', en: 'Today')
            : tileStr(
                context,
                es: 'Hace ${item.daysAgo}d',
                en: '${item.daysAgo}d ago',
              );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (items.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tileStr(context, es: 'Repaso espaciado', en: 'Flashback'),
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          Center(
            child: Text(
              tileStr(
                context,
                es: 'Subraya pasajes para ver repasos aquí',
                en: 'Highlight passages to see flashbacks here',
              ),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ),
          const Spacer(),
        ],
      );
    }

    final item = items.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tileStr(context, es: 'Repaso', en: 'Flashback'),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _bucketLabel(context, item),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Text(
            '“${item.note.content.trim()}”',
            style: theme.textTheme.bodySmall?.copyWith(
              fontStyle: FontStyle.italic,
              height: 1.3,
            ),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (item.bookTitle.isNotEmpty)
          Text(
            '— ${item.bookTitle}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }
}
