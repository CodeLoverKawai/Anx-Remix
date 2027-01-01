import 'dart:math';

import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/models/reading_time.dart';
import 'package:anx_reader/service/statistics/reading_insights_calculator.dart';

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

Map<DateTime, int> _groupByDay(List<ReadingTime> records) {
  final byDay = <DateTime, int>{};
  for (final r in records) {
    if (r.readingTime <= 0) continue;
    final dt = r.startedAt;
    if (dt == null) continue;
    final day = _dateOnly(dt);
    byDay[day] = (byDay[day] ?? 0) + r.readingTime;
  }
  return byDay;
}

// ---------------------------------------------------------------------------
// 1. Yearly Historical Summary
// ---------------------------------------------------------------------------

class YearlyReadingStat {
  const YearlyReadingStat({
    required this.year,
    required this.totalSeconds,
    required this.activeDays,
    required this.averageDailySeconds,
    required this.booksTouched,
    required this.completedBooks,
    this.topBookTitle,
    this.topBookSeconds = 0,
  });

  final int year;
  final int totalSeconds;
  final int activeDays;
  final int averageDailySeconds;
  final int booksTouched;
  final int completedBooks;
  final String? topBookTitle;
  final int topBookSeconds;
}

class YearlyHistorySummary {
  const YearlyHistorySummary({
    required this.years,
    required this.bestYear,
    required this.yoyDeltaPercent,
    required this.totalAllTimeSeconds,
  });

  final List<YearlyReadingStat> years;
  final YearlyReadingStat? bestYear;

  /// Percentage change of the latest year vs the year immediately before it.
  final double? yoyDeltaPercent;
  final int totalAllTimeSeconds;
}

YearlyHistorySummary computeYearlyHistory({
  required List<ReadingTime> records,
  required List<ReadingTime> scopedRecords,
  required List<Book> books,
}) {
  final bookById = {for (final b in books) b.id: b};

  final secondsByYear = <int, int>{};
  final daysByYear = <int, Set<DateTime>>{};
  for (final r in records) {
    if (r.readingTime <= 0) continue;
    final dt = r.startedAt;
    if (dt == null) continue;
    final y = dt.year;
    secondsByYear[y] = (secondsByYear[y] ?? 0) + r.readingTime;
    (daysByYear[y] ??= <DateTime>{}).add(_dateOnly(dt));
  }

  final booksTouchedByYear = <int, Set<int>>{};
  final bookSecondsByYear = <int, Map<int, int>>{};
  for (final r in scopedRecords) {
    if (r.readingTime <= 0) continue;
    final dt = r.startedAt;
    if (dt == null) continue;
    final y = dt.year;
    (booksTouchedByYear[y] ??= <int>{}).add(r.bookId);
    final perBook = bookSecondsByYear[y] ??= <int, int>{};
    perBook[r.bookId] = (perBook[r.bookId] ?? 0) + r.readingTime;
  }

  final completedByYear = <int, int>{};
  for (final b in books) {
    if (b.isDeleted || b.readingPercentage < 0.99) continue;
    final y = b.updateTime.year;
    completedByYear[y] = (completedByYear[y] ?? 0) + 1;
  }

  final allYears = <int>{
    ...secondsByYear.keys,
    ...completedByYear.keys,
  }.toList()
    ..sort();

  final stats = <YearlyReadingStat>[];
  YearlyReadingStat? bestYear;
  var totalAllTime = 0;

  for (final y in allYears) {
    final secs = secondsByYear[y] ?? 0;
    final days = daysByYear[y]?.length ?? 0;
    final avg = days > 0 ? (secs / days).round() : 0;
    final touched = booksTouchedByYear[y]?.length ?? 0;
    final completed = completedByYear[y] ?? 0;

    String? topTitle;
    var topSecs = 0;
    final perBook = bookSecondsByYear[y];
    if (perBook != null) {
      for (final entry in perBook.entries) {
        if (entry.value > topSecs && bookById.containsKey(entry.key)) {
          topSecs = entry.value;
          topTitle = bookById[entry.key]!.title;
        }
      }
    }

    final stat = YearlyReadingStat(
      year: y,
      totalSeconds: secs,
      activeDays: days,
      averageDailySeconds: avg,
      booksTouched: touched,
      completedBooks: completed,
      topBookTitle: topTitle,
      topBookSeconds: topSecs,
    );
    stats.add(stat);
    totalAllTime += secs;
    if (bestYear == null || stat.totalSeconds > bestYear.totalSeconds) {
      bestYear = stat;
    }
  }

  double? yoy;
  if (stats.length >= 2) {
    final latest = stats[stats.length - 1];
    final prev = stats[stats.length - 2];
    if (prev.totalSeconds > 0 && latest.year == prev.year + 1) {
      yoy = ((latest.totalSeconds - prev.totalSeconds) / prev.totalSeconds) *
          100.0;
    }
  }

  return YearlyHistorySummary(
    years: stats,
    bestYear: bestYear,
    yoyDeltaPercent: yoy,
    totalAllTimeSeconds: totalAllTime,
  );
}

// ---------------------------------------------------------------------------
// 2. Monthly Comparison (This Month vs Previous Month Pacing)
// ---------------------------------------------------------------------------

class MonthlyComparisonSummary {
  const MonthlyComparisonSummary({
    required this.currentMonthSeconds,
    required this.prevMonthSameDaySeconds,
    required this.prevMonthFullSeconds,
    required this.pacingDeltaPercent,
    required this.dayOfMonth,
  });

  final int currentMonthSeconds;
  final int prevMonthSameDaySeconds;
  final int prevMonthFullSeconds;
  final double? pacingDeltaPercent;
  final int dayOfMonth;
}

MonthlyComparisonSummary computeMonthlyComparison({
  required List<ReadingTime> records,
  DateTime? today,
}) {
  final now = _dateOnly(today ?? DateTime.now());
  final prevMonthYear = now.month == 1 ? now.year - 1 : now.year;
  final prevMonth = now.month == 1 ? 12 : now.month - 1;
  final daysInPrevMonth = DateTime(prevMonthYear, prevMonth + 1, 0).day;
  final pacingCutoffDay = min(now.day, daysInPrevMonth);

  var currentSecs = 0;
  var prevSameDaySecs = 0;
  var prevFullSecs = 0;

  for (final r in records) {
    if (r.readingTime <= 0) continue;
    final dt = r.startedAt;
    if (dt == null) continue;
    if (dt.year == now.year && dt.month == now.month && dt.day <= now.day) {
      currentSecs += r.readingTime;
    } else if (dt.year == prevMonthYear && dt.month == prevMonth) {
      prevFullSecs += r.readingTime;
      if (dt.day <= pacingCutoffDay) {
        prevSameDaySecs += r.readingTime;
      }
    }
  }

  double? delta;
  if (prevSameDaySecs > 0) {
    delta = ((currentSecs - prevSameDaySecs) / prevSameDaySecs) * 100.0;
  } else if (currentSecs > 0) {
    delta = 100.0;
  }

  return MonthlyComparisonSummary(
    currentMonthSeconds: currentSecs,
    prevMonthSameDaySeconds: prevSameDaySecs,
    prevMonthFullSeconds: prevFullSecs,
    pacingDeltaPercent: delta,
    dayOfMonth: now.day,
  );
}

// ---------------------------------------------------------------------------
// 3. Annual Pace & Projection
// ---------------------------------------------------------------------------

class AnnualProjectionSummary {
  const AnnualProjectionSummary({
    required this.year,
    required this.last30DaysDailyAvgSeconds,
    required this.yearToDateSeconds,
    required this.projectedYearSeconds,
    required this.completedBooksThisYear,
    required this.projectedBooksThisYear,
    required this.remainingDaysInYear,
  });

  final int year;
  final int last30DaysDailyAvgSeconds;
  final int yearToDateSeconds;
  final int projectedYearSeconds;
  final int completedBooksThisYear;
  final int projectedBooksThisYear;
  final int remainingDaysInYear;
}

AnnualProjectionSummary computeAnnualProjection({
  required List<ReadingTime> records,
  required List<Book> books,
  DateTime? today,
}) {
  final now = _dateOnly(today ?? DateTime.now());
  final yearStart = DateTime(now.year, 1, 1);
  final yearEnd = DateTime(now.year, 12, 31);
  final totalDaysInYear = yearEnd.difference(yearStart).inDays + 1;
  final elapsedDays = now.difference(yearStart).inDays + 1;
  final remainingDays = max(0, yearEnd.difference(now).inDays);
  final last30Start = now.subtract(const Duration(days: 29));

  var last30Secs = 0;
  var ytdSecs = 0;
  for (final r in records) {
    if (r.readingTime <= 0) continue;
    final dt = r.startedAt;
    if (dt == null) continue;
    final day = _dateOnly(dt);
    if (!day.isBefore(last30Start) && !day.isAfter(now)) {
      last30Secs += r.readingTime;
    }
    if (day.year == now.year && !day.isAfter(now)) {
      ytdSecs += r.readingTime;
    }
  }

  final avgDaily = (last30Secs / 30).round();
  final projectedSecs = ytdSecs + avgDaily * remainingDays;

  final completedThisYear = books
      .where((b) =>
          !b.isDeleted &&
          b.readingPercentage >= 0.99 &&
          b.updateTime.year == now.year)
      .length;

  final projectedBooks = elapsedDays > 0
      ? (completedThisYear * (totalDaysInYear / elapsedDays)).round()
      : completedThisYear;

  return AnnualProjectionSummary(
    year: now.year,
    last30DaysDailyAvgSeconds: avgDaily,
    yearToDateSeconds: ytdSecs,
    projectedYearSeconds: projectedSecs,
    completedBooksThisYear: completedThisYear,
    projectedBooksThisYear: max(completedThisYear, projectedBooks),
    remainingDaysInYear: remainingDays,
  );
}

// ---------------------------------------------------------------------------
// 4. Monthly Goal Calendar
// ---------------------------------------------------------------------------

enum GoalDayStatus { none, partial, met, future }

class MonthlyGoalCalendarSummary {
  const MonthlyGoalCalendarSummary({
    required this.year,
    required this.month,
    required this.firstWeekday,
    required this.daysInMonth,
    required this.dayStatuses,
    required this.metDaysCount,
    required this.activeDaysCount,
    required this.goalMinutes,
  });

  final int year;
  final int month;

  /// ISO weekday of day 1 (`1` = Monday .. `7` = Sunday).
  final int firstWeekday;
  final int daysInMonth;

  /// 0-indexed list for day 1..daysInMonth.
  final List<GoalDayStatus> dayStatuses;
  final int metDaysCount;
  final int activeDaysCount;
  final int goalMinutes;
}

MonthlyGoalCalendarSummary computeMonthlyGoalCalendar({
  required List<ReadingTime> records,
  required int goalMinutes,
  DateTime? today,
}) {
  final now = _dateOnly(today ?? DateTime.now());
  final safeGoalMinutes = goalMinutes < 1 ? 1 : goalMinutes;
  final goalSeconds = safeGoalMinutes * 60;
  final firstDay = DateTime(now.year, now.month, 1);
  final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
  final byDay = _groupByDay(records);

  final statuses = <GoalDayStatus>[];
  var metCount = 0;
  var activeCount = 0;

  for (var d = 1; d <= daysInMonth; d++) {
    final date = DateTime(now.year, now.month, d);
    if (date.isAfter(now)) {
      statuses.add(GoalDayStatus.future);
      continue;
    }
    final secs = byDay[date] ?? 0;
    if (secs >= goalSeconds) {
      statuses.add(GoalDayStatus.met);
      metCount++;
      activeCount++;
    } else if (secs > 0) {
      statuses.add(GoalDayStatus.partial);
      activeCount++;
    } else {
      statuses.add(GoalDayStatus.none);
    }
  }

  return MonthlyGoalCalendarSummary(
    year: now.year,
    month: now.month,
    firstWeekday: firstDay.weekday,
    daysInMonth: daysInMonth,
    dayStatuses: statuses,
    metDaysCount: metCount,
    activeDaysCount: activeCount,
    goalMinutes: safeGoalMinutes,
  );
}

// ---------------------------------------------------------------------------
// 5. Format Distribution
// ---------------------------------------------------------------------------

class FormatDistributionItem {
  const FormatDistributionItem({
    required this.format,
    required this.bookCount,
    required this.readingSeconds,
  });

  final String format;
  final int bookCount;
  final int readingSeconds;
}

List<FormatDistributionItem> computeFormatDistribution({
  required List<Book> books,
  required List<ReadingTime> scopedRecords,
}) {
  final secsByBook = <int, int>{};
  for (final r in scopedRecords) {
    if (r.readingTime <= 0) continue;
    secsByBook[r.bookId] = (secsByBook[r.bookId] ?? 0) + r.readingTime;
  }

  final countByFmt = <String, int>{};
  final secsByFmt = <String, int>{};

  for (final b in books) {
    if (b.isDeleted) continue;
    final path = b.filePath.trim().toLowerCase();
    final dot = path.lastIndexOf('.');
    var ext = dot != -1 && dot < path.length - 1
        ? path.substring(dot + 1).toUpperCase()
        : 'OTHER';
    if (ext.length > 6 || ext.contains('/')) {
      ext = 'OTHER';
    }
    countByFmt[ext] = (countByFmt[ext] ?? 0) + 1;
    secsByFmt[ext] = (secsByFmt[ext] ?? 0) + (secsByBook[b.id] ?? 0);
  }

  final items = countByFmt.keys
      .map(
        (fmt) => FormatDistributionItem(
          format: fmt,
          bookCount: countByFmt[fmt] ?? 0,
          readingSeconds: secsByFmt[fmt] ?? 0,
        ),
      )
      .toList()
    ..sort((a, b) {
      final bySec = b.readingSeconds.compareTo(a.readingSeconds);
      if (bySec != 0) return bySec;
      return b.bookCount.compareTo(a.bookCount);
    });

  return items;
}

// ---------------------------------------------------------------------------
// 6. Almost Finished Books (70% - 99%)
// ---------------------------------------------------------------------------

List<Book> computeAlmostFinishedBooks({
  required List<Book> books,
  int limit = 5,
}) {
  final candidates = books
      .where((b) =>
          !b.isDeleted &&
          b.readingPercentage >= 0.70 &&
          b.readingPercentage < 0.99)
      .toList()
    ..sort((a, b) => b.readingPercentage.compareTo(a.readingPercentage));
  return candidates.take(limit).toList(growable: false);
}

// ---------------------------------------------------------------------------
// 7. Stalled / Paused Books (>5%, <95%, >30 days inactive)
// ---------------------------------------------------------------------------

class StalledBookItem {
  const StalledBookItem({
    required this.book,
    required this.daysInactive,
  });

  final Book book;
  final int daysInactive;
}

List<StalledBookItem> computeStalledBooks({
  required List<Book> books,
  required List<ReadingTime> scopedRecords,
  DateTime? today,
  int staleThresholdDays = 30,
  int limit = 5,
}) {
  final now = _dateOnly(today ?? DateTime.now());
  final lastReadByBook = <int, DateTime>{};
  for (final r in scopedRecords) {
    final dt = r.startedAt;
    if (dt == null) continue;
    final prev = lastReadByBook[r.bookId];
    if (prev == null || dt.isAfter(prev)) {
      lastReadByBook[r.bookId] = dt;
    }
  }

  final items = <StalledBookItem>[];
  for (final b in books) {
    if (b.isDeleted) continue;
    if (b.readingPercentage < 0.05 || b.readingPercentage >= 0.95) continue;
    final lastActivity = lastReadByBook[b.id] ?? b.updateTime;
    final days = now.difference(_dateOnly(lastActivity)).inDays;
    if (days >= staleThresholdDays) {
      items.add(StalledBookItem(book: b, daysInactive: days));
    }
  }

  items.sort((a, b) => b.daysInactive.compareTo(a.daysInactive));
  return items.take(limit).toList(growable: false);
}

// ---------------------------------------------------------------------------
// 8. Estimated Time to Finish
// ---------------------------------------------------------------------------

class EstimatedFinishItem {
  const EstimatedFinishItem({
    required this.book,
    required this.spentSeconds,
    required this.estimatedRemainingSeconds,
  });

  final Book book;
  final int spentSeconds;
  final int estimatedRemainingSeconds;
}

List<EstimatedFinishItem> computeEstimatedFinishBooks({
  required List<Book> books,
  required List<ReadingTime> scopedRecords,
  int limit = 4,
}) {
  final secsByBook = <int, int>{};
  for (final r in scopedRecords) {
    if (r.readingTime <= 0) continue;
    secsByBook[r.bookId] = (secsByBook[r.bookId] ?? 0) + r.readingTime;
  }

  final inProgress = books
      .where((b) =>
          !b.isDeleted &&
          b.readingPercentage >= 0.03 &&
          b.readingPercentage < 0.99 &&
          (secsByBook[b.id] ?? 0) >= 60)
      .toList()
    ..sort((a, b) => b.updateTime.compareTo(a.updateTime));

  final results = <EstimatedFinishItem>[];
  for (final b in inProgress.take(limit)) {
    final spent = secsByBook[b.id] ?? 0;
    final pct = b.readingPercentage.clamp(0.03, 0.99);
    final remaining = (spent * (1.0 - pct) / pct).round().clamp(60, 3600 * 500);
    results.add(
      EstimatedFinishItem(
        book: b,
        spentSeconds: spent,
        estimatedRemainingSeconds: remaining,
      ),
    );
  }
  return results;
}

// ---------------------------------------------------------------------------
// 9. Rating Distribution
// ---------------------------------------------------------------------------

class RatingDistributionSummary {
  const RatingDistributionSummary({
    required this.countsByStar,
    required this.ratedCount,
    required this.averageRating,
    required this.topRatedBooks,
  });

  /// Keys 1..5 -> count of books.
  final Map<int, int> countsByStar;
  final int ratedCount;
  final double averageRating;
  final List<Book> topRatedBooks;
}

RatingDistributionSummary computeRatingDistribution({
  required List<Book> books,
}) {
  final counts = <int, int>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0};
  final rated = <Book>[];
  var sum = 0.0;

  for (final b in books) {
    if (b.isDeleted || b.rating <= 0) continue;
    rated.add(b);
    sum += b.rating;
    final bucket = b.rating.round().clamp(1, 5);
    counts[bucket] = (counts[bucket] ?? 0) + 1;
  }

  rated.sort((a, b) {
    final byRating = b.rating.compareTo(a.rating);
    if (byRating != 0) return byRating;
    return b.updateTime.compareTo(a.updateTime);
  });

  return RatingDistributionSummary(
    countsByStar: counts,
    ratedCount: rated.length,
    averageRating: rated.isEmpty ? 0.0 : sum / rated.length,
    topRatedBooks: rated.take(3).toList(growable: false),
  );
}

// ---------------------------------------------------------------------------
// 10. Notes & Highlights Activity
// ---------------------------------------------------------------------------

class TopAnnotatedBook {
  const TopAnnotatedBook({
    required this.bookTitle,
    required this.noteCount,
  });

  final String bookTitle;
  final int noteCount;
}

class NotesActivitySummary {
  const NotesActivitySummary({
    required this.totalCount,
    required this.last7DaysCount,
    required this.last30DaysCount,
    required this.colorCounts,
    required this.topBooks,
  });

  final int totalCount;
  final int last7DaysCount;
  final int last30DaysCount;
  final Map<String, int> colorCounts;
  final List<TopAnnotatedBook> topBooks;
}

NotesActivitySummary computeNotesActivity({
  required List<BookNote> notes,
  required List<Book> books,
  DateTime? today,
}) {
  final now = _dateOnly(today ?? DateTime.now());
  final d7 = now.subtract(const Duration(days: 6));
  final d30 = now.subtract(const Duration(days: 29));
  final bookById = {for (final b in books) b.id: b};

  var last7 = 0;
  var last30 = 0;
  final colorCounts = <String, int>{};
  final byBook = <int, int>{};

  for (final n in notes) {
    final dt = _dateOnly(n.createTime ?? n.updateTime);
    if (!dt.isBefore(d7)) last7++;
    if (!dt.isBefore(d30)) last30++;

    final colorKey = n.color.trim().replaceAll('#', '').toUpperCase();
    if (colorKey.isNotEmpty) {
      colorCounts[colorKey] = (colorCounts[colorKey] ?? 0) + 1;
    }
    byBook[n.bookId] = (byBook[n.bookId] ?? 0) + 1;
  }

  final topEntries = byBook.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final topBooks = topEntries
      .where((e) => bookById.containsKey(e.key))
      .take(3)
      .map(
        (e) => TopAnnotatedBook(
          bookTitle: bookById[e.key]!.title,
          noteCount: e.value,
        ),
      )
      .toList(growable: false);

  return NotesActivitySummary(
    totalCount: notes.length,
    last7DaysCount: last7,
    last30DaysCount: last30,
    colorCounts: colorCounts,
    topBooks: topBooks,
  );
}

// ---------------------------------------------------------------------------
// 11. Spaced Flashback (Notes from ~1 week / ~1 month / ~1 year ago)
// ---------------------------------------------------------------------------

enum FlashbackBucket { week, month, year, archive }

class SpacedFlashbackItem {
  const SpacedFlashbackItem({
    required this.note,
    required this.bookTitle,
    required this.bucket,
    required this.daysAgo,
  });

  final BookNote note;
  final String bookTitle;
  final FlashbackBucket bucket;
  final int daysAgo;
}

List<SpacedFlashbackItem> computeSpacedFlashbacks({
  required List<BookNote> notes,
  required List<Book> books,
  DateTime? today,
}) {
  if (notes.isEmpty) return const [];
  final now = _dateOnly(today ?? DateTime.now());
  final bookById = {for (final b in books) b.id: b};

  final meaningful = notes
      .where((n) => n.content.trim().isNotEmpty)
      .toList(growable: false);
  if (meaningful.isEmpty) return const [];

  final usedIds = <int?>{};
  final picked = <SpacedFlashbackItem>[];

  SpacedFlashbackItem? pickClosest({
    required int targetDays,
    required int toleranceDays,
    required FlashbackBucket bucket,
  }) {
    BookNote? best;
    var bestDiff = 1 << 30;
    var bestDaysAgo = 0;

    for (final n in meaningful) {
      if (n.id != null && usedIds.contains(n.id)) continue;
      final daysAgo = now.difference(_dateOnly(n.createTime ?? n.updateTime)).inDays;
      final diff = (daysAgo - targetDays).abs();
      if (diff <= toleranceDays && diff < bestDiff) {
        bestDiff = diff;
        best = n;
        bestDaysAgo = daysAgo;
      }
    }
    if (best == null) return null;
    usedIds.add(best.id);
    return SpacedFlashbackItem(
      note: best,
      bookTitle: bookById[best.bookId]?.title ?? '',
      bucket: bucket,
      daysAgo: bestDaysAgo,
    );
  }

  final yearItem = pickClosest(
    targetDays: 365,
    toleranceDays: 45,
    bucket: FlashbackBucket.year,
  );
  if (yearItem != null) picked.add(yearItem);

  final monthItem = pickClosest(
    targetDays: 30,
    toleranceDays: 10,
    bucket: FlashbackBucket.month,
  );
  if (monthItem != null) picked.add(monthItem);

  final weekItem = pickClosest(
    targetDays: 7,
    toleranceDays: 3,
    bucket: FlashbackBucket.week,
  );
  if (weekItem != null) picked.add(weekItem);

  // Fallback: if none matched exact windows, pick up to 2 older notes
  if (picked.isEmpty) {
    final sortedOldest = List<BookNote>.from(meaningful)
      ..sort((a, b) => (a.createTime ?? a.updateTime)
          .compareTo(b.createTime ?? b.updateTime));
    for (final n in sortedOldest.take(2)) {
      final daysAgo = max(
        0,
        now.difference(_dateOnly(n.createTime ?? n.updateTime)).inDays,
      );
      picked.add(
        SpacedFlashbackItem(
          note: n,
          bookTitle: bookById[n.bookId]?.title ?? '',
          bucket: FlashbackBucket.archive,
          daysAgo: daysAgo,
        ),
      );
    }
  }

  return picked;
}

// ---------------------------------------------------------------------------
// 12. Annual Book Challenge
// ---------------------------------------------------------------------------

class AnnualChallengeSummary {
  const AnnualChallengeSummary({
    required this.year,
    required this.goalBooks,
    required this.completedBooks,
    required this.expectedByNow,
    required this.paceDelta,
    required this.progress,
  });

  final int year;
  final int goalBooks;
  final int completedBooks;
  final int expectedByNow;

  /// Positive = ahead of schedule, negative = behind schedule.
  final int paceDelta;
  final double progress;
}

AnnualChallengeSummary computeAnnualChallenge({
  required List<Book> books,
  required int goalBooks,
  DateTime? today,
}) {
  final now = _dateOnly(today ?? DateTime.now());
  final safeGoal = goalBooks < 1 ? 1 : goalBooks;
  final yearStart = DateTime(now.year, 1, 1);
  final yearEnd = DateTime(now.year, 12, 31);
  final totalDays = yearEnd.difference(yearStart).inDays + 1;
  final elapsedDays = now.difference(yearStart).inDays + 1;

  final completed = books
      .where((b) =>
          !b.isDeleted &&
          b.readingPercentage >= 0.99 &&
          b.updateTime.year == now.year)
      .length;

  final expected = (safeGoal * (elapsedDays / totalDays)).round();
  return AnnualChallengeSummary(
    year: now.year,
    goalBooks: safeGoal,
    completedBooks: completed,
    expectedByNow: expected,
    paceDelta: completed - expected,
    progress: completed / safeGoal,
  );
}

// ---------------------------------------------------------------------------
// 13. Local Milestones / Achievements
// ---------------------------------------------------------------------------

class ReadingMilestone {
  const ReadingMilestone({
    required this.id,
    required this.titleEs,
    required this.titleEn,
    required this.currentValue,
    required this.targetValue,
    required this.unlocked,
  });

  final String id;
  final String titleEs;
  final String titleEn;
  final int currentValue;
  final int targetValue;
  final bool unlocked;

  double get progress =>
      targetValue <= 0 ? 1.0 : (currentValue / targetValue).clamp(0.0, 1.0);
}

class MilestonesSummary {
  const MilestonesSummary({
    required this.milestones,
    required this.unlockedCount,
  });

  final List<ReadingMilestone> milestones;
  final int unlockedCount;

  int get totalCount => milestones.length;
}

MilestonesSummary computeMilestones({
  required List<ReadingTime> records,
  required ReadingRecordsSummary recordsSummary,
  required int notesCount,
  int totalRereads = 0,
}) {
  final totalHours =
      records.fold<int>(0, (sum, r) => sum + max(0, r.readingTime)) ~/ 3600;
  final longestStreak = recordsSummary.longestStreak;
  final finishedBooks = recordsSummary.completedBooksCount;
  final bestDayMinutes = recordsSummary.bestDaySeconds ~/ 60;

  ReadingMilestone make(
    String id,
    String es,
    String en,
    int current,
    int target,
  ) {
    return ReadingMilestone(
      id: id,
      titleEs: es,
      titleEn: en,
      currentValue: current,
      targetValue: target,
      unlocked: current >= target,
    );
  }

  final list = <ReadingMilestone>[
    make('hours_10', '10h leídas', '10h read', totalHours, 10),
    make('hours_50', '50h leídas', '50h read', totalHours, 50),
    make('hours_100', '100h leídas', '100h read', totalHours, 100),
    make('hours_500', '500h leídas', '500h read', totalHours, 500),
    make('streak_7', 'Racha de 7 días', '7-day streak', longestStreak, 7),
    make('streak_30', 'Racha de 30 días', '30-day streak', longestStreak, 30),
    make('streak_100', 'Racha de 100 días', '100-day streak', longestStreak, 100),
    make('books_1', '1er libro terminado', '1st book finished', finishedBooks, 1),
    make('books_10', '10 libros terminados', '10 books finished', finishedBooks, 10),
    make('books_25', '25 libros terminados', '25 books finished', finishedBooks, 25),
    make('reread_1', '1ra relectura', '1st reread', totalRereads, 1),
    make('reread_5', '5 relecturas', '5 rereads', totalRereads, 5),
    make('notes_25', '25 notas creadas', '25 notes created', notesCount, 25),
    make('notes_100', '100 notas creadas', '100 notes created', notesCount, 100),
    make('marathon_60', 'Maratón de 1h', '1h day marathon', bestDayMinutes, 60),
    make('marathon_180', 'Maratón de 3h', '3h day marathon', bestDayMinutes, 180),
  ];

  final unlocked = list.where((m) => m.unlocked).length;
  return MilestonesSummary(milestones: list, unlockedCount: unlocked);
}

// ---------------------------------------------------------------------------
// 14. Reread Statistics (Global & Per-Book Ranking)
// ---------------------------------------------------------------------------

class TopRereadBook {
  const TopRereadBook({
    required this.book,
    required this.rereadCount,
    required this.lastRereadDate,
  });

  final Book book;
  final int rereadCount;
  final DateTime lastRereadDate;
}

class RereadStatsSummary {
  const RereadStatsSummary({
    required this.totalRereads,
    required this.rereadBooksCount,
    required this.rereadsThisYear,
    required this.rereadRatePercent,
    required this.topBooks,
    required this.rereadsByYear,
  });

  final int totalRereads;
  final int rereadBooksCount;
  final int rereadsThisYear;
  final double rereadRatePercent;
  final List<TopRereadBook> topBooks;
  final Map<int, int> rereadsByYear;
}

RereadStatsSummary computeRereadStats({
  required List<Book> books,
  required Map<int, List<DateTime>> rereadHistory,
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  final activeBooks = books.where((b) => !b.isDeleted).toList();
  final bookById = {for (final b in activeBooks) b.id: b};

  var totalRereads = 0;
  var rereadsThisYear = 0;
  final byYear = <int, int>{};
  final top = <TopRereadBook>[];

  for (final entry in rereadHistory.entries) {
    final book = bookById[entry.key];
    if (book == null || entry.value.isEmpty) continue;
    final dates = List<DateTime>.from(entry.value)..sort();
    totalRereads += dates.length;
    for (final dt in dates) {
      byYear[dt.year] = (byYear[dt.year] ?? 0) + 1;
      if (dt.year == now.year) rereadsThisYear++;
    }
    top.add(
      TopRereadBook(
        book: book,
        rereadCount: dates.length,
        lastRereadDate: dates.last,
      ),
    );
  }

  top.sort((a, b) {
    final byCount = b.rereadCount.compareTo(a.rereadCount);
    if (byCount != 0) return byCount;
    return b.lastRereadDate.compareTo(a.lastRereadDate);
  });

  final rate =
      activeBooks.isEmpty ? 0.0 : (top.length / activeBooks.length) * 100.0;

  return RereadStatsSummary(
    totalRereads: totalRereads,
    rereadBooksCount: top.length,
    rereadsThisYear: rereadsThisYear,
    rereadRatePercent: rate,
    topBooks: top.take(5).toList(growable: false),
    rereadsByYear: byYear,
  );
}
