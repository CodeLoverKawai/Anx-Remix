import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/providers/reading_insights_provider.dart';
import 'package:anx_reader/service/statistics/extended_insights_calculator.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_base.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_metadata.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_registry.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/tile_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AnnualChallengeTile extends StatisticsDashboardTileBase {
  const AnnualChallengeTile();

  @override
  StatisticsDashboardTileMetadata get metadata =>
      StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.annualChallenge,
        title: tileStr(
          null,
          es: 'Reto anual de libros',
          en: 'Annual Book Challenge',
        ),
        description: tileStr(
          null,
          es: 'Fija una meta de libros al año y sigue si vas adelantado o atrasado.',
          en: 'Set a yearly book target and track whether you are ahead of pace.',
        ),
        columnSpan: 2,
        rowSpan: 2,
        icon: Icons.military_tech_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.military_tech_rounded);
  }

  @override
  void onTap(BuildContext context, WidgetRef ref) {
    _showGoalDialog(context);
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) => _AnnualChallengeContent(
        summary: data.annualChallenge,
        onEditGoal: () => _showGoalDialog(context),
      ),
    );
  }

  Future<void> _showGoalDialog(BuildContext context) async {
    final l10n = L10n.of(context);
    var selected = Prefs().annualBookGoal;
    const presets = [6, 12, 24, 36, 52];

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            final theme = Theme.of(context);
            return AlertDialog(
              title: Text(
                tileStr(
                  context,
                  es: 'Meta anual de libros',
                  en: 'Annual Book Goal',
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tileStr(
                      context,
                      es: '$selected libros',
                      en: '$selected books',
                    ),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Slider(
                    value: selected.toDouble().clamp(1, 100),
                    min: 1,
                    max: 100,
                    divisions: 99,
                    label: '$selected',
                    onChanged: (v) => setState(() => selected = v.round()),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: presets.map((n) {
                      return ChoiceChip(
                        label: Text('$n'),
                        selected: selected == n,
                        onSelected: (_) => setState(() => selected = n),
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
                    Prefs().annualBookGoal = selected;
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

class _AnnualChallengeContent extends StatelessWidget {
  const _AnnualChallengeContent({
    required this.summary,
    required this.onEditGoal,
  });

  final AnnualChallengeSummary summary;
  final VoidCallback onEditGoal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pct = (summary.progress * 100).round();
    final isAhead = summary.paceDelta >= 0;

    final paceLabel = summary.paceDelta == 0
        ? tileStr(context, es: 'Justo a ritmo', en: 'Right on pace')
        : isAhead
            ? tileStr(
                context,
                es: '+${summary.paceDelta} adelantado',
                en: '+${summary.paceDelta} ahead',
              )
            : tileStr(
                context,
                es: '${summary.paceDelta} atrasado',
                en: '${summary.paceDelta} behind',
              );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tileStr(
                  context,
                  es: 'Reto ${summary.year}',
                  en: '${summary.year} Challenge',
                ),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            InkWell(
              onTap: onEditGoal,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text(
                  tileStr(context, es: 'Editar', en: 'Edit'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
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
              width: 52,
              height: 52,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: summary.progress.clamp(0.0, 1.0),
                    strokeWidth: 6,
                    strokeCap: StrokeCap.round,
                    backgroundColor: colors.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      summary.completedBooks >= summary.goalBooks
                          ? colors.tertiary
                          : colors.primary,
                    ),
                  ),
                  Text(
                    '$pct%',
                    style: theme.textTheme.labelSmall?.copyWith(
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
                    '${summary.completedBooks} / ${summary.goalBooks}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    paceLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isAhead ? colors.tertiary : colors.error,
                      fontWeight: FontWeight.w600,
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
      ],
    );
  }
}
