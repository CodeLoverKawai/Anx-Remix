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

class ReadingRecordsTile extends StatisticsDashboardTileBase {
  const ReadingRecordsTile();

  @override
  StatisticsDashboardTileMetadata get metadata {
    final l10n = l10nLocal;
    return StatisticsDashboardTileMetadata(
      type: StatisticsDashboardTileType.readingRecords,
      title: l10n.tileReadingRecordsTitle,
      description: l10n.tileReadingRecordsDescription,
      columnSpan: 2,
      rowSpan: 2,
      icon: Icons.emoji_events_outlined,
    );
  }

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.emoji_events_outlined);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) => _ReadingRecordsContent(records: data.records),
    );
  }
}

class _ReadingRecordsContent extends StatelessWidget {
  const _ReadingRecordsContent({required this.records});

  final ReadingRecordsSummary records;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = L10n.of(context);
    final bestDateLabel = records.bestDayDate != null
        ? DateFormat.MMMd(Localizations.localeOf(context).toLanguageTag())
            .format(records.bestDayDate!)
        : '—';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.tileReadingRecordsTitle,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const Spacer(),
        _RecordRow(
          icon: Icons.av_timer_rounded,
          color: colors.primary,
          label: l10n.tileReadingRecordsDailyAvg,
          value: convertSeconds(records.averageDailySeconds),
        ),
        const SizedBox(height: 6),
        _RecordRow(
          icon: Icons.star_rounded,
          color: colors.tertiary,
          label: '${l10n.tileReadingRecordsBestDay} ($bestDateLabel)',
          value: convertSeconds(records.bestDaySeconds),
        ),
        const SizedBox(height: 6),
        _RecordRow(
          icon: Icons.check_circle_outline_rounded,
          color: colors.secondary,
          label: l10n.tileReadingRecordsFinished,
          value: '${records.completedBooksCount}',
        ),
        const Spacer(),
      ],
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          value,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.bold,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
