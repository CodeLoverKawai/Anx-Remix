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

class TopAuthorsTagsTile extends StatisticsDashboardTileBase {
  const TopAuthorsTagsTile();

  @override
  StatisticsDashboardTileMetadata get metadata {
    final l10n = l10nLocal;
    return StatisticsDashboardTileMetadata(
      type: StatisticsDashboardTileType.topAuthorsTags,
      title: l10n.tileTopAuthorsTagsTitle,
      description: l10n.tileTopAuthorsTagsDescription,
      columnSpan: 4,
      rowSpan: 2,
      icon: Icons.leaderboard_outlined,
    );
  }

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.leaderboard_outlined);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) => _TopAuthorsTagsContent(
        topAuthors: data.topAuthors,
        topTags: data.topTags,
      ),
    );
  }
}

class _TopAuthorsTagsContent extends StatefulWidget {
  const _TopAuthorsTagsContent({
    required this.topAuthors,
    required this.topTags,
  });

  final List<RankedReadingBucket> topAuthors;
  final List<RankedReadingBucket> topTags;

  @override
  State<_TopAuthorsTagsContent> createState() => _TopAuthorsTagsContentState();
}

class _TopAuthorsTagsContentState extends State<_TopAuthorsTagsContent> {
  bool _showTags = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = L10n.of(context);

    final items = _showTags ? widget.topTags : widget.topAuthors;
    final maxSeconds = items.isNotEmpty ? items.first.seconds : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.tileTopAuthorsTagsTitle,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            _CompactToggle(
              leftLabel: l10n.tileTopAuthorsTab,
              rightLabel: l10n.tileTopTagsTab,
              isRightSelected: _showTags,
              onChanged: (value) => setState(() => _showTags = value),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          Expanded(
            child: Center(
              child: Text(
                _showTags ? l10n.tileTopTagsEmpty : l10n.tileTopAuthorsEmpty,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: items.take(4).map((bucket) {
                final ratio =
                    maxSeconds > 0 ? bucket.seconds / maxSeconds : 0.0;
                final barColor = bucket.color ?? colors.primary;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            bucket.label,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          convertSeconds(bucket.seconds),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio.clamp(0.04, 1.0),
                        minHeight: 5,
                        backgroundColor:
                            colors.surfaceContainerHighest.withValues(alpha: 0.6),
                        valueColor: AlwaysStoppedAnimation<Color>(barColor),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}

class _CompactToggle extends StatelessWidget {
  const _CompactToggle({
    required this.leftLabel,
    required this.rightLabel,
    required this.isRightSelected,
    required this.onChanged,
  });

  final String leftLabel;
  final String rightLabel;
  final bool isRightSelected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textStyle = Theme.of(context).textTheme.labelSmall;

    Widget chip(String label, bool selected, VoidCallback onTap) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: selected ? colors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: textStyle?.copyWith(
              color: selected ? colors.onPrimary : colors.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          chip(leftLabel, !isRightSelected, () => onChanged(false)),
          chip(rightLabel, isRightSelected, () => onChanged(true)),
        ],
      ),
    );
  }
}
