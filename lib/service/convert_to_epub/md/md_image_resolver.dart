import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anx_reader/service/convert_to_epub/create_epub.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

/// Tracks the original source directory for Markdown files copied to a temp
/// folder before import (e.g. via desktop file picker or drag-and-drop) so
/// relative local images can still be resolved and embedded into the EPUB.
final Map<String, String> _mdSourceDirByTempPath = {};

void registerMarkdownSourceDir(String tempFilePath, String sourceDirPath) {
  _mdSourceDirByTempPath[tempFilePath] = sourceDirPath;
}

String? consumeMarkdownSourceDir(String tempFilePath) {
  return _mdSourceDirByTempPath.remove(tempFilePath);
}

class MarkdownImageResolver {
  MarkdownImageResolver({
    required this.searchDirs,
    Dio? dio,
  }) : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              responseType: ResponseType.bytes,
              followRedirects: true,
            ));

  final List<String> searchDirs;
  final Dio _dio;

  final List<EpubImageAsset> _assets = [];
  final Map<String, String> _hrefByKey = {};

  List<EpubImageAsset> get assets => List.unmodifiable(_assets);

  static const _commonAttachmentDirs = [
    '',
    'images',
    'img',
    'assets',
    'attachments',
    'media',
    'figures',
  ];

  static final RegExp _imgSrcAttrRegex = RegExp(
    r'(<img\b[^>]*?\bsrc=")([^"]+)(")',
    caseSensitive: false,
  );

  /// Scans rendered XHTML for `<img src="..."/>` tags, embeds resolvable images
  /// (Base64 data URIs, local files, and remote http/https URLs) as EPUB image
  /// assets, and rewrites their `src` attributes to `../images/img_N.<ext>`.
  Future<String> resolveXhtmlImages(String xhtml) async {
    final matches = _imgSrcAttrRegex.allMatches(xhtml).toList();
    if (matches.isEmpty) return xhtml;

    final buffer = StringBuffer();
    int lastEnd = 0;

    for (final match in matches) {
      buffer.write(xhtml.substring(lastEnd, match.start));
      final prefix = match.group(1)!;
      final rawSrc = _unescapeXmlAttr(match.group(2)!).trim();
      final suffix = match.group(3)!;

      final resolvedHref = await _resolveAndEmbed(rawSrc);
      if (resolvedHref != null) {
        buffer.write('$prefix../$resolvedHref$suffix');
      } else {
        buffer.write(match.group(0)!);
      }
      lastEnd = match.end;
    }

    buffer.write(xhtml.substring(lastEnd));
    return buffer.toString();
  }

  Future<String?> _resolveAndEmbed(String rawSrc) async {
    if (rawSrc.isEmpty) return null;
    if (rawSrc.startsWith('../images/')) {
      return rawSrc.substring(3);
    }

    final existing = _hrefByKey[rawSrc];
    if (existing != null) return existing;

    // 1. Base64 data URI: data:image/png;base64,...
    if (rawSrc.startsWith('data:image/')) {
      final parsed = _parseDataUri(rawSrc);
      if (parsed == null) return null;
      return _registerAsset(rawSrc, parsed.$1, parsed.$2);
    }

    // 2. Remote URL: http:// or https://
    if (rawSrc.startsWith('http://') || rawSrc.startsWith('https://')) {
      final downloaded = await _downloadRemoteImage(rawSrc);
      if (downloaded == null) return null;
      return _registerAsset(rawSrc, downloaded.$1, downloaded.$2);
    }

    // 3. Local file (relative, file://, or absolute)
    final local = _readLocalImage(rawSrc);
    if (local == null) return null;
    return _registerAsset(rawSrc, local.$1, local.$2);
  }

  String _registerAsset(String key, Uint8List bytes, String mediaType) {
    final index = _assets.length;
    final ext = _extensionForMediaType(mediaType);
    final id = 'img_$index';
    final href = 'images/$id.$ext';
    _assets.add(EpubImageAsset(
      id: id,
      href: href,
      mediaType: mediaType,
      bytes: bytes,
    ));
    _hrefByKey[key] = href;
    return href;
  }

  (Uint8List, String)? _parseDataUri(String dataUri) {
    final commaIdx = dataUri.indexOf(',');
    if (commaIdx < 0) return null;
    final header = dataUri.substring(5, commaIdx).toLowerCase();
    final payload = dataUri.substring(commaIdx + 1).replaceAll(RegExp(r'\s+'), '');
    if (!header.contains(';base64')) return null;

    final mime = header.split(';').first.trim();
    try {
      final bytes = Uint8List.fromList(base64Decode(payload));
      if (bytes.isEmpty) return null;
      final mediaType =
          mime.startsWith('image/') ? mime : detectImageMediaType(bytes, null);
      return (bytes, mediaType);
    } catch (e) {
      AnxLog.warning('MarkdownImageResolver: invalid base64 image: $e');
      return null;
    }
  }

  Future<(Uint8List, String)?> _downloadRemoteImage(String url) async {
    try {
      final response = await _dio.get<List<int>>(url);
      final data = response.data;
      if (data == null || data.isEmpty) return null;
      final bytes = Uint8List.fromList(data);
      final contentType =
          response.headers.value('content-type')?.split(';').first.trim().toLowerCase();
      final mediaType = (contentType != null && contentType.startsWith('image/'))
          ? contentType
          : detectImageMediaType(bytes, url);
      return (bytes, mediaType);
    } catch (e) {
      AnxLog.warning('MarkdownImageResolver: failed to fetch $url: $e');
      return null;
    }
  }

  (Uint8List, String)? _readLocalImage(String rawSrc) {
    String clean = rawSrc;
    // Strip optional query/fragment
    final qIdx = clean.indexOf('?');
    if (qIdx >= 0) clean = clean.substring(0, qIdx);
    final hIdx = clean.indexOf('#');
    if (hIdx >= 0) clean = clean.substring(0, hIdx);

    if (clean.startsWith('file://')) {
      try {
        clean = Uri.parse(clean).toFilePath();
      } catch (_) {
        clean = clean.substring(7);
      }
    } else {
      try {
        clean = Uri.decodeFull(clean);
      } catch (_) {}
      // Normalize Windows-style path separators from exported Markdown/ZIPs
      clean = clean.replaceAll('\\', '/');
    }

    final candidates = <String>[];
    if (p.isAbsolute(clean)) {
      candidates.add(clean);
      // Fallback for web-clipped Markdown that uses leading '/' relative to root
      final stripped = clean.replaceFirst(RegExp(r'^/+'), '');
      if (stripped.isNotEmpty) {
        for (final dir in searchDirs) {
          if (dir.isEmpty) continue;
          for (final sub in _commonAttachmentDirs) {
            candidates.add(
              sub.isEmpty ? p.join(dir, stripped) : p.join(dir, sub, stripped),
            );
          }
        }
      }
    } else {
      for (final dir in searchDirs) {
        if (dir.isEmpty) continue;
        for (final sub in _commonAttachmentDirs) {
          candidates.add(sub.isEmpty ? p.join(dir, clean) : p.join(dir, sub, clean));
        }
      }
    }

    for (final candidate in candidates) {
      final file = File(candidate);
      if (file.existsSync()) {
        try {
          final bytes = file.readAsBytesSync();
          if (bytes.isEmpty) continue;
          final mediaType = detectImageMediaType(bytes, candidate);
          return (bytes, mediaType);
        } catch (e) {
          AnxLog.warning('MarkdownImageResolver: failed to read $candidate: $e');
        }
      }
    }
    return null;
  }

  static String _unescapeXmlAttr(String value) {
    return value
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
  }

  static String detectImageMediaType(Uint8List bytes, String? pathOrUrl) {
    // Magic bytes first
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46) {
      return 'image/gif';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }

    // Check SVG text header
    final headLen = bytes.length < 256 ? bytes.length : 256;
    final head = utf8.decode(bytes.sublist(0, headLen), allowMalformed: true);
    if (head.contains('<svg')) {
      return 'image/svg+xml';
    }

    // Fallback to file extension
    if (pathOrUrl != null) {
      final lower = pathOrUrl.toLowerCase().split('?').first.split('#').first;
      if (lower.endsWith('.png')) return 'image/png';
      if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
      if (lower.endsWith('.gif')) return 'image/gif';
      if (lower.endsWith('.webp')) return 'image/webp';
      if (lower.endsWith('.svg')) return 'image/svg+xml';
      if (lower.endsWith('.avif')) return 'image/avif';
      if (lower.endsWith('.bmp')) return 'image/bmp';
    }

    return 'image/png';
  }

  static String _extensionForMediaType(String mediaType) {
    switch (mediaType) {
      case 'image/jpeg':
        return 'jpg';
      case 'image/gif':
        return 'gif';
      case 'image/webp':
        return 'webp';
      case 'image/svg+xml':
        return 'svg';
      case 'image/avif':
        return 'avif';
      case 'image/bmp':
        return 'bmp';
      case 'image/png':
      default:
        return 'png';
    }
  }
}
