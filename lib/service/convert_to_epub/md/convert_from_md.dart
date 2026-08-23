import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/service/convert_to_epub/create_epub.dart';
import 'package:anx_reader/service/convert_to_epub/section.dart';
import 'package:anx_reader/service/convert_to_epub/txt/convert_from_txt.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:path/path.dart' as path;

/// Container for extracted frontmatter and stripped body.
class MarkdownFrontmatterResult {
  final Map<String, String> metadata;
  final String body;

  const MarkdownFrontmatterResult({
    required this.metadata,
    required this.body,
  });
}

String _escapeXml(String value) {
  return value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

/// Extracts YAML frontmatter enclosed between `---` markers at the start of the file.
MarkdownFrontmatterResult extractFrontmatter(String content) {
  final trimmed = content.trimLeft();
  if (!trimmed.startsWith('---')) {
    return MarkdownFrontmatterResult(metadata: {}, body: content);
  }

  // Find the end marker
  final afterFirstMarker = trimmed.substring(3);
  final endMarkerIndex = afterFirstMarker.indexOf(RegExp(r'\n---\s*(\n|$)'));
  if (endMarkerIndex == -1) {
    return MarkdownFrontmatterResult(metadata: {}, body: content);
  }

  final frontmatterContent = afterFirstMarker.substring(0, endMarkerIndex);
  final bodyStartIndex = 3 + endMarkerIndex;
  // Skip past the closing marker line
  final closingLineMatch =
      RegExp(r'\n---\s*(\n|$)').firstMatch(afterFirstMarker.substring(endMarkerIndex));
  final totalHeaderLength =
      (closingLineMatch != null) ? bodyStartIndex + closingLineMatch.end : bodyStartIndex;

  final body = afterFirstMarker.substring(totalHeaderLength - 3);

  final metadata = <String, String>{};
  final lines = LineSplitter.split(frontmatterContent);
  for (final line in lines) {
    final trimmedLine = line.trim();
    if (trimmedLine.isEmpty || trimmedLine.startsWith('#')) continue;

    final colonIndex = trimmedLine.indexOf(':');
    if (colonIndex > 0) {
      final key = trimmedLine.substring(0, colonIndex).trim().toLowerCase();
      var value = trimmedLine.substring(colonIndex + 1).trim();

      // Remove surrounding quotes if present
      if ((value.startsWith('"') && value.endsWith('"')) ||
          (value.startsWith("'") && value.endsWith("'"))) {
        value = value.substring(1, value.length - 1);
      }
      metadata[key] = value;
    }
  }

  return MarkdownFrontmatterResult(metadata: metadata, body: body);
}

/// Splits markdown content into hierarchical sections based on `#`, `##`, etc. headings.
List<Section> buildMarkdownSections(String content, String fallbackTitle) {
  final headingRegex = RegExp(r'^(#{1,6})\s+(.+)$', multiLine: true);
  final matches = headingRegex.allMatches(content).toList();

  if (matches.isEmpty) {
    return [Section(fallbackTitle, content.trim(), 1)];
  }

  final sections = <Section>[];

  // Optional introductory section before first heading
  final firstMatch = matches.first;
  if (firstMatch.start > 0) {
    final intro = content.substring(0, firstMatch.start).trim();
    if (intro.isNotEmpty) {
      sections.add(Section('', intro, 1));
    }
  }

  for (var i = 0; i < matches.length; i++) {
    final match = matches[i];
    final level = match.group(1)!.length;
    final title = match.group(2)!.trim();

    final startPos = match.end;
    final endPos =
        i < matches.length - 1 ? matches[i + 1].start : content.length;

    final body = content.substring(startPos, endPos).trim();
    sections.add(Section(title, body, level));
  }

  return sections;
}

String _renderInline(String text) {
  // First, extract inline code spans to prevent accidental formatting inside code
  final codeSpans = <String>[];
  var processed = text.replaceAllMapped(RegExp(r'`([^`]+)`'), (match) {
    final code = match.group(1)!;
    final token = '@@@INLINECODE${codeSpans.length}@@@';
    codeSpans.add('<code>${_escapeXml(code)}</code>');
    return token;
  });

  // Escape XML in the rest of the text
  processed = _escapeXml(processed);

  // Images: ![alt](url)
  processed = processed.replaceAllMapped(
      RegExp(r'!\[([^\]]*)\]\(([^)]+)\)'),
      (match) => '<img alt="${match.group(1)}" src="${match.group(2)}"/>');

  // Links: [text](url)
  processed = processed.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\(([^)]+)\)'),
      (match) => '<a href="${match.group(2)}">${match.group(1)}</a>');

  // Bold & Italic: ***text*** or ___text___
  processed = processed.replaceAllMapped(
      RegExp(r'(\*\*\*|___)(.+?)\1'),
      (match) => '<strong><em>${match.group(2)}</em></strong>');

  // Bold: **text** or __text__
  processed = processed.replaceAllMapped(
      RegExp(r'(\*\*|__)(.+?)\1'),
      (match) => '<strong>${match.group(2)}</strong>');

  // Italic: *text* or _text_
  processed = processed.replaceAllMapped(
      RegExp(r'(\*|_)(.+?)\1'),
      (match) => '<em>${match.group(2)}</em>');

  // Strikethrough: ~~text~~
  processed = processed.replaceAllMapped(
      RegExp(r'~~(.+?)~~'),
      (match) => '<del>${match.group(1)}</del>');

  // Restore inline code spans
  for (var i = 0; i < codeSpans.length; i++) {
    processed = processed.replaceAll('@@@INLINECODE$i@@@', codeSpans[i]);
  }

  return processed;
}

/// Converts a Markdown string into clean, valid XHTML markup.
String markdownToXhtml(String markdown) {
  if (markdown.trim().isEmpty) return '';

  final lines = LineSplitter.split(markdown).toList();
  final buffer = StringBuffer();

  var i = 0;
  while (i < lines.length) {
    final line = lines[i];
    final trimmed = line.trim();

    // 1. Empty lines
    if (trimmed.isEmpty) {
      i++;
      continue;
    }

    // 2. Fenced Code Blocks (```)
    if (trimmed.startsWith('```')) {
      final codeLines = <String>[];
      i++;
      while (i < lines.length && !lines[i].trim().startsWith('```')) {
        codeLines.add(lines[i]);
        i++;
      }
      if (i < lines.length && lines[i].trim().startsWith('```')) {
        i++; // skip closing ```
      }
      final escapedCode = _escapeXml(codeLines.join('\n'));
      buffer.writeln('<pre><code>$escapedCode</code></pre>');
      continue;
    }

    // 3. Blockquotes (> ...)
    if (trimmed.startsWith('>')) {
      final quoteLines = <String>[];
      while (i < lines.length && lines[i].trim().startsWith('>')) {
        var qLine = lines[i].trim();
        if (qLine.startsWith('> ')) {
          qLine = qLine.substring(2);
        } else if (qLine.startsWith('>')) {
          qLine = qLine.substring(1);
        }
        quoteLines.add(qLine);
        i++;
      }
      final quoteContent = quoteLines.map(_renderInline).join('<br/>');
      buffer.writeln('<blockquote><p>$quoteContent</p></blockquote>');
      continue;
    }

    // 4. Horizontal Rules (---, ***, ___)
    if (RegExp(r'^((\*{3,})|(-{3,})|(_{3,}))$').hasMatch(trimmed)) {
      buffer.writeln('<hr/>');
      i++;
      continue;
    }

    // 5. Tables (| col | col |)
    if (trimmed.startsWith('|') && trimmed.endsWith('|') && i + 1 < lines.length &&
        lines[i + 1].trim().startsWith('|') && lines[i + 1].contains('---')) {
      final headerLine = trimmed;
      final headerCells = headerLine
          .split('|')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .map(_renderInline)
          .toList();

      i += 2; // skip header and delimiter lines

      final bodyRows = <List<String>>[];
      while (i < lines.length && lines[i].trim().startsWith('|') && lines[i].trim().endsWith('|')) {
        final rowCells = lines[i]
            .trim()
            .split('|')
            .map((c) => c.trim())
            .where((c) => c.isNotEmpty)
            .map(_renderInline)
            .toList();
        bodyRows.add(rowCells);
        i++;
      }

      buffer.writeln('<table>');
      buffer.writeln('  <thead>');
      buffer.writeln('    <tr>');
      for (final cell in headerCells) {
        buffer.writeln('      <th>$cell</th>');
      }
      buffer.writeln('    </tr>');
      buffer.writeln('  </thead>');

      if (bodyRows.isNotEmpty) {
        buffer.writeln('  <tbody>');
        for (final row in bodyRows) {
          buffer.writeln('    <tr>');
          for (var c = 0; c < headerCells.length; c++) {
            final cell = c < row.length ? row[c] : '';
            buffer.writeln('      <td>$cell</td>');
          }
          buffer.writeln('    </tr>');
        }
        buffer.writeln('  </tbody>');
      }
      buffer.writeln('</table>');
      continue;
    }

    // 6. Unordered Lists (- , * , + )
    if (RegExp(r'^[-*+]\s+(.+)$').hasMatch(trimmed)) {
      buffer.writeln('<ul>');
      while (i < lines.length && RegExp(r'^[-*+]\s+(.+)$').hasMatch(lines[i].trim())) {
        final match = RegExp(r'^[-*+]\s+(.+)$').firstMatch(lines[i].trim())!;
        buffer.writeln('  <li>${_renderInline(match.group(1)!)}</li>');
        i++;
      }
      buffer.writeln('</ul>');
      continue;
    }

    // 7. Ordered Lists (1. , 2. )
    if (RegExp(r'^\d+\.\s+(.+)$').hasMatch(trimmed)) {
      buffer.writeln('<ol>');
      while (i < lines.length && RegExp(r'^\d+\.\s+(.+)$').hasMatch(lines[i].trim())) {
        final match = RegExp(r'^\d+\.\s+(.+)$').firstMatch(lines[i].trim())!;
        buffer.writeln('  <li>${_renderInline(match.group(1)!)}</li>');
        i++;
      }
      buffer.writeln('</ol>');
      continue;
    }

    // 8. Headings within section body (e.g. h4-h6 or inline headings)
    if (RegExp(r'^(#{1,6})\s+(.+)$').hasMatch(trimmed)) {
      final match = RegExp(r'^(#{1,6})\s+(.+)$').firstMatch(trimmed)!;
      final level = match.group(1)!.length;
      final text = _renderInline(match.group(2)!.trim());
      buffer.writeln('<h$level>$text</h$level>');
      i++;
      continue;
    }

    // 9. Regular Paragraphs
    final paragraphLines = <String>[];
    while (i < lines.length) {
      final currTrimmed = lines[i].trim();
      if (currTrimmed.isEmpty ||
          currTrimmed.startsWith('```') ||
          currTrimmed.startsWith('>') ||
          RegExp(r'^((\*{3,})|(-{3,})|(_{3,}))$').hasMatch(currTrimmed) ||
          (currTrimmed.startsWith('|') && currTrimmed.endsWith('|')) ||
          RegExp(r'^[-*+]\s+').hasMatch(currTrimmed) ||
          RegExp(r'^\d+\.\s+').hasMatch(currTrimmed) ||
          RegExp(r'^#{1,6}\s+').hasMatch(currTrimmed)) {
        break;
      }
      paragraphLines.add(currTrimmed);
      i++;
    }

    if (paragraphLines.isNotEmpty) {
      buffer.writeln('<p>${_renderInline(paragraphLines.join(' '))}</p>');
    }
  }

  return buffer.toString().trimRight();
}

/// Converts a Markdown (.md) file to an EPUB file.
Future<File> convertFromMd(File file) async {
  final filename = path.basenameWithoutExtension(file.path);
  AnxLog.info('Convert: Reading Markdown file: ${file.path}');

  final rawContent = readFileWithEncoding(file);
  final frontmatterResult = extractFrontmatter(rawContent);

  final metaTitle = frontmatterResult.metadata['title'];
  final metaAuthor = frontmatterResult.metadata['author'] ??
      frontmatterResult.metadata['creator'] ??
      'Unknown';

  // If no title in frontmatter, look for first # heading, else fallback to filename
  final firstHeadingMatch =
      RegExp(r'^#\s+(.+)$', multiLine: true).firstMatch(frontmatterResult.body);
  final title = metaTitle ??
      (firstHeadingMatch != null
          ? firstHeadingMatch.group(1)!.trim()
          : filename);
  final author = metaAuthor;

  AnxLog.info('Convert: Markdown title="$title", author="$author"');

  final rawSections = buildMarkdownSections(frontmatterResult.body, title);
  final formattedSections = rawSections.map((section) {
    return Section(
      section.title,
      markdownToXhtml(section.content),
      section.level,
    );
  }).toList();

  AnxLog.info('Convert: Created ${formattedSections.length} sections from Markdown');

  try {
    final epubFile = await createEpub(
      title,
      author,
      formattedSections,
      isHtmlContent: true,
    );
    AnxLog.info('Convert: Markdown EPUB created successfully at ${epubFile.path}');
    return epubFile;
  } catch (e) {
    AnxLog.severe('Convert: Failed to create EPUB from Markdown: $e');
    rethrow;
  }
}
