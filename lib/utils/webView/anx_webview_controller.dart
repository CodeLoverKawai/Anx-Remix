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

  Map<String, dynamic>? _decodeChannelPayload(String raw) {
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

  Future<void> _onBridgeMessage(cef.JavascriptMessage msg) async {
    if (_disposed) return;
    try {
      final decoded = _decodeChannelPayload(msg.message);
      if (decoded == null) {
        await _inner.sendJavaScriptChannelCallBack(
          false,
          'null',
          msg.callbackId,
          msg.frameId,
        );
        return;
      }
      final name = decoded['name'] as String? ?? '';
      final args = (decoded['args'] as List<dynamic>?) ?? const [];
      final handler = _handlers[name];
      if (handler == null) {
        await _inner.sendJavaScriptChannelCallBack(
          false,
          'null',
          msg.callbackId,
          msg.frameId,
        );
        return;
      }
      final result = await Future.sync(() => handler(args));
      final encoded = jsonEncode(result);
      await _inner.sendJavaScriptChannelCallBack(
        false,
        encoded,
        msg.callbackId,
        msg.frameId,
      );
    } catch (e) {
      AnxLog.severe('LinuxCefWebViewController handler error: $e');
      try {
        await _inner.sendJavaScriptChannelCallBack(
          false,
          jsonEncode({'__anxError': e.toString()}),
          msg.callbackId,
          msg.frameId,
        );
      } catch (_) {}
    }
  }

  void _onAsyncResultMessage(cef.JavascriptMessage msg) {
    if (_disposed) return;
    try {
      final decoded = _decodeChannelPayload(msg.message);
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
    if (_statementPattern.hasMatch(source)) {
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
        function() {}
      );
    }
  } catch (e) {
    if (window.external && window.external.JavaScriptChannel) {
      window.external.JavaScriptChannel(
        'anxAsyncResult',
        { id: $id, error: String(e) },
        function() {}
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
