import 'dart:math';

import 'package:anx_reader/providers/reading_insights_provider.dart';
import 'package:anx_reader/service/statistics/extended_insights_calculator.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_base.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_metadata.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_registry.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/tile_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MilestonesTile extends StatisticsDashboardTileBase {
  const MilestonesTile();

  @override
  StatisticsDashboardTileMetadata get metadata =>
      StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.milestones,
        title: tileStr(
          null,
          es: 'Logros e hitos',
          en: 'Reading Milestones',
        ),
        description: tileStr(
          null,
          es: 'Insignias locales desbloqueadas por horas, rachas, libros y notas.',
          en: 'Local badges unlocked from reading hours, streaks, books, and notes.',
        ),
        columnSpan: 2,
        rowSpan: 2,
        icon: Icons.workspace_premium_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.workspace_premium_rounded);
  }

  @override
  Size flipSize(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Size(
      min(460.0, screen.width * 0.92),
      min(520.0, screen.height * 0.8),
    );
  }

  @override
  Widget buildContent(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
    return AsyncSkeletonWrapper<ReadingInsightsData>(
      asyncValue: asyncValue,
      mock: ReadingInsightsData.mock,
      builder: (data, _) => _MilestonesCompact(summary: data.milestones),
    );
  }

  @override
  Widget buildFlipSide(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(readingInsightsProvider);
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
                  child: Text(
                    metadata.title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: AsyncSkeletonWrapper<ReadingInsightsData>(
                asyncValue: asyncValue,
                mock: ReadingInsightsData.mock,
                builder: (data, _) =>
                    _MilestonesDetail(summary: data.milestones),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MilestonesCompact extends StatelessWidget {
  const _MilestonesCompact({required this.summary});

  final MilestonesSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final unlocked = summary.milestones.where((m) => m.unlocked).toList();
    final nextLocked = summary.milestones.where((m) => !m.unlocked).toList()
      ..sort((a, b) => b.progress.compareTo(a.progress));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tileStr(context, es: 'Logros', en: 'Milestones'),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '${summary.unlockedCount}/${summary.totalCount}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.primary,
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
            value: summary.totalCount == 0
                ? 0
                : summary.unlockedCount / summary.totalCount,
            minHeight: 5,
            backgroundColor: colors.surfaceContainerHighest,
          ),
        ),
        const Spacer(),
        if (unlocked.isNotEmpty)
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: unlocked.take(3).map((m) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.tertiaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  tileStr(context, es: m.titleEs, en: m.titleEn),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colors.onTertiaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            }).toList(),
          )
        else
          Text(
            tileStr(
              context,
              es: 'Sigue leyendo para desbloquear tu primer logro',
              en: 'Keep reading to unlock your first badge',
            ),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
        const Spacer(),
        if (nextLocked.isNotEmpty)
          Text(
            tileStr(
              context,
              es: 'Próx.: ${nextLocked.first.titleEs} (${(nextLocked.first.progress * 100).round()}%)',
              en: 'Next: ${nextLocked.first.titleEn} (${(nextLocked.first.progress * 100).round()}%)',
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

class _MilestonesDetail extends StatelessWidget {
  const _MilestonesDetail({required this.summary});

  final MilestonesSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListView.separated(
      itemCount: summary.milestones.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final m = summary.milestones[index];
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: m.unlocked
                  ? colors.tertiary.withValues(alpha: 0.6)
                  : colors.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(
                m.unlocked
                    ? Icons.verified_rounded
                    : Icons.lock_outline_rounded,
                size: 20,
                color: m.unlocked ? colors.tertiary : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tileStr(context, es: m.titleEs, en: m.titleEn),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: m.progress,
                        minHeight: 4,
                        color: m.unlocked ? colors.tertiary : colors.primary,
                        backgroundColor: colors.surfaceContainerHighest,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${min(m.currentValue, m.targetValue)}/${m.targetValue}',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
