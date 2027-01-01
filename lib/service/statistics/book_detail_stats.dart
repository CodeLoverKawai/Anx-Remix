import 'dart:math';

import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/models/reading_time.dart';

class BookDailyReadingPoint {
  const BookDailyReadingPoint({
    required this.date,
    required this.seconds,
  });

  final DateTime date;
  final int seconds;
}

class BookDetailStats {
  const BookDetailStats({
    required this.totalSeconds,
    required this.activeDays,
    required this.averageDaySeconds,
    required this.bestDayDate,
    required this.bestDaySeconds,
    required this.firstReadDate,
    required this.lastReadDate,
    required this.longestStreak,
    required this.currentStreak,
    required this.estimatedRemainingSeconds,
    required this.dailySeries,
    required this.notesTotal,
    required this.highlightsCount,
    required this.notesWithCommentCount,
    required this.bookmarksCount,
    required this.noteColorCounts,
    required this.recentNotes,
  });

  final int totalSeconds;
  final int activeDays;
  final int averageDaySeconds;
  final DateTime? bestDayDate;
  final int bestDaySeconds;
  final DateTime? firstReadDate;
  final DateTime? lastReadDate;
  final int longestStreak;
  final int currentStreak;
  final int? estimatedRemainingSeconds;

  /// Daily aggregated reading sessions sorted ascending by date.
  final List<BookDailyReadingPoint> dailySeries;

  final int notesTotal;
  final int highlightsCount;
  final int notesWithCommentCount;
  final int bookmarksCount;
  final Map<String, int> noteColorCounts;
  final List<BookNote> recentNotes;
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

BookDetailStats computeBookDetailStats({
  required Book book,
  required List<ReadingTime> sessions,
  required List<BookNote> notes,
  DateTime? today,
}) {
  final anchor = _dateOnly(today ?? DateTime.now());
  final byDay = <DateTime, int>{};

  for (final s in sessions) {
    if (s.readingTime <= 0) continue;
    final dt = s.startedAt;
    if (dt == null) continue;
    final day = _dateOnly(dt);
    byDay[day] = (byDay[day] ?? 0) + s.readingTime;
  }

  final sortedDays = byDay.keys.toList()..sort();
  var totalSeconds = 0;
  DateTime? bestDay;
  var bestSecs = 0;

  final series = <BookDailyReadingPoint>[];
  for (final day in sortedDays) {
    final secs = byDay[day]!;
    totalSeconds += secs;
    if (secs > bestSecs) {
      bestSecs = secs;
      bestDay = day;
    }
    series.add(BookDailyReadingPoint(date: day, seconds: secs));
  }

  var longestStreak = 0;
  var currentStreak = 0;
  if (sortedDays.isNotEmpty) {
    longestStreak = 1;
    var run = 1;
    for (var i = 1; i < sortedDays.length; i++) {
      final diff = sortedDays[i].difference(sortedDays[i - 1]).inDays;
      if (diff == 1) {
        run++;
        if (run > longestStreak) longestStreak = run;
      } else if (diff > 1) {
        run = 1;
      }
    }

    var cursor = byDay.containsKey(anchor)
        ? anchor
        : anchor.subtract(const Duration(days: 1));
    while (byDay.containsKey(cursor)) {
      currentStreak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
  }

  int? estRemaining;
  if (book.readingPercentage >= 0.03 &&
      book.readingPercentage < 0.99 &&
      totalSeconds >= 60) {
    final pct = book.readingPercentage.clamp(0.03, 0.99);
    estRemaining =
        (totalSeconds * (1.0 - pct) / pct).round().clamp(60, 3600 * 500);
  }

  var highlights = 0;
  var withComment = 0;
  var bookmarks = 0;
  final colorCounts = <String, int>{};

  for (final n in notes) {
    if (n.type == 'bookmark') {
      bookmarks++;
    } else {
      highlights++;
    }
    if (n.readerNote != null && n.readerNote!.trim().isNotEmpty) {
      withComment++;
    }
    final c = n.color.trim().replaceAll('#', '').toUpperCase();
    if (c.isNotEmpty) {
      colorCounts[c] = (colorCounts[c] ?? 0) + 1;
    }
  }

  final recentNotes = notes
      .where((n) =>
          n.content.trim().isNotEmpty ||
          (n.readerNote != null && n.readerNote!.trim().isNotEmpty))
      .take(3)
      .toList(growable: false);

  return BookDetailStats(
    totalSeconds: totalSeconds,
    activeDays: sortedDays.length,
    averageDaySeconds:
        sortedDays.isEmpty ? 0 : (totalSeconds / sortedDays.length).round(),
    bestDayDate: bestDay,
    bestDaySeconds: bestSecs,
    firstReadDate: sortedDays.isEmpty ? null : sortedDays.first,
    lastReadDate: sortedDays.isEmpty ? null : sortedDays.last,
    longestStreak: longestStreak,
    currentStreak: currentStreak,
    estimatedRemainingSeconds: estRemaining,
    dailySeries: series,
    notesTotal: notes.length,
    highlightsCount: highlights,
    notesWithCommentCount: withComment,
    bookmarksCount: bookmarks,
    noteColorCounts: colorCounts,
    recentNotes: recentNotes,
  );
}

/// Builds chart series (dates, daily seconds, cumulative seconds) for a window
/// of [days] (`null` = all recorded days).
({List<DateTime> dates, List<int> daily, List<int> cumulative})
    buildBookChartSeries({
  required List<BookDailyReadingPoint> dailySeries,
  int? days,
  DateTime? today,
}) {
  if (dailySeries.isEmpty) {
    return (dates: const [], daily: const [], cumulative: const []);
  }

  final anchor = _dateOnly(today ?? DateTime.now());
  final byDay = {for (final p in dailySeries) p.date: p.seconds};

  final dates = <DateTime>[];
  final daily = <int>[];
  final cumulative = <int>[];

  if (days != null && days > 0) {
    final start = anchor.subtract(Duration(days: days - 1));
    var running = 0;
    for (var i = 0; i < days; i++) {
      final d = start.add(Duration(days: i));
      final secs = byDay[d] ?? 0;
      running += secs;
      dates.add(d);
      daily.add(secs);
      cumulative.add(running);
    }
  } else {
    var running = 0;
    for (final p in dailySeries) {
      running += max(0, p.seconds);
      dates.add(p.date);
      daily.add(max(0, p.seconds));
      cumulative.add(running);
    }
  }

  return (dates: dates, daily: daily, cumulative: cumulative);
}
