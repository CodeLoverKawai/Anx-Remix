import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/service/convert_to_epub/md/convert_from_md_zip.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

// Minimal valid 1x1 PNG (67 bytes)
final List<int> _kPng1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

// Minimal JPEG magic bytes
final List<int> _kJpegStub = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46];

File _createZip(Directory dir, String name, Map<String, List<int>> entries) {
  final archive = Archive();
  entries.forEach((entryName, bytes) {
    archive.addFile(ArchiveFile(entryName, bytes.length, bytes));
  });
  final zipBytes = ZipEncoder().encode(archive)!;
  final file = File(p.join(dir.path, name));
  file.writeAsBytesSync(zipBytes);
  return file;
}

void main() {
  group('convertFromMdZip', () {
    test('extracts Markdown + linked relative/root/subfolder images into EPUB',
        () async {
      final tempRoot = await Directory.systemTemp.createTemp('anx_zip_test_');
      final outDir = Directory(p.join(tempRoot.path, 'out'))..createSync();
      try {
        const md = '''
---
title: Saved Web Article
author: Web Clipper
---

# Intro

![Hero](images/hero.png)

![Leading Slash](/assets/banner.jpg)

![Windows Path](page_files\\diagram.png)

![[loose_shot.jpg|Caption]]
''';

        final zipFile = _createZip(tempRoot, 'saved_article.zip', {
          'article.md': utf8.encode(md),
          'images/hero.png': _kPng1x1,
          'assets/banner.jpg': _kJpegStub,
          'page_files/diagram.png': _kPng1x1,
          'custom_media/loose_shot.jpg': _kJpegStub,
        });

        final epubFile = await convertFromMdZip(zipFile, outputDir: outDir);
        expect(epubFile.existsSync(), isTrue);

        final epubArchive =
            ZipDecoder().decodeBytes(epubFile.readAsBytesSync());
        final fileMap = {for (final f in epubArchive.files) f.name: f};

        final imageEntries = epubArchive.files
            .where((f) => f.isFile && f.name.startsWith('OEBPS/images/'))
            .map((f) => f.name)
            .toList();
        expect(imageEntries.length, 4);

        final xhtml =
            utf8.decode(fileMap['OEBPS/xhtml/0.xhtml']!.content as List<int>);
        expect(xhtml, contains('src="../images/img_0.png"'));
        expect(xhtml, contains('src="../images/img_1.jpg"'));
        expect(xhtml, contains('src="../images/img_2.png"'));
        expect(xhtml, contains('src="../images/img_3.jpg"'));
      } finally {
        if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
      }
    });

    test('handles nested top-level folder, ignores __MACOSX, and falls back to ZIP name for index.md',
        () async {
      final tempRoot = await Directory.systemTemp.createTemp('anx_zip_nested_');
      final outDir = Directory(p.join(tempRoot.path, 'out'))..createSync();
      try {
        const md = 'Plain body without heading.\n\n![Pic](./img/photo.png)\n';
        final zipFile = _createZip(tempRoot, 'My Cool Page.zip', {
          '__MACOSX/._index.md': utf8.encode('garbage'),
          'export_folder/index.md': utf8.encode(md),
          'export_folder/img/photo.png': _kPng1x1,
          'export_folder/sub/notes.md': utf8.encode('# Nested note'),
        });

        final epubFile = await convertFromMdZip(zipFile, outputDir: outDir);
        final epubArchive =
            ZipDecoder().decodeBytes(epubFile.readAsBytesSync());
        final fileMap = {for (final f in epubArchive.files) f.name: f};

        expect(
          epubArchive.files
              .where((f) => f.isFile && f.name.startsWith('OEBPS/images/'))
              .length,
          1,
        );

        final opf =
            utf8.decode(fileMap['OEBPS/content.opf']!.content as List<int>);
        expect(opf, contains('<dc:title>My Cool Page</dc:title>'));
      } finally {
        if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
      }
    });

    test('skips unsafe Zip Slip entries while still converting valid Markdown',
        () async {
      final tempRoot = await Directory.systemTemp.createTemp('anx_zip_slip_');
      final outDir = Directory(p.join(tempRoot.path, 'out'))..createSync();
      try {
        final zipFile = _createZip(tempRoot, 'safe.zip', {
          '../../evil.txt': utf8.encode('pwned'),
          '/etc/shadow_fake': utf8.encode('pwned'),
          'doc.md': utf8.encode('# Safe Doc\n\n![Ok](ok.png)\n'),
          'ok.png': _kPng1x1,
        });

        final epubFile = await convertFromMdZip(zipFile, outputDir: outDir);
        expect(epubFile.existsSync(), isTrue);
        final epubArchive =
            ZipDecoder().decodeBytes(epubFile.readAsBytesSync());
        expect(
          epubArchive.files.any((f) => f.name == 'OEBPS/images/img_0.png'),
          isTrue,
        );
      } finally {
        if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
      }
    });

    test('throws clear error when ZIP has no Markdown file', () async {
      final tempRoot = await Directory.systemTemp.createTemp('anx_zip_empty_');
      final outDir = Directory(p.join(tempRoot.path, 'out'))..createSync();
      try {
        final zipFile = _createZip(tempRoot, 'images_only.zip', {
          'photo.png': _kPng1x1,
        });

        await expectLater(
          convertFromMdZip(zipFile, outputDir: outDir),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('No Markdown'),
            ),
          ),
        );
      } finally {
        if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
      }
    });
  });
}
