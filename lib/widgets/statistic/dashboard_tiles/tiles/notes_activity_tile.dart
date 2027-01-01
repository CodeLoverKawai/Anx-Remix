import 'package:anx_reader/providers/reading_insights_provider.dart';
import 'package:anx_reader/service/statistics/extended_insights_calculator.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_base.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_metadata.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_registry.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/tile_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NotesActivityTile extends StatisticsDashboardTileBase {
  const NotesActivityTile();

  @override
  StatisticsDashboardTileMetadata get metadata =>
      StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.notesActivity,
        title: tileStr(
          null,
          es: 'Actividad de notas',
          en: 'Notes Activity',
        ),
        description: tileStr(
          null,
          es: 'Subrayados y notas recientes, colores usados y libros más anotados.',
          en: 'Recent highlights, color breakdown, and most annotated books.',
        ),
        columnSpan: 2,
        rowSpan: 2,
        icon: Icons.edit_note_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.edit_note_rounded);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) =>
          _NotesActivityContent(summary: data.notesActivity),
    );
  }
}

class _NotesActivityContent extends StatelessWidget {
  const _NotesActivityContent({required this.summary});

  final NotesActivitySummary summary;

  Color _parseColor(String hex, Color fallback) {
    try {
      final clean = hex.replaceAll('#', '');
      if (clean.length == 6) {
        return Color(int.parse('FF$clean', radix: 16));
      }
      if (clean.length == 8) {
        return Color(int.parse(clean, radix: 16));
      }
    } catch (_) {}
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final topColors = summary.colorCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tileStr(context, es: 'Actividad notas', en: 'Notes Activity'),
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const Spacer(),
        Row(
          children: [
            Expanded(
              child: _StatMini(
                label: tileStr(context, es: '7 días', en: '7 days'),
                value: '${summary.last7DaysCount}',
                color: colors.primary,
              ),
            ),
            Expanded(
              child: _StatMini(
                label: tileStr(context, es: '30 días', en: '30 days'),
                value: '${summary.last30DaysCount}',
                color: colors.tertiary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (topColors.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: topColors.take(4).map((e) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _parseColor(e.key, colors.primary),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${e.value}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        const Spacer(),
        if (summary.topBooks.isNotEmpty)
          Text(
            'Top: ${summary.topBooks.first.bookTitle} (${summary.topBooks.first.noteCount})',
            style: theme.textTheme.labelSmall
                ?.copyWith(color: colors.onSurfaceVariant),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          )
        else
          Text(
            tileStr(
              context,
              es: 'Total: ${summary.totalCount} notas',
              en: 'Total: ${summary.totalCount} notes',
            ),
            style: theme.textTheme.labelSmall
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
      ],
    );
  }
}

class _StatMini extends StatelessWidget {
  const _StatMini({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
