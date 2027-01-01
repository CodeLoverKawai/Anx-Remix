part of 'shared_preference_provider.dart';

extension PrefsRereads on Prefs {
  static const String _rereadHistoryKey = 'bookRereadHistory';

  /// Raw JSON string persisted in SharedPreferences (useful for Riverpod select).
  String get bookRereadHistoryRaw => prefs.getString(_rereadHistoryKey) ?? '{}';

  Map<int, List<DateTime>> get allRereadHistory {
    final raw = bookRereadHistoryRaw;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final result = <int, List<DateTime>>{};
      for (final entry in decoded.entries) {
        final bookId = int.tryParse(entry.key.toString());
        if (bookId == null || entry.value is! List) continue;
        final dates = <DateTime>[];
        for (final item in (entry.value as List)) {
          final parsed = DateTime.tryParse(item.toString());
          if (parsed != null) dates.add(parsed);
        }
        if (dates.isNotEmpty) {
          dates.sort();
          result[bookId] = dates;
        }
      }
      return result;
    } catch (_) {
      return const {};
    }
  }

  List<DateTime> getBookRereads(int bookId) {
    return allRereadHistory[bookId] ?? const [];
  }

  int getBookRereadCount(int bookId) => getBookRereads(bookId).length;

  void _saveRereadHistory(Map<int, List<DateTime>> history) {
    final encoded = <String, List<String>>{};
    for (final entry in history.entries) {
      if (entry.value.isEmpty) continue;
      final sorted = List<DateTime>.from(entry.value)..sort();
      encoded[entry.key.toString()] =
          sorted.map((d) => d.toIso8601String()).toList();
    }
    prefs.setString(_rereadHistoryKey, jsonEncode(encoded));
    notifyListeners();
  }

  /// Appends a reread event for [bookId] and returns the new reread count.
  int recordBookReread(int bookId, {DateTime? at}) {
    final history = Map<int, List<DateTime>>.from(
      allRereadHistory.map((k, v) => MapEntry(k, List<DateTime>.from(v))),
    );
    final list = history[bookId] ?? <DateTime>[];
    list.add(at ?? DateTime.now());
    list.sort();
    history[bookId] = list;
    _saveRereadHistory(history);
    return list.length;
  }

  /// Removes the reread entry at [index] (0-based in chronological order).
  void removeBookRereadAt(int bookId, int index) {
    final history = Map<int, List<DateTime>>.from(
      allRereadHistory.map((k, v) => MapEntry(k, List<DateTime>.from(v))),
    );
    final list = history[bookId];
    if (list == null || index < 0 || index >= list.length) return;
    list.removeAt(index);
    if (list.isEmpty) {
      history.remove(bookId);
    } else {
      history[bookId] = list;
    }
    _saveRereadHistory(history);
  }

  /// Clears all reread records for [bookId].
  void clearBookRereads(int bookId) {
    final history = Map<int, List<DateTime>>.from(
      allRereadHistory.map((k, v) => MapEntry(k, List<DateTime>.from(v))),
    );
    if (history.remove(bookId) != null) {
      _saveRereadHistory(history);
    }
  }
}
