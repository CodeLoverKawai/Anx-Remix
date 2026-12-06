import 'package:anx_reader/config/shared_preference_provider.dart';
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

class DailyGoalTile extends StatisticsDashboardTileBase {
  const DailyGoalTile();

  @override
  StatisticsDashboardTileMetadata get metadata {
    final l10n = l10nLocal;
    return StatisticsDashboardTileMetadata(
      type: StatisticsDashboardTileType.dailyGoal,
      title: l10n.tileDailyGoalTitle,
      description: l10n.tileDailyGoalDescription,
      columnSpan: 2,
      rowSpan: 2,
      icon: Icons.track_changes_rounded,
    );
  }

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.track_changes_rounded);
  }

  @override
  void onTap(BuildContext context, WidgetRef ref) {
    _showGoalPickerDialog(context);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) => _DailyGoalContent(
        summary: data.dailyGoal,
        onEditGoal: () => _showGoalPickerDialog(context),
      ),
    );
  }

  Future<void> _showGoalPickerDialog(BuildContext context) async {
    final l10n = L10n.of(context);
    var selectedMinutes = Prefs().dailyReadingGoalMinutes;
    const presets = [15, 30, 45, 60, 90];

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            final theme = Theme.of(context);
            return AlertDialog(
              title: Text(l10n.tileDailyGoalEditTitle),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.tileDailyGoalMinutes(selectedMinutes),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Slider(
                    value: selectedMinutes.toDouble().clamp(5, 180),
                    min: 5,
                    max: 180,
                    divisions: 35,
                    label: l10n.tileDailyGoalMinutes(selectedMinutes),
                    onChanged: (value) {
                      setState(() => selectedMinutes = (value / 5).round() * 5);
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: presets.map((minutes) {
                      final isSelected = selectedMinutes == minutes;
                      return ChoiceChip(
                        label: Text(l10n.tileDailyGoalMinutes(minutes)),
                        selected: isSelected,
                        onSelected: (_) {
                          setState(() => selectedMinutes = minutes);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.commonCancel),
                ),
                FilledButton(
                  onPressed: () {
                    Prefs().dailyReadingGoalMinutes = selectedMinutes;
                    Navigator.of(dialogContext).pop();
                  },
                  child: Text(l10n.commonSave),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _DailyGoalContent extends StatelessWidget {
  const _DailyGoalContent({
    required this.summary,
    required this.onEditGoal,
  });

  final DailyGoalSummary summary;
  final VoidCallback onEditGoal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = L10n.of(context);
    final clampedProgress = summary.progress.clamp(0.0, 1.0);
    final percent = (summary.progress * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.tileDailyGoalTitle,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            InkWell(
              onTap: onEditGoal,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  l10n.tileDailyGoalMinutes(summary.goalMinutes),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
        const Spacer(),
        Row(
          children: [
            SizedBox(
              width: 54,
              height: 54,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: clampedProgress,
                    strokeWidth: 6,
                    strokeCap: StrokeCap.round,
                    backgroundColor:
                        colors.surfaceContainerHighest.withValues(alpha: 0.7),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      summary.isGoalMetToday ? colors.tertiary : colors.primary,
                    ),
                  ),
                  Text(
                    '$percent%',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    convertSeconds(summary.todaySeconds),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    summary.isGoalMetToday
                        ? l10n.tileDailyGoalReached
                        : l10n.tileDailyGoalWeekSummary(summary.daysMetLast7),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: summary.isGoalMetToday
                          ? colors.tertiary
                          : colors.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        const Spacer(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(summary.last7MetFlags.length, (index) {
            final met = summary.last7MetFlags[index];
            final isToday = index == summary.last7MetFlags.length - 1;
            return Container(
              width: 14,
              height: 6,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: met
                    ? (isToday ? colors.tertiary : colors.primary)
                    : colors.outlineVariant.withValues(alpha: 0.45),
              ),
            );
          }),
        ),
      ],
    );
  }
}
