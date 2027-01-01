import 'dart:async';
import 'dart:io';

import 'package:anx_reader/utils/log/common.dart';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const String _kAffiniteAssetZip = 'assets/affinite/affinite-mobile.zip';
const String _kAffiniteBundleVersion = '0.31.0-2';
const int _kDefaultAffinitePort = 41960;

/// Shared JS bootstrap injected into BOTH index.html (main window) AND
/// every *.worker.js (nbstore.worker.js, workspace-profile.worker.js, etc.).
///
/// Transparently routes external fetch(), XMLHttpRequest (socket.io polling),
/// and WebSocket calls through 127.0.0.1:41960 so they travel over Anx-Remix's
/// embedded Tailscale VPN (Dart HttpClient) with zero CORS failures.
const String _kUniversalProxyJs = r'''
(function(g) {
  if (g.__anxAffiniteProxyInstalled) return;
  g.__anxAffiniteProxyInstalled = true;

  var origin = g.location.origin;
  var wsOrigin = origin.replace(/^http/, 'ws');

  function toProxiedHttp(urlStr) {
    try {
      var u = new URL(urlStr, origin);
      if (u.protocol !== 'http:' && u.protocol !== 'https:') return null;
      if (u.origin === origin) return null;
      return origin + '/__anx_proxy__?url=' + encodeURIComponent(u.href);
    } catch (_) {
      return null;
    }
  }

  function toProxiedWs(urlStr) {
    try {
      var u = new URL(urlStr, origin);
      if (u.protocol !== 'ws:' && u.protocol !== 'wss:') return null;
      if (u.origin === wsOrigin) return null;
      return wsOrigin + '/__anx_ws__?url=' + encodeURIComponent(u.href);
    } catch (_) {
      return null;
    }
  }

  if (typeof g.fetch === 'function') {
    var origFetch = g.fetch.bind(g);
    g.fetch = function(input, init) {
      try {
        if (typeof input === 'string' || input instanceof URL) {
          var raw = typeof input === 'string' ? input : input.href;
          var proxied = toProxiedHttp(raw);
          if (proxied) {
            var nextInit = Object.assign({}, init || {}, { credentials: 'include' });
            return origFetch(proxied, nextInit);
          }
        } else if (input && typeof input === 'object' && input.url) {
          var proxiedReqUrl = toProxiedHttp(input.url);
          if (proxiedReqUrl) {
            var method = (init && init.method) || input.method || 'GET';
            var headers = (init && init.headers) || input.headers;
            var hasBody = method !== 'GET' && method !== 'HEAD';
            if (init && init.body !== undefined) {
              return origFetch(proxiedReqUrl, Object.assign({}, init, {
                method: method,
                headers: headers,
                credentials: 'include',
              }));
            }
            if (hasBody && typeof input.clone === 'function') {
              return input.clone().arrayBuffer().then(function(buf) {
                return origFetch(proxiedReqUrl, Object.assign({}, init || {}, {
                  method: method,
                  headers: headers,
                  body: buf && buf.byteLength > 0 ? buf : undefined,
                  credentials: 'include',
                }));
              });
            }
            return origFetch(proxiedReqUrl, Object.assign({}, init || {}, {
              method: method,
              headers: headers,
              credentials: 'include',
            }));
          }
        }
      } catch (_) {}
      return origFetch(input, init);
    };
  }

  if (typeof g.XMLHttpRequest === 'function') {
    var origOpen = g.XMLHttpRequest.prototype.open;
    g.XMLHttpRequest.prototype.open = function(method, url) {
      var args = Array.prototype.slice.call(arguments);
      if (typeof url === 'string' || url instanceof URL) {
        var raw = typeof url === 'string' ? url : url.href;
        var proxied = toProxiedHttp(raw);
        if (proxied) {
          args[1] = proxied;
          this.__anxProxied = true;
        }
      }
      return origOpen.apply(this, args);
    };
    var origSend = g.XMLHttpRequest.prototype.send;
    g.XMLHttpRequest.prototype.send = function() {
      if (this.__anxProxied) {
        try { this.withCredentials = true; } catch (_) {}
      }
      return origSend.apply(this, arguments);
    };
  }

  if (typeof g.WebSocket === 'function') {
    var OrigWebSocket = g.WebSocket;
    var WrappedWebSocket = function(url, protocols) {
      var raw = typeof url === 'string' ? url : (url && url.href ? url.href : '');
      var proxied = toProxiedWs(raw);
      var target = proxied || url;
      return protocols !== undefined
        ? new OrigWebSocket(target, protocols)
        : new OrigWebSocket(target);
    };
    WrappedWebSocket.prototype = OrigWebSocket.prototype;
    WrappedWebSocket.CONNECTING = OrigWebSocket.CONNECTING;
    WrappedWebSocket.OPEN = OrigWebSocket.OPEN;
    WrappedWebSocket.CLOSING = OrigWebSocket.CLOSING;
    WrappedWebSocket.CLOSED = OrigWebSocket.CLOSED;
    g.WebSocket = WrappedWebSocket;
  }
})(typeof self !== 'undefined' ? self : window);
''';

const String _kHtmlProxyTag = '<script>\n$_kUniversalProxyJs\n</script>';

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
/// so IndexedDB persists 100% offline across launches, AND provides a built-in
/// HTTP + WebSocket reverse proxy routed through Dart's HttpClient (AnxVpnService)
/// so connecting to Selfhost servers works over Anx-Remix's embedded VPN without CORS errors.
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

    try {
      _server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        _kDefaultAffinitePort,
      );
    } catch (e) {
      AnxLog.warning(
        'AffiniteLocalServer: Port $_kDefaultAffinitePort busy ($e), falling back to random port',
      );
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }

    _server!.listen((HttpRequest request) {
      _handleHttpRequest(request).catchError((Object err, StackTrace st) {
        AnxLog.warning('AffiniteLocalServer: Unhandled request error: $err');
        try {
          request.response.statusCode = HttpStatus.internalServerError;
          request.response.write('Internal proxy error');
          request.response.close();
        } catch (_) {}
      });
    });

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

  Future<void> _handleHttpRequest(HttpRequest request) async {
    final reqPath = request.uri.path;

    if (reqPath == '/__anx_proxy__') {
      await _handleHttpProxy(request);
      return;
    }

    if (reqPath == '/__anx_ws__') {
      await _handleWebSocketProxy(request);
      return;
    }

    await _handleStaticFile(request);
  }

  Future<void> _handleHttpProxy(HttpRequest request) async {
    final res = request.response;
    final reqOrigin = request.headers.value('origin') ?? baseUrl ?? '*';
    res.headers.set('Access-Control-Allow-Origin', reqOrigin);
    res.headers.set('Access-Control-Allow-Credentials', 'true');
    res.headers.set(
      'Access-Control-Allow-Methods',
      'GET, POST, PUT, PATCH, DELETE, OPTIONS, HEAD',
    );
    res.headers.set(
      'Access-Control-Allow-Headers',
      request.headers.value('access-control-request-headers') ??
          'Content-Type, Authorization, x-affine-version, x-affine-request-id',
    );

    if (request.method == 'OPTIONS') {
      res.statusCode = HttpStatus.noContent;
      await res.close();
      return;
    }

    final targetRaw = request.uri.queryParameters['url'];
    if (targetRaw == null || targetRaw.isEmpty) {
      res.statusCode = HttpStatus.badRequest;
      res.write('Missing url parameter');
      await res.close();
      return;
    }

    final targetUri = Uri.tryParse(targetRaw);
    if (targetUri == null ||
        (targetUri.scheme != 'http' && targetUri.scheme != 'https')) {
      res.statusCode = HttpStatus.badRequest;
      res.write('Invalid target url');
      await res.close();
      return;
    }

    // HttpClient() automatically uses AnxHttpProxyOverrides (AnxVpnService!)
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 20);
    client.autoUncompress = false;

    try {
      final upstreamReq = await client.openUrl(request.method, targetUri);
      upstreamReq.followRedirects = true;

      request.headers.forEach((name, values) {
        final lower = name.toLowerCase();
        if (lower == 'host' ||
            lower == 'origin' ||
            lower == 'referer' ||
            lower == 'connection' ||
            lower == 'content-length') {
          return;
        }
        for (final v in values) {
          upstreamReq.headers.add(name, v);
        }
      });
      upstreamReq.headers.set('origin', targetUri.origin);
      upstreamReq.headers.set('referer', '${targetUri.origin}/');

      if (request.method != 'GET' && request.method != 'HEAD') {
        await upstreamReq.addStream(request);
      }

      final upstreamRes = await upstreamReq.close();
      res.statusCode = upstreamRes.statusCode;

      upstreamRes.headers.forEach((name, values) {
        final lower = name.toLowerCase();
        if (lower == 'transfer-encoding' ||
            lower == 'connection' ||
            lower == 'access-control-allow-origin' ||
            lower == 'access-control-allow-credentials' ||
            lower == 'content-security-policy' ||
            lower == 'x-frame-options') {
          return;
        }
        if (lower == 'set-cookie') {
          for (final cookie in values) {
            final rewritten = _rewriteSetCookieForLocalhost(cookie);
            res.headers.add(HttpHeaders.setCookieHeader, rewritten);
          }
          return;
        }
        for (final v in values) {
          res.headers.add(name, v);
        }
      });

      await res.addStream(upstreamRes);
      await res.close();
    } catch (e) {
      AnxLog.warning('AffiniteLocalServer proxy error ($targetRaw): $e');
      res.statusCode = HttpStatus.badGateway;
      res.headers.contentType = ContentType.json;
      res.write('{"error":"Proxy failed","detail":${_jsonEscape(e.toString())}}');
      await res.close();
    } finally {
      client.close(force: false);
    }
  }

  String _rewriteSetCookieForLocalhost(String cookie) {
    final parts = cookie.split(';').map((s) => s.trim()).where((s) => s.isNotEmpty);
    final filtered = <String>[];
    for (final part in parts) {
      final lower = part.toLowerCase();
      if (lower.startsWith('domain=') ||
          lower == 'secure' ||
          lower == 'samesite=none') {
        continue;
      }
      filtered.add(part);
    }
    return filtered.join('; ');
  }

  String _jsonEscape(String input) {
    final escaped = input
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '\\"')
        .replaceAll('\n', '\\n')
        .replaceAll('\r', '');
    return '"$escaped"';
  }

  Future<void> _handleWebSocketProxy(HttpRequest request) async {
    final targetRaw = request.uri.queryParameters['url'];
    if (targetRaw == null || targetRaw.isEmpty) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }

    final targetUri = Uri.tryParse(targetRaw);
    if (targetUri == null ||
        (targetUri.scheme != 'ws' && targetUri.scheme != 'wss')) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }

    final cookieHeader = request.headers.value(HttpHeaders.cookieHeader);
    final upstreamHeaders = <String, dynamic>{
      'Origin':
          '${targetUri.scheme == 'wss' ? 'https' : 'http'}://${targetUri.authority}',
      if (cookieHeader != null && cookieHeader.isNotEmpty)
        'Cookie': cookieHeader,
    };

    try {
      final clientWs = await WebSocketTransformer.upgrade(request);
      final upstreamWs = await WebSocket.connect(
        targetRaw,
        headers: upstreamHeaders,
      );

      clientWs.listen(
        (data) {
          if (upstreamWs.readyState == WebSocket.open) {
            upstreamWs.add(data);
          }
        },
        onDone: () => upstreamWs.close(),
        onError: (_) => upstreamWs.close(),
      );

      upstreamWs.listen(
        (data) {
          if (clientWs.readyState == WebSocket.open) {
            clientWs.add(data);
          }
        },
        onDone: () => clientWs.close(),
        onError: (_) => clientWs.close(),
      );
    } catch (e) {
      AnxLog.warning('AffiniteLocalServer WS proxy error ($targetRaw): $e');
      try {
        request.response.statusCode = HttpStatus.badGateway;
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<void> _handleStaticFile(HttpRequest request) async {
    final res = request.response;
    final root = _webRoot;
    if (root == null) {
      res.statusCode = HttpStatus.internalServerError;
      res.write('AFFiNITe bundle not ready');
      await res.close();
      return;
    }

    String reqPath = Uri.decodeComponent(request.uri.path);
    if (reqPath.isEmpty || reqPath == '/') {
      reqPath = '/index.html';
    }

    final relative = reqPath.startsWith('/') ? reqPath.substring(1) : reqPath;
    final canonicalRoot = p.canonicalize(root.path);
    final candidatePath = p.canonicalize(p.join(canonicalRoot, relative));

    if (!p.isWithin(canonicalRoot, candidatePath) &&
        candidatePath != canonicalRoot) {
      res.statusCode = HttpStatus.forbidden;
      await res.close();
      return;
    }

    File targetFile = File(candidatePath);
    if (!targetFile.existsSync()) {
      if (!p.basename(relative).contains('.')) {
        targetFile = File(p.join(canonicalRoot, 'index.html'));
      } else {
        res.statusCode = HttpStatus.notFound;
        res.write('Not found: $reqPath');
        await res.close();
        return;
      }
    }

    if (!targetFile.existsSync()) {
      res.statusCode = HttpStatus.notFound;
      await res.close();
      return;
    }

    final ext = p.extension(targetFile.path).toLowerCase();
    final baseName = p.basename(targetFile.path).toLowerCase();
    final isHtml = ext == '.html';
    final isWorkerJs =
        (ext == '.js' || ext == '.mjs') && baseName.contains('worker');

    res.headers.set('Content-Type', _mimeTypeForExtension(ext));
    res.headers.set(
      'Cache-Control',
      (isHtml || isWorkerJs)
          ? 'no-cache'
          : 'public, max-age=31536000, immutable',
    );
    res.headers.set('Access-Control-Allow-Origin', '*');

    if (isHtml) {
      var html = await targetFile.readAsString();
      if (html.contains('<head>')) {
        html = html.replaceFirst('<head>', '<head>$_kHtmlProxyTag');
      } else {
        html = '$_kHtmlProxyTag$html';
      }
      res.write(html);
      await res.close();
      return;
    }

    if (isWorkerJs) {
      final js = await targetFile.readAsString();
      res.write('$_kUniversalProxyJs\n$js');
      await res.close();
      return;
    }

    await res.addStream(targetFile.openRead());
    await res.close();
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
