import 'package:anx_reader/dao/book_note.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

BookNote _makeNote({
  int? id,
  int bookId = 1,
  String content = 'Fear is the mind-killer.',
  String cfi = 'epubcfi(/6/2!/4/2)',
  String chapter = 'Chapter 1',
  String type = 'highlight',
  String color = '66ccff',
  String? readerNote,
}) {
  final now = DateTime.utc(2026, 10, 25);
  return BookNote(
    id: id,
    bookId: bookId,
    content: content,
    cfi: cfi,
    chapter: chapter,
    type: type,
    color: color,
    readerNote: readerNote,
    createTime: now,
    updateTime: now,
  );
}

void main() {
  setUp(() async {
    await openTestDatabase();
  });

  tearDown(() async {
    await closeTestDatabase();
  });

  test('save inserts note and deduplicates updates on same (cfi, bookId)',
      () async {
    final id1 = await bookNoteDao.save(_makeNote(content: 'Initial'));
    expect(id1, greaterThan(0));

    final id2 = await bookNoteDao.save(
      _makeNote(content: 'Updated via same CFI', readerNote: 'My thought'),
    );
    expect(id2, id1);

    final notes = await bookNoteDao.selectBookNotesByBookId(1);
    expect(notes.length, 1);
    expect(notes.first.content, 'Updated via same CFI');
    expect(notes.first.readerNote, 'My thought');
  });

  test('searchBookNotes and deleteBookNoteById work as expected', () async {
    final id1 = await bookNoteDao.save(
      _makeNote(cfi: 'cfi/1', content: 'Spice must flow'),
    );
    await bookNoteDao.save(
      _makeNote(cfi: 'cfi/2', content: 'Another highlight', bookId: 2),
    );

    final hits = await bookNoteDao.searchBookNotes('Spice');
    expect(hits.length, 1);
    expect(hits.first.id, id1);

    final counts = await bookNoteDao.selectNumberOfNotesAndBooks();
    expect(counts['numberOfNotes'], 2);
    expect(counts['numberOfBooks'], 2);

    await bookNoteDao.deleteBookNoteById(id1);
    expect(await bookNoteDao.selectBookNotesByBookId(1), isEmpty);
  });
}
