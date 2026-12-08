import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/service/convert_to_epub/md/convert_from_md.dart';
import 'package:anx_reader/service/convert_to_epub/md/md_image_resolver.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

// Minimal valid 1x1 PNG (67 bytes)
final List<int> _kPng1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

// Minimal JPEG magic bytes
final List<int> _kJpegStub = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46];

void main() {
  group('Markdown image syntax & EPUB embedding', () {
    test('markdownToXhtml parses Obsidian ![[...]], titles, and angle-bracket paths', () {
      const md = '''
![[diagram.png]]
![[folder/photo.jpg|300]]
![[chart.png|Quarterly Chart]]
![Space Pic](<my folder/pic 1.png>)
![Titled](pic.png "My Title")
''';
      final xhtml = markdownToXhtml(md);
      expect(xhtml, contains('<img alt="diagram" src="diagram.png"/>'));
      expect(xhtml, contains('<img alt="photo" src="folder/photo.jpg"/>'));
      expect(xhtml, contains('<img alt="Quarterly Chart" src="chart.png"/>'));
      expect(xhtml, contains('<img alt="Space Pic" src="my folder/pic 1.png"/>'));
      expect(xhtml, contains('<img alt="Titled" src="pic.png"/>'));
    });

    test('convertFromMd embeds local, Obsidian attachment, Base64, and remote HTTP images into EPUB', () async {
      final tempRoot = await Directory.systemTemp.createTemp('anx_md_img_test_');
      final outDir = Directory(p.join(tempRoot.path, 'out'))..createSync();
      final attachDir = Directory(p.join(tempRoot.path, 'attachments'))..createSync();

      // Write local images
      File(p.join(tempRoot.path, 'local pic.png')).writeAsBytesSync(_kPng1x1);
      File(p.join(attachDir.path, 'obsidian_shot.jpg')).writeAsBytesSync(_kJpegStub);

      // Local HTTP server for remote image download test
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) {
        req.response.headers.contentType = ContentType('image', 'png');
        req.response.add(_kPng1x1);
        req.response.close();
      });

      try {
        final remoteUrl = 'http://127.0.0.1:${server.port}/remote.png';
        final dataUri = 'data:image/png;base64,${base64Encode(_kPng1x1)}';

        final mdFile = File(p.join(tempRoot.path, 'notes.md'));
        mdFile.writeAsStringSync('''
---
title: Image Test Book
author: Tester
---

# Chapter 1

![Local](<local pic.png>)

![Local Dup](local%20pic.png)

![[obsidian_shot.jpg|Obsidian Caption]]

![Inline Base64]($dataUri)

![Remote Pic]($remoteUrl)
''');

        final epubFile = await convertFromMd(mdFile, outputDir: outDir);
        expect(epubFile.existsSync(), isTrue);

        final archive = ZipDecoder().decodeBytes(epubFile.readAsBytesSync());
        final fileMap = {for (final f in archive.files) f.name: f};

        // 4 unique images (local pic deduplicated across <local pic.png> and local%20pic.png?
        // Note: rawSrc differs so 4 or 5 assets, all packaged in OEBPS/images/)
        final imageEntries = fileMap.keys
            .where((k) => k.startsWith('OEBPS/images/'))
            .toList();
        expect(imageEntries.length, greaterThanOrEqualTo(4));
        expect(imageEntries.any((k) => k.endsWith('.png')), isTrue);
        expect(imageEntries.any((k) => k.endsWith('.jpg')), isTrue);

        final opf = utf8.decode(fileMap['OEBPS/content.opf']!.content as List<int>);
        expect(opf, contains('media-type="image/png"'));
        expect(opf, contains('media-type="image/jpeg"'));

        final xhtml = utf8.decode(fileMap['OEBPS/xhtml/0.xhtml']!.content as List<int>);
        expect(xhtml, contains('src="../images/img_0.png"'));
        expect(xhtml, isNot(contains(remoteUrl)));
        expect(xhtml, isNot(contains('data:image/png;base64')));
      } finally {
        await server.close(force: true);
        if (tempRoot.existsSync()) {
          tempRoot.deleteSync(recursive: true);
        }
      }
    });

    test('registerMarkdownSourceDir allows resolving local images from copied temp .md', () async {
      final sourceDir = await Directory.systemTemp.createTemp('anx_md_src_');
      final tempDir = await Directory.systemTemp.createTemp('anx_md_tmp_');
      final outDir = Directory(p.join(tempDir.path, 'out'))..createSync();
      try {
        File(p.join(sourceDir.path, 'cover_diagram.png')).writeAsBytesSync(_kPng1x1);
        final copiedMd = File(p.join(tempDir.path, 'copied.md'));
        copiedMd.writeAsStringSync('# Doc\n\n![Diagram](cover_diagram.png)\n');
        registerMarkdownSourceDir(copiedMd.path, sourceDir.path);

        final epubFile = await convertFromMd(copiedMd, outputDir: outDir);
        final archive = ZipDecoder().decodeBytes(epubFile.readAsBytesSync());
        final names = archive.files.map((f) => f.name).toList();
        expect(names, contains('OEBPS/images/img_0.png'));
      } finally {
        if (sourceDir.existsSync()) sourceDir.deleteSync(recursive: true);
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      }
    });
  });
}
