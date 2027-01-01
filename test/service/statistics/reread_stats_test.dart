import 'dart:convert';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/service/statistics/extended_insights_calculator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Book _book(int id, String title) => Book(
      id: id,
      title: title,
      coverPath: '',
      filePath: 'file/$id.epub',
      lastReadPosition: '',
      readingPercentage: 1.0,
      author: 'Author',
      isDeleted: false,
      rating: 5.0,
      createTime: DateTime(2025, 1, 1),
      updateTime: DateTime(2026, 6, 1),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  test('PrefsRereads records, sorts, removes, and clears book rereads', () {
    expect(Prefs().getBookRereadCount(10), 0);

    Prefs().recordBookReread(10, at: DateTime(2026, 5, 1));
    Prefs().recordBookReread(10, at: DateTime(2025, 11, 10));

    final dates = Prefs().getBookRereads(10);
    expect(dates.length, 2);
    expect(dates.first.year, 2025);
    expect(dates.last.year, 2026);

    Prefs().removeBookRereadAt(10, 0);
    expect(Prefs().getBookRereadCount(10), 1);
    expect(Prefs().getBookRereads(10).first.year, 2026);

    Prefs().clearBookRereads(10);
    expect(Prefs().getBookRereadCount(10), 0);
  });

  test('PrefsRereads strips Bunker book rereads on sync export and preserves on import',
      () async {
    Prefs().bunkerLocalOnly = true;
    Prefs().addBooksToSafe([99]);
    Prefs().recordBookReread(1, at: DateTime(2026, 1, 10));
    Prefs().recordBookReread(99, at: DateTime(2026, 2, 20));

    final exported = await Prefs().buildPrefsBackupMapForSync();
    final raw = (exported['bookRereadHistory'] as Map)['value'] as String;
    final decoded = jsonDecode(raw) as Map<String, dynamic>;

    expect(decoded.containsKey('1'), isTrue);
    expect(decoded.containsKey('99'), isFalse);

    // Simulate remote sync backup that only has book 2
    final remoteBackup = {
      'bookRereadHistory': {
        'type': 'string',
        'value': jsonEncode({
          '2': [DateTime(2026, 3, 15).toIso8601String()],
        }),
      },
    };
    await Prefs().applyPrefsBackupMapForSync(remoteBackup);

    expect(Prefs().getBookRereadCount(2), 1);
    // Local Bunker book 99 reread must still be preserved!
    expect(Prefs().getBookRereadCount(99), 1);
  });

  test('computeRereadStats aggregates total, yearly counts, and ranking', () {
    final books = [_book(1, 'Dune'), _book(2, 'LOTR'), _book(3, 'Other')];
    final history = <int, List<DateTime>>{
      1: [DateTime(2025, 4, 1), DateTime(2026, 3, 10)],
      2: [DateTime(2026, 1, 5)],
      999: [DateTime(2026, 2, 1)], // ignored (not in scoped books)
    };

    final summary = computeRereadStats(
      books: books,
      rereadHistory: history,
      today: DateTime(2026, 6, 15),
    );

    expect(summary.totalRereads, 3);
    expect(summary.rereadBooksCount, 2);
    expect(summary.rereadsThisYear, 2);
    expect(summary.rereadRatePercent, closeTo(66.6, 0.2));
    expect(summary.topBooks.first.book.id, 1);
    expect(summary.topBooks.first.rereadCount, 2);
    expect(summary.rereadsByYear[2025], 1);
    expect(summary.rereadsByYear[2026], 2);
  });
}
