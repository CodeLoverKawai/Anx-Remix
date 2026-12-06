import 'dart:math';

import 'package:anx_reader/providers/statistic_data.dart';
import 'package:anx_reader/utils/date/convert_seconds.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class StatisticChart extends ConsumerStatefulWidget {
  final List<int> readingTime;
  final List<String> xLabels;

  const StatisticChart({
    super.key,
    required this.readingTime,
    required this.xLabels,
  });

  @override
  ConsumerState<StatisticChart> createState() => _StatisticChartState();
}

class _StatisticChartState extends ConsumerState<StatisticChart> {
  int? touchedIndex;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final maxRaw = widget.readingTime.isEmpty
        ? 0
        : widget.readingTime.reduce(max);
    final maxY = maxRaw > 0 ? maxRaw * 1.25 : 60.0;

    return BarChart(
      BarChartData(
        barTouchData: _barTouchData(colorScheme),
        titlesData: _titlesData(colorScheme),
        borderData: FlBorderData(show: false),
        barGroups: _barGroups(colorScheme),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 4,
          getDrawingHorizontalLine: (_) => FlLine(
            color: colorScheme.outlineVariant.withValues(alpha: 0.3),
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
        ),
        alignment: BarChartAlignment.spaceAround,
        maxY: maxY,
      ),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  BarTouchData _barTouchData(ColorScheme colorScheme) {
    return BarTouchData(
      enabled: true,
      touchTooltipData: BarTouchTooltipData(
        tooltipRoundedRadius: 10,
        tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        getTooltipColor: (_) => colorScheme.inverseSurface,
        getTooltipItem: (group, groupIndex, rod, rodIndex) {
          final idx = group.x.toInt();
          if (touchedIndex != null &&
              idx == touchedIndex &&
              idx >= 0 &&
              idx < widget.readingTime.length) {
            return BarTooltipItem(
              convertSeconds(widget.readingTime[idx]),
              TextStyle(
                color: colorScheme.onInverseSurface,
                fontWeight: FontWeight.w600,
                fontSize: 12,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            );
          }
          return null;
        },
      ),
      touchCallback: (FlTouchEvent event, BarTouchResponse? response) {
        if (response?.spot != null) {
          final index = response!.spot!.touchedBarGroupIndex;
          setState(() {
            touchedIndex = index;
            if (event is FlTapUpEvent) {
              if (widget.readingTime.length == 12) {
                ref.read(statisticDataProvider.notifier).touchMonth(index);
              } else {
                ref
                    .read(statisticDataProvider.notifier)
                    .touchDay(widget.xLabels.length, index);
              }
            }
          });
        }
      },
    );
  }

  FlTitlesData _titlesData(ColorScheme colorScheme) => FlTitlesData(
        show: true,
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 30,
            getTitlesWidget: (value, meta) =>
                _getTitles(value, meta, colorScheme),
          ),
        ),
        leftTitles: const AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        topTitles: const AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        rightTitles: const AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
      );

  List<BarChartGroupData> _barGroups(ColorScheme colorScheme) {
    final count = widget.readingTime.length;
    final rodWidth = count > 20 ? 7.0 : (count > 10 ? 12.0 : 18.0);
    return List<BarChartGroupData>.generate(count, (i) {
      final isTouched = touchedIndex == i;
      final gradient = LinearGradient(
        colors: isTouched
            ? [
                colorScheme.tertiary,
                colorScheme.primary,
              ]
            : [
                colorScheme.primary,
                colorScheme.primary.withValues(alpha: 0.55),
              ],
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
      );
      return BarChartGroupData(
        x: i,
        barRods: [
          BarChartRodData(
            toY: widget.readingTime[i].toDouble(),
            width: rodWidth,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(6),
              bottom: Radius.circular(2),
            ),
            gradient: gradient,
          ),
        ],
        showingTooltipIndicators: isTouched ? const [0] : const [],
      );
    });
  }

  SideTitleWidget _getTitles(
    double value,
    TitleMeta meta,
    ColorScheme colorScheme,
  ) {
    final idx = value.toInt();
    final label =
        (idx >= 0 && idx < widget.xLabels.length) ? widget.xLabels[idx] : '';
    final isTouched = touchedIndex == idx;
    return SideTitleWidget(
      meta: meta,
      child: Text(
        label,
        style: TextStyle(
          color: isTouched ? colorScheme.primary : colorScheme.onSurfaceVariant,
          fontWeight: isTouched ? FontWeight.bold : FontWeight.w500,
          fontSize: 12,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
