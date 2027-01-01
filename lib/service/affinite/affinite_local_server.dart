import 'dart:io';

import 'package:anx_reader/utils/log/common.dart';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as io;

const String _kAffiniteAssetZip = 'assets/affinite/affinite-mobile.zip';
const String _kAffiniteBundleVersion = '0.31.0-2';
const int _kDefaultAffinitePort = 41960;

class _ExtractArgs {
  final Uint8List zipBytes;
  final String targetDirPath;

  const _ExtractArgs(this.zipBytes, this.targetDirPath);
}

void _extractZipIsolate(_ExtractArgs args) {
  final targetDir = Directory(args.targetDirPath);
  if (targetDir.existsSync()) {
    targetDir.deleteSync(recursive: true);
  }
  targetDir.createSync(recursive: true);

  final archive = ZipDecoder().decodeBytes(args.zipBytes);
  final canonicalRoot = p.canonicalize(targetDir.path);

  for (final file in archive) {
    final normalizedName = file.name.replaceAll('\\', '/');
    if (normalizedName.isEmpty || normalizedName.startsWith('/')) continue;

    final outPath = p.canonicalize(p.join(canonicalRoot, normalizedName));
    // Guard against Zip Slip path traversal
    if (!p.isWithin(canonicalRoot, outPath) && outPath != canonicalRoot) {
      continue;
    }

    if (file.isFile) {
      final outFile = File(outPath);
      outFile.parent.createSync(recursive: true);
      outFile.writeAsBytesSync(file.content as List<int>, flush: false);
    } else {
      Directory(outPath).createSync(recursive: true);
    }
  }
}

/// Serves the embedded AFFiNITe Mobile web bundle over loopback on a fixed port
/// so WebView IndexedDB storage persists 100% offline across launches.
class AffiniteLocalServer {
  static final AffiniteLocalServer _instance = AffiniteLocalServer._internal();

  factory AffiniteLocalServer() => _instance;

  AffiniteLocalServer._internal();

  HttpServer? _server;
  Directory? _webRoot;
  Future<String>? _startingFuture;

  bool get isRunning => _server != null;

  String? get baseUrl =>
      _server != null ? 'http://127.0.0.1:${_server!.port}' : null;

  /// Ensures the embedded bundle is extracted and the local HTTP server is running.
  /// Returns the loopback URL (e.g. `http://127.0.0.1:41960`).
  Future<String> ensureStarted() {
    if (_server != null) {
      return Future.value(baseUrl!);
    }
    return _startingFuture ??= _startInternal().whenComplete(() {
      _startingFuture = null;
    });
  }

  Future<String> _startInternal() async {
    final supportDir = await getApplicationSupportDirectory();
    final webDir = Directory(p.join(supportDir.path, 'affinite_web'));
    final versionFile = File(p.join(webDir.path, '.bundle_version'));
    final indexFile = File(p.join(webDir.path, 'index.html'));

    final needsExtract = !versionFile.existsSync() ||
        !indexFile.existsSync() ||
        versionFile.readAsStringSync().trim() != _kAffiniteBundleVersion;

    if (needsExtract) {
      AnxLog.info('AffiniteLocalServer: Extracting offline bundle...');
      final byteData = await rootBundle.load(_kAffiniteAssetZip);
      final zipBytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      await compute(_extractZipIsolate, _ExtractArgs(zipBytes, webDir.path));
      await versionFile.writeAsString(_kAffiniteBundleVersion);
      AnxLog.info('AffiniteLocalServer: Offline bundle extracted to ${webDir.path}');
    }

    _webRoot = webDir;

    final handler = const shelf.Pipeline().addHandler(_handleRequest);

    try {
      _server = await io.serve(handler, '127.0.0.1', _kDefaultAffinitePort);
    } catch (e) {
      AnxLog.warning(
        'AffiniteLocalServer: Port $_kDefaultAffinitePort busy ($e), falling back to random port',
      );
      _server = await io.serve(handler, '127.0.0.1', 0);
    }

    final url = 'http://127.0.0.1:${_server!.port}';
    AnxLog.info('AffiniteLocalServer: Listening at $url');
    return url;
  }

  Future<void> stop() async {
    if (_server == null) return;
    await _server!.close(force: true);
    _server = null;
    AnxLog.info('AffiniteLocalServer: Stopped');
  }

  shelf.Response _handleRequest(shelf.Request request) {
    final root = _webRoot;
    if (root == null) {
      return shelf.Response.internalServerError(body: 'AFFiNITe bundle not ready');
    }

    String reqPath = Uri.decodeComponent(request.requestedUri.path);
    if (reqPath.isEmpty || reqPath == '/') {
      reqPath = '/index.html';
    }

    final relative = reqPath.startsWith('/') ? reqPath.substring(1) : reqPath;
    final canonicalRoot = p.canonicalize(root.path);
    final candidatePath = p.canonicalize(p.join(canonicalRoot, relative));

    if (!p.isWithin(canonicalRoot, candidatePath) &&
        candidatePath != canonicalRoot) {
      return shelf.Response.forbidden('Forbidden');
    }

    File targetFile = File(candidatePath);
    if (!targetFile.existsSync()) {
      // SPA client-side route fallback (e.g. /workspace/..., /habits, /calendar)
      if (!p.basename(relative).contains('.')) {
        targetFile = File(p.join(canonicalRoot, 'index.html'));
      } else {
        return shelf.Response.notFound('Not found: $reqPath');
      }
    }

    if (!targetFile.existsSync()) {
      return shelf.Response.notFound('index.html missing');
    }

    final ext = p.extension(targetFile.path).toLowerCase();
    final contentType = _mimeTypeForExtension(ext);
    final isHtml = ext == '.html';

    return shelf.Response.ok(
      targetFile.openRead(),
      headers: {
        'Content-Type': contentType,
        'Cache-Control': isHtml
            ? 'no-cache'
            : 'public, max-age=31536000, immutable',
        'Access-Control-Allow-Origin': '*',
      },
    );
  }

  String _mimeTypeForExtension(String ext) {
    switch (ext) {
      case '.html':
        return 'text/html; charset=utf-8';
      case '.js':
      case '.mjs':
        return 'application/javascript; charset=utf-8';
      case '.css':
        return 'text/css; charset=utf-8';
      case '.json':
      case '.webmanifest':
        return 'application/json; charset=utf-8';
      case '.wasm':
        return 'application/wasm';
      case '.svg':
        return 'image/svg+xml';
      case '.png':
        return 'image/png';
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.webp':
        return 'image/webp';
      case '.gif':
        return 'image/gif';
      case '.ico':
        return 'image/x-icon';
      case '.woff':
        return 'font/woff';
      case '.woff2':
        return 'font/woff2';
      case '.ttf':
        return 'font/ttf';
      case '.otf':
        return 'font/otf';
      case '.zip':
        return 'application/zip';
      default:
        return 'application/octet-stream';
    }
  }
}
