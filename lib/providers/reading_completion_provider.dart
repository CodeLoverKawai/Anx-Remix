import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/models/book.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reading_completion_provider.g.dart';

@riverpod
class ReadingCompletion extends _$ReadingCompletion {
  @override
  Future<List<Book>> build() async {
    return _fetch();
  }

  Future<List<Book>> _fetch() async {
    final safeIds = Prefs().safeBookIds;
    final books = (await bookDao.selectNotDeleteBooks())
        .where((b) => BunkerScope.isActive
            ? safeIds.contains(b.id)
            : !safeIds.contains(b.id))
        .toList();
    final filtered = books
        .where(
          (book) =>
              book.readingPercentage >= 0.6 && book.readingPercentage < 0.93,
        )
        .toList();
    filtered.sort(
      (a, b) => b.readingPercentage.compareTo(a.readingPercentage),
    );
    return filtered.take(5).toList();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = AsyncValue.data(await _fetch());
  }
}
