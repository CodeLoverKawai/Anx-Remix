import 'dart:io';

import 'package:anx_reader/service/convert_to_epub/md/convert_from_md.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

const _genericMdStems = {
  'index',
  'readme',
  'document',
  'article',
  'page',
  'main',
};

/// Extracts a `.zip` archive containing a Markdown (`.md` / `.markdown`) file
/// and its linked/associated images, then converts it into an EPUB with all
/// images embedded inside `OEBPS/images/`.
Future<File> convertFromMdZip(
  File zipFile, {
  Directory? outputDir,
}) async {
  AnxLog.info('Convert: Reading Markdown ZIP archive: ${zipFile.path}');

  final bytes = await zipFile.readAsBytes();
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (e) {
    throw Exception(
      'Failed to decode ZIP archive "${p.basename(zipFile.path)}": $e',
    );
  }

  final extractDir = await Directory.systemTemp.createTemp('anx_md_zip_');
  final canonicalRoot = p.normalize(extractDir.path);

  try {
    final mdFiles = <File>[];
    final extractedDirs = <String>{canonicalRoot};

    for (final entry in archive.files) {
      if (!entry.isFile) continue;

      final rawName = entry.name.replaceAll('\\', '/');
      if (_shouldSkipEntry(rawName)) continue;

      final normalizedPosix = p.posix.normalize(rawName);
      if (normalizedPosix.isEmpty ||
          normalizedPosix == '.' ||
          normalizedPosix == '..' ||
          normalizedPosix.startsWith('/') ||
          normalizedPosix.startsWith('../')) {
        AnxLog.warning(
          'Convert: Skipping unsafe ZIP entry path: ${entry.name}',
        );
        continue;
      }

      final segments = normalizedPosix.split('/');
      final targetPath = p.normalize(p.joinAll([canonicalRoot, ...segments]));
      if (!p.isWithin(canonicalRoot, targetPath)) {
        AnxLog.warning(
          'Convert: Skipping ZIP entry outside extraction root: ${entry.name}',
        );
        continue;
      }

      final outFile = File(targetPath);
      outFile.parent.createSync(recursive: true);
      final content = entry.content as List<int>;
      outFile.writeAsBytesSync(content, flush: true);

      // Track parent directories for image lookup
      String currentDir = p.normalize(outFile.parent.path);
      while (currentDir.length >= canonicalRoot.length &&
          (currentDir == canonicalRoot ||
              p.isWithin(canonicalRoot, currentDir))) {
        extractedDirs.add(currentDir);
        final parentDir = p.dirname(currentDir);
        if (parentDir == currentDir) break;
        currentDir = parentDir;
      }

      final ext = p.extension(targetPath).toLowerCase();
      if (ext == '.md' || ext == '.markdown') {
        mdFiles.add(outFile);
      }
    }

    if (mdFiles.isEmpty) {
      throw Exception(
        'No Markdown (.md or .markdown) file found inside ZIP archive: '
        '${p.basename(zipFile.path)}',
      );
    }

    final zipStem = p.basenameWithoutExtension(zipFile.path);
    final primaryMd = _selectPrimaryMarkdownFile(
      mdFiles,
      canonicalRoot,
      zipStem,
    );

    final mdStemLower = p.basenameWithoutExtension(primaryMd.path).toLowerCase();
    final fallbackTitle = _genericMdStems.contains(mdStemLower) ? zipStem : null;

    final primaryDir = p.normalize(primaryMd.parent.path);
    final extraSearchDirs = <String>[
      if (canonicalRoot != primaryDir) canonicalRoot,
      for (final dir in extractedDirs)
        if (dir != primaryDir && dir != canonicalRoot) dir,
    ];

    AnxLog.info(
      'Convert: Selected primary Markdown "${p.relative(primaryMd.path, from: canonicalRoot)}" '
      'from ZIP (${mdFiles.length} md file(s), ${extractedDirs.length} dir(s))',
    );

    return await convertFromMd(
      primaryMd,
      sourceDir: primaryDir,
      extraSearchDirs: extraSearchDirs,
      fallbackTitle: fallbackTitle,
      outputDir: outputDir,
    );
  } finally {
    if (extractDir.existsSync()) {
      try {
        extractDir.deleteSync(recursive: true);
      } catch (e) {
        AnxLog.warning(
          'Convert: Failed to clean up temp ZIP directory ${extractDir.path}: $e',
        );
      }
    }
  }
}

bool _shouldSkipEntry(String posixPath) {
  final segments = posixPath.split('/');
  for (final seg in segments) {
    if (seg == '__MACOSX') return true;
  }
  final base = segments.isNotEmpty ? segments.last : posixPath;
  if (base.isEmpty || base == '.DS_Store' || base.startsWith('._')) {
    return true;
  }
  return false;
}

File _selectPrimaryMarkdownFile(
  List<File> mdFiles,
  String rootDir,
  String zipStem,
) {
  if (mdFiles.length == 1) return mdFiles.first;

  int depthOf(File f) {
    final rel = p.relative(f.path, from: rootDir);
    return p.split(rel).length;
  }

  int minDepth = mdFiles.map(depthOf).reduce((a, b) => a < b ? a : b);
  final shallowest = mdFiles.where((f) => depthOf(f) == minDepth).toList();
  if (shallowest.length == 1) return shallowest.first;

  final zipStemLower = zipStem.toLowerCase();
  for (final f in shallowest) {
    if (p.basenameWithoutExtension(f.path).toLowerCase() == zipStemLower) {
      return f;
    }
  }

  for (final preferred in const ['index', 'readme']) {
    for (final f in shallowest) {
      if (p.basenameWithoutExtension(f.path).toLowerCase() == preferred) {
        return f;
      }
    }
  }

  shallowest.sort((a, b) {
    final sizeCmp = b.lengthSync().compareTo(a.lengthSync());
    if (sizeCmp != 0) return sizeCmp;
    return a.path.compareTo(b.path);
  });
  return shallowest.first;
}
