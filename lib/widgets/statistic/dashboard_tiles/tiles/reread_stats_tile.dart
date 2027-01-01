import 'dart:math';

import 'package:anx_reader/page/book_detail.dart';
import 'package:anx_reader/providers/reading_insights_provider.dart';
import 'package:anx_reader/service/statistics/extended_insights_calculator.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_base.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_metadata.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_registry.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/tile_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class RereadStatsTile extends StatisticsDashboardTileBase {
  const RereadStatsTile();

  @override
  StatisticsDashboardTileMetadata get metadata =>
      StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.rereadStats,
        title: tileStr(
          null,
          es: 'Relecturas',
          en: 'Reread Stats',
        ),
        description: tileStr(
          null,
          es: 'Contador global de relecturas, libros favoritos releídos y evolución por año.',
          en: 'Total rereads, most reread books, and yearly reread breakdown.',
        ),
        columnSpan: 2,
        rowSpan: 2,
        icon: Icons.repeat_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    return cornerIcon(context, Icons.repeat_rounded);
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
      builder: (data, _) => _RereadStatsCompact(summary: data.rereadStats),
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
              child: AsyncSkeletonWrapper<ReadingInsightsData>(
                asyncValue: asyncValue,
                mock: ReadingInsightsData.mock,
                builder: (data, _) =>
                    _RereadStatsDetail(summary: data.rereadStats),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RereadStatsCompact extends StatelessWidget {
  const _RereadStatsCompact({required this.summary});

  final RereadStatsSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tileStr(context, es: 'Relecturas', en: 'Rereads'),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (summary.rereadsThisYear > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  tileStr(
                    context,
                    es: '+${summary.rereadsThisYear} este año',
                    en: '+${summary.rereadsThisYear} this yr',
                  ),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        const Spacer(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '${summary.totalRereads}',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colors.primary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                tileStr(
                  context,
                  es: 'en ${summary.rereadBooksCount} libros',
                  en: 'across ${summary.rereadBooksCount} books',
                ),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const Spacer(),
        if (summary.topBooks.isNotEmpty)
          Text(
            'Top: ${summary.topBooks.first.book.title} (${summary.topBooks.first.rereadCount}x)',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          )
        else
          Text(
            tileStr(
              context,
              es: 'Registra relecturas en Detalles',
              en: 'Log rereads from Book Details',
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

class _RereadStatsDetail extends StatelessWidget {
  const _RereadStatsDetail({required this.summary});

  final RereadStatsSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (summary.totalRereads == 0) {
      return Center(
        child: Text(
          tileStr(
            context,
            es: 'Aún no has registrado relecturas.\nAbre los detalles de un libro y toca "Releer".',
            en: 'No rereads logged yet.\nOpen any Book Detail and tap "Reread".',
          ),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: colors.onSurfaceVariant),
        ),
      );
    }

    final yearsDesc = summary.rereadsByYear.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return ListView(
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              avatar: const Icon(Icons.repeat_rounded, size: 16),
              label: Text(
                tileStr(
                  context,
                  es: '${summary.totalRereads} relecturas',
                  en: '${summary.totalRereads} rereads',
                ),
              ),
            ),
            Chip(
              avatar: const Icon(Icons.menu_book_outlined, size: 16),
              label: Text(
                tileStr(
                  context,
                  es: '${summary.rereadBooksCount} libros (${summary.rereadRatePercent.toStringAsFixed(0)}%)',
                  en: '${summary.rereadBooksCount} books (${summary.rereadRatePercent.toStringAsFixed(0)}%)',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          tileStr(context, es: 'Más releídos', en: 'Most Reread Books'),
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...summary.topBooks.map((item) {
          final lastStr = DateFormat('yyyy-MM-dd').format(item.lastRereadDate);
          return ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            tileColor: colors.surfaceContainer,
            title: Text(
              item.book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              tileStr(
                context,
                es: 'Última relectura: $lastStr',
                en: 'Last reread: $lastStr',
              ),
              style: theme.textTheme.labelSmall,
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${item.rereadCount}x',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colors.onPrimaryContainer,
                ),
              ),
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BookDetail(book: item.book),
                ),
              );
            },
          );
        }),
        if (yearsDesc.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            tileStr(context, es: 'Relecturas por año', en: 'Rereads by Year'),
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: yearsDesc.map((y) {
              return Chip(
                visualDensity: VisualDensity.compact,
                label: Text('$y: ${summary.rereadsByYear[y]}'),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
