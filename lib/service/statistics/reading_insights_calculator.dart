import 'dart:ui';

import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/reading_time.dart';
import 'package:anx_reader/models/tag.dart';

enum ReadingTimeOfDay { night, morning, afternoon, evening }

class DailyGoalSummary {
  const DailyGoalSummary({
    required this.todaySeconds,
    required this.goalMinutes,
    required this.progress,
    required this.isGoalMetToday,
    required this.daysMetLast7,
    required this.last7MetFlags,
  });

  final int todaySeconds;
  final int goalMinutes;
  final double progress;
  final bool isGoalMetToday;
  final int daysMetLast7;
  final List<bool> last7MetFlags;
}

class ReadingRecordsSummary {
  const ReadingRecordsSummary({
    required this.activeDaysCount,
    required this.averageDailySeconds,
    required this.bestDayDate,
    required this.bestDaySeconds,
    required this.currentStreak,
    required this.longestStreak,
    required this.completedBooksCount,
  });

  final int activeDaysCount;
  final int averageDailySeconds;
  final DateTime? bestDayDate;
  final int bestDaySeconds;
  final int currentStreak;
  final int longestStreak;
  final int completedBooksCount;
}

class ReadingHabitsSummary {
  const ReadingHabitsSummary({
    required this.weekdaySeconds,
    required this.peakWeekday,
    required this.timeOfDaySeconds,
    required this.peakTimeOfDay,
    required this.hasHourlyTimestamps,
  });

  /// Seconds grouped by ISO weekday (`1` = Monday .. `7` = Sunday).
  final Map<int, int> weekdaySeconds;
  final int? peakWeekday;
  final Map<ReadingTimeOfDay, int> timeOfDaySeconds;
  final ReadingTimeOfDay? peakTimeOfDay;
  final bool hasHourlyTimestamps;
}

class RankedReadingBucket {
  const RankedReadingBucket({
    required this.label,
    required this.seconds,
    required this.bookCount,
    this.color,
  });

  final String label;
  final int seconds;
  final int bookCount;
  final Color? color;
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

Map<DateTime, int> _groupSecondsByDay(List<ReadingTime> records) {
  final byDay = <DateTime, int>{};
  for (final record in records) {
    if (record.readingTime <= 0) continue;
    final dt = record.startedAt;
    if (dt == null) continue;
    final day = _dateOnly(dt);
    byDay[day] = (byDay[day] ?? 0) + record.readingTime;
  }
  return byDay;
}

DailyGoalSummary computeDailyGoal({
  required List<ReadingTime> records,
  required int goalMinutes,
  DateTime? today,
}) {
  final safeGoalMinutes = goalMinutes < 1 ? 1 : goalMinutes;
  final goalSeconds = safeGoalMinutes * 60;
  final anchor = _dateOnly(today ?? DateTime.now());
  final byDay = _groupSecondsByDay(records);

  final todaySeconds = byDay[anchor] ?? 0;
  final progress = todaySeconds / goalSeconds;

  final flags = <bool>[];
  var daysMet = 0;
  for (var offset = 6; offset >= 0; offset--) {
    final day = anchor.subtract(Duration(days: offset));
    final met = (byDay[day] ?? 0) >= goalSeconds;
    flags.add(met);
    if (met) daysMet++;
  }

  return DailyGoalSummary(
    todaySeconds: todaySeconds,
    goalMinutes: safeGoalMinutes,
    progress: progress,
    isGoalMetToday: todaySeconds >= goalSeconds,
    daysMetLast7: daysMet,
    last7MetFlags: flags,
  );
}

ReadingRecordsSummary computeReadingRecords({
  required List<ReadingTime> records,
  required List<Book> books,
  DateTime? today,
}) {
  final completedBooks =
      books.where((b) => !b.isDeleted && b.readingPercentage >= 0.99).length;
  final byDay = _groupSecondsByDay(records);
  if (byDay.isEmpty) {
    return ReadingRecordsSummary(
      activeDaysCount: 0,
      averageDailySeconds: 0,
      bestDayDate: null,
      bestDaySeconds: 0,
      currentStreak: 0,
      longestStreak: 0,
      completedBooksCount: completedBooks,
    );
  }

  var totalSeconds = 0;
  DateTime? bestDay;
  var bestSeconds = 0;
  for (final entry in byDay.entries) {
    totalSeconds += entry.value;
    if (entry.value > bestSeconds) {
      bestSeconds = entry.value;
      bestDay = entry.key;
    }
  }

  final sortedDays = byDay.keys.toList()..sort();
  var longestStreak = 1;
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

  final anchor = _dateOnly(today ?? DateTime.now());
  var currentStreak = 0;
  DateTime cursor = byDay.containsKey(anchor)
      ? anchor
      : anchor.subtract(const Duration(days: 1));
  while (byDay.containsKey(cursor)) {
    currentStreak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }

  return ReadingRecordsSummary(
    activeDaysCount: byDay.length,
    averageDailySeconds: (totalSeconds / byDay.length).round(),
    bestDayDate: bestDay,
    bestDaySeconds: bestSeconds,
    currentStreak: currentStreak,
    longestStreak: longestStreak,
    completedBooksCount: completedBooks,
  );
}

ReadingHabitsSummary computeReadingHabits(List<ReadingTime> records) {
  final weekdaySeconds = <int, int>{
    for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: 0,
  };
  final timeOfDaySeconds = <ReadingTimeOfDay, int>{
    for (final bucket in ReadingTimeOfDay.values) bucket: 0,
  };
  var hasHourly = false;

  for (final record in records) {
    if (record.readingTime <= 0) continue;
    final dt = record.startedAt;
    if (dt == null) continue;
    weekdaySeconds[dt.weekday] =
        (weekdaySeconds[dt.weekday] ?? 0) + record.readingTime;

    final rawDate = record.date ?? '';
    if (rawDate.length > 10 && rawDate.contains(':')) {
      hasHourly = true;
      final bucket = _timeOfDayForHour(dt.hour);
      timeOfDaySeconds[bucket] =
          (timeOfDaySeconds[bucket] ?? 0) + record.readingTime;
    }
  }

  int? peakWeekday;
  var peakWeekdaySec = 0;
  for (final entry in weekdaySeconds.entries) {
    if (entry.value > peakWeekdaySec) {
      peakWeekdaySec = entry.value;
      peakWeekday = entry.key;
    }
  }

  ReadingTimeOfDay? peakTimeOfDay;
  if (hasHourly) {
    var peakTodSec = 0;
    for (final entry in timeOfDaySeconds.entries) {
      if (entry.value > peakTodSec) {
        peakTodSec = entry.value;
        peakTimeOfDay = entry.key;
      }
    }
  }

  return ReadingHabitsSummary(
    weekdaySeconds: weekdaySeconds,
    peakWeekday: peakWeekday,
    timeOfDaySeconds: timeOfDaySeconds,
    peakTimeOfDay: peakTimeOfDay,
    hasHourlyTimestamps: hasHourly,
  );
}

ReadingTimeOfDay _timeOfDayForHour(int hour) {
  if (hour >= 6 && hour < 12) return ReadingTimeOfDay.morning;
  if (hour >= 12 && hour < 18) return ReadingTimeOfDay.afternoon;
  if (hour >= 18) return ReadingTimeOfDay.evening;
  return ReadingTimeOfDay.night;
}

List<RankedReadingBucket> computeTopAuthors({
  required List<ReadingTime> records,
  required List<Book> books,
  int limit = 5,
}) {
  final bookById = <int, Book>{for (final b in books) b.id: b};
  final secondsByAuthor = <String, int>{};
  final booksByAuthor = <String, Set<int>>{};

  for (final record in records) {
    if (record.readingTime <= 0) continue;
    final book = bookById[record.bookId];
    if (book == null) continue;
    final author = book.author.trim();
    if (author.isEmpty) continue;
    secondsByAuthor[author] =
        (secondsByAuthor[author] ?? 0) + record.readingTime;
    (booksByAuthor[author] ??= <int>{}).add(book.id);
  }

  final ranked = secondsByAuthor.entries
      .map(
        (e) => RankedReadingBucket(
          label: e.key,
          seconds: e.value,
          bookCount: booksByAuthor[e.key]?.length ?? 0,
        ),
      )
      .toList()
    ..sort((a, b) => b.seconds.compareTo(a.seconds));

  return ranked.take(limit).toList(growable: false);
}

List<RankedReadingBucket> computeTopTags({
  required List<ReadingTime> records,
  required List<Tag> tags,
  required Map<int, List<int>> bookIdToTagIds,
  int limit = 5,
}) {
  final tagById = <int, Tag>{for (final t in tags) t.id: t};
  final secondsByTagId = <int, int>{};
  final booksByTagId = <int, Set<int>>{};

  for (final record in records) {
    if (record.readingTime <= 0) continue;
    final tagIds = bookIdToTagIds[record.bookId];
    if (tagIds == null || tagIds.isEmpty) continue;
    for (final tagId in tagIds.toSet()) {
      if (!tagById.containsKey(tagId)) continue;
      secondsByTagId[tagId] = (secondsByTagId[tagId] ?? 0) + record.readingTime;
      (booksByTagId[tagId] ??= <int>{}).add(record.bookId);
    }
  }

  final ranked = secondsByTagId.entries
      .map(
        (e) => RankedReadingBucket(
          label: tagById[e.key]!.name,
          seconds: e.value,
          bookCount: booksByTagId[e.key]?.length ?? 0,
          color: tagById[e.key]!.color,
        ),
      )
      .toList()
    ..sort((a, b) => b.seconds.compareTo(a.seconds));

  return ranked.take(limit).toList(growable: false);
}
