import 'dart:convert';
import 'dart:ui';

import 'package:anx_reader/utils/log/common.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

typedef AnxJsHandlerCallback = dynamic Function(List<dynamic> args);

/// Platform-agnostic WebView controller used by [EpubPlayer].
///
/// On Android, iOS, macOS, Windows, and Web this delegates directly to
/// [InAppWebViewController]. On Linux it talks to the native WebKitGTK 4.1
/// overlay hosted inside `linux/webkit_gtk_view.cc`.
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

  Future<void> setVisible(bool visible) async {}

  Future<void> setBounds(Rect bounds) async {}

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

class LinuxWebKitController extends AnxWebViewController {
  LinuxWebKitController({
    this.onLoadStop,
    this.onConsoleMessage,
  }) {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static const MethodChannel _channel =
      MethodChannel('com.pitufus.anx_remix/webkit_gtk');

  final void Function(LinuxWebKitController controller, String uri)? onLoadStop;
  final void Function(String level, String message)? onConsoleMessage;

  final Map<String, AnxJsHandlerCallback> _handlers = {};
  bool _disposed = false;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (_disposed) return null;

    if (call.method == 'onLoadStop') {
      final uri = call.arguments as String? ?? '';
      onLoadStop?.call(this, uri);
      return null;
    }

    if (call.method == 'onConsoleMessage') {
      final raw = call.arguments as String? ?? '';
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final level = decoded['level'] as String? ?? 'log';
        final msg = decoded['message'] as String? ?? '';
        onConsoleMessage?.call(level, msg);
      } catch (_) {}
      return null;
    }

    if (call.method == 'onJsHandler') {
      final raw = call.arguments as String? ?? '';
      int id = 0;
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        id = (decoded['id'] as num?)?.toInt() ?? 0;
        final name = decoded['name'] as String? ?? '';
        final args = (decoded['args'] as List<dynamic>?) ?? const [];

        final handler = _handlers[name];
        if (handler == null) {
          await _resolveHandler(id, null, null);
          return null;
        }
        final result = await Future.sync(() => handler(args));
        final resultJson = result == null ? null : jsonEncode(result);
        await _resolveHandler(id, resultJson, null);
      } catch (e) {
        AnxLog.severe('LinuxWebKitController handler error: $e');
        if (id > 0) {
          await _resolveHandler(id, null, e.toString());
        }
      }
      return null;
    }

    return null;
  }

  Future<void> _resolveHandler(int id, String? resultJson, String? error) async {
    if (_disposed) return;
    try {
      await _channel.invokeMethod('resolveJsHandler', {
        'id': id,
        'resultJson': resultJson ?? '',
        'error': error ?? '',
      });
    } catch (_) {}
  }

  Future<void> create({
    required String url,
    required Rect bounds,
    required bool visible,
  }) async {
    if (_disposed) return;
    await _channel.invokeMethod('create', {
      'url': url,
      'x': bounds.left,
      'y': bounds.top,
      'width': bounds.width,
      'height': bounds.height,
      'visible': visible,
    });
  }

  @override
  Future<void> setBounds(Rect bounds) async {
    if (_disposed) return;
    await _channel.invokeMethod('setBounds', {
      'x': bounds.left,
      'y': bounds.top,
      'width': bounds.width,
      'height': bounds.height,
    });
  }

  @override
  Future<void> setVisible(bool visible) async {
    if (_disposed) return;
    await _channel.invokeMethod('setVisible', {'visible': visible});
  }

  Future<void> setInputPassthrough(bool passthrough) async {
    if (_disposed) return;
    await _channel
        .invokeMethod('setInputPassthrough', {'passthrough': passthrough});
  }

  @override
  Future<dynamic> evaluateJavascript({required String source}) async {
    if (_disposed) return null;
    try {
      final raw = await _channel.invokeMethod<String>('evaluateJavascript', {
        'source': source,
      });
      if (raw == null || raw.isEmpty) return null;
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<CallAsyncJavaScriptResult?> callAsyncJavaScript({
    required String functionBody,
    Map<String, dynamic> arguments = const {},
  }) async {
    if (_disposed) return null;
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'callAsyncJavaScript',
        {
          'functionBody': functionBody,
          'argumentsJson': jsonEncode(arguments),
        },
      );
      if (res == null) return null;
      final error = res['error'] as String?;
      final valueJson = res['valueJson'] as String?;
      final dynamic value =
          (valueJson != null && valueJson.isNotEmpty) ? jsonDecode(valueJson) : null;
      return CallAsyncJavaScriptResult(value: value, error: error);
    } catch (e) {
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
    _handlers.clear();
    _channel.setMethodCallHandler(null);
    try {
      await _channel.invokeMethod('dispose');
    } catch (_) {}
  }
}
