import 'dart:async';
import 'dart:convert';

import 'package:anx_reader/utils/log/common.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:webview_cef/webview_cef.dart' as cef;

typedef AnxJsHandlerCallback = dynamic Function(List<dynamic> args);

/// Platform-agnostic WebView controller used by [EpubPlayer].
///
/// On Android, iOS, macOS, Windows, and Web this delegates directly to
/// [InAppWebViewController]. On Linux it delegates to [cef.WebViewController]
/// (Chromium Embedded Framework rendered into a Flutter Texture so all Flutter
/// overlays float natively above the book).
abstract class AnxWebViewController {
  Future<dynamic> evaluateJavascript({required String source});

  Future<CallAsyncJavaScriptResult?> callAsyncJavaScript({
    required String functionBody,
    Map<String, dynamic> arguments = const {},
  });

  void addJavaScriptHandler({
    required String handlerName,
    required AnxJsHandlerCallback callback,
  });

  Future<void> dispose() async {}

  static AnxWebViewController fromInAppWebView(
      InAppWebViewController controller) {
    return _InAppWebViewControllerAdapter(controller);
  }
}

class _InAppWebViewControllerAdapter extends AnxWebViewController {
  _InAppWebViewControllerAdapter(this._inner);

  final InAppWebViewController _inner;

  @override
  Future<dynamic> evaluateJavascript({required String source}) {
    return _inner.evaluateJavascript(source: source);
  }

  @override
  Future<CallAsyncJavaScriptResult?> callAsyncJavaScript({
    required String functionBody,
    Map<String, dynamic> arguments = const {},
  }) {
    return _inner.callAsyncJavaScript(
      functionBody: functionBody,
      arguments: arguments,
    );
  }

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required AnxJsHandlerCallback callback,
  }) {
    _inner.addJavaScriptHandler(
      handlerName: handlerName,
      callback: callback,
    );
  }
}

class LinuxCefWebViewController extends AnxWebViewController {
  LinuxCefWebViewController(this._inner);

  final cef.WebViewController _inner;
  final Map<String, AnxJsHandlerCallback> _handlers = {};
  final Map<int, Completer<CallAsyncJavaScriptResult?>> _pendingAsync = {};
  int _nextAsyncId = 1;
  bool _disposed = false;

  Set<cef.JavascriptChannel> createChannels() {
    return {
      cef.JavascriptChannel(
        name: 'anxBridge',
        onMessageReceived: _onBridgeMessage,
      ),
      cef.JavascriptChannel(
        name: 'anxAsyncResult',
        onMessageReceived: _onAsyncResultMessage,
      ),
    };
  }

  static Map<String, dynamic>? decodeChannelPayload(String raw) {
    dynamic decoded = jsonDecode(raw);
    if (decoded is String) {
      decoded = jsonDecode(decoded);
    }
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    if (decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
    return null;
  }

  static String buildResolveBridgeScript(int id, dynamic result, String? error) {
    return 'window.__anxResolveCef && window.__anxResolveCef($id, ${jsonEncode(result)}, ${jsonEncode(error)})';
  }

  static bool isStatementScript(String source) {
    return _statementPattern.hasMatch(source);
  }

  Future<void> _resolveBridge(int id, dynamic result, String? error) async {
    if (_disposed || !_inner.value || id <= 0) return;
    try {
      await _inner.executeJavaScript(buildResolveBridgeScript(id, result, error));
    } catch (_) {}
  }

  Future<void> _onBridgeMessage(cef.JavascriptMessage msg) async {
    if (_disposed) return;
    int id = 0;
    try {
      final decoded = decodeChannelPayload(msg.message);
      if (decoded == null) return;
      id = (decoded['id'] as num?)?.toInt() ?? 0;
      final name = decoded['name'] as String? ?? '';
      final args = (decoded['args'] as List<dynamic>?) ?? const [];
      final handler = _handlers[name];
      if (handler == null) {
        await _resolveBridge(id, null, null);
        return;
      }
      final result = await Future.sync(() => handler(args));
      await _resolveBridge(id, result, null);
    } catch (e) {
      AnxLog.severe('LinuxCefWebViewController handler error: $e');
      await _resolveBridge(id, null, e.toString());
    }
  }

  void _onAsyncResultMessage(cef.JavascriptMessage msg) {
    if (_disposed) return;
    try {
      final decoded = decodeChannelPayload(msg.message);
      if (decoded == null) return;
      final id = (decoded['id'] as num?)?.toInt();
      if (id == null) return;
      final completer = _pendingAsync.remove(id);
      if (completer == null || completer.isCompleted) return;
      final error = decoded['error'] as String?;
      final value = decoded['value'];
      completer.complete(CallAsyncJavaScriptResult(value: value, error: error));
    } catch (_) {}
  }

  static final RegExp _statementPattern = RegExp(
    r'(^\s*(const|let|var|if|for|while|switch|try|function|class)\b)|[\r\n;]',
  );

  @override
  Future<dynamic> evaluateJavascript({required String source}) async {
    if (_disposed || !_inner.value) return null;
    if (isStatementScript(source)) {
      try {
        await _inner.executeJavaScript(source);
      } catch (e) {
        AnxLog.warning('LinuxCefWebViewController executeJavaScript error: $e');
      }
      return null;
    }
    try {
      return await _inner.evaluateJavascript(source);
    } catch (e) {
      try {
        await _inner.executeJavaScript(source);
      } catch (_) {}
      return null;
    }
  }

  @override
  Future<CallAsyncJavaScriptResult?> callAsyncJavaScript({
    required String functionBody,
    Map<String, dynamic> arguments = const {},
  }) async {
    if (_disposed || !_inner.value) return null;
    final id = _nextAsyncId++;
    final completer = Completer<CallAsyncJavaScriptResult?>();
    _pendingAsync[id] = completer;

    final argsJson = jsonEncode(arguments);
    final bodyJson = jsonEncode(functionBody);
    final script = '''
(async function() {
  try {
    const __args = $argsJson;
    const __keys = Object.keys(__args);
    const __vals = Object.values(__args);
    const __fn = new Function(...__keys, 'return (async () => { ' + $bodyJson + ' })();');
    const __res = await __fn(...__vals);
    if (window.external && window.external.JavaScriptChannel) {
      window.external.JavaScriptChannel(
        'anxAsyncResult',
        { id: $id, value: __res },
        null
      );
    }
  } catch (e) {
    if (window.external && window.external.JavaScriptChannel) {
      window.external.JavaScriptChannel(
        'anxAsyncResult',
        { id: $id, error: String(e) },
        null
      );
    }
  }
})();
''';

    try {
      await _inner.executeJavaScript(script);
      return await completer.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          _pendingAsync.remove(id);
          return CallAsyncJavaScriptResult(
            value: null,
            error: 'callAsyncJavaScript timed out',
          );
        },
      );
    } catch (e) {
      _pendingAsync.remove(id);
      return CallAsyncJavaScriptResult(value: null, error: e.toString());
    }
  }

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required AnxJsHandlerCallback callback,
  }) {
    _handlers[handlerName] = callback;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final c in _pendingAsync.values) {
      if (!c.isCompleted) {
        c.complete(null);
      }
    }
    _pendingAsync.clear();
    _handlers.clear();
  }
}
