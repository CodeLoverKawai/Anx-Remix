import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/webView/anx_webview_controller.dart';
import 'package:flutter/material.dart';
import 'package:webview_cef/webview_cef.dart' as cef;

const String _kCefBridgeScript = r'''
(function() {
  if (window.__anxCefBridgeInstalled) return;
  window.__anxCefBridgeInstalled = true;
  window.flutter_inappwebview = {
    callHandler: function(name, ...args) {
      return new Promise((resolve, reject) => {
        try {
          if (!window.external || !window.external.JavaScriptChannel) {
            resolve(undefined);
            return;
          }
          const payload = JSON.stringify({ name: name, args: args });
          window.external.JavaScriptChannel('anxBridge', payload, function(err, res) {
            if (err) {
              reject(new Error(res || 'Handler error'));
            } else {
              try {
                resolve(res ? JSON.parse(res) : undefined);
              } catch (_) {
                resolve(res);
              }
            }
          });
        } catch (e) {
          reject(e);
        }
      });
    }
  };
})();
''';

/// Flutter Texture-backed Chromium (CEF) WebView for Linux.
///
/// Renders into a standard Flutter Texture so all Flutter overlays (AppBar,
/// bottom toolbar, floating selection context menu, drawers, dialogs) float
/// natively above the book exactly like on Android, Windows, and macOS.
class LinuxCefView extends StatefulWidget {
  const LinuxCefView({
    super.key,
    required this.url,
    required this.onWebViewCreated,
    this.onConsoleMessage,
  });

  final String url;
  final void Function(AnxWebViewController controller) onWebViewCreated;
  final void Function(int level, String message)? onConsoleMessage;

  static Future<void>? _cefInitFuture;

  static Future<void> ensureInitialized() {
    return _cefInitFuture ??= cef.WebviewManager().initialize();
  }

  @override
  State<LinuxCefView> createState() => _LinuxCefViewState();
}

class _LinuxCefViewState extends State<LinuxCefView> {
  late final cef.WebViewController _cefController;
  late final LinuxCefWebViewController _anxController;
  bool _disposed = false;
  bool _createdNotified = false;

  @override
  void initState() {
    super.initState();
    final scripts = cef.InjectUserScripts()
      ..add(cef.UserScript(_kCefBridgeScript, cef.ScriptInjectTime.LOAD_START));
    _cefController = cef.WebviewManager().createWebView(
      loading: const SizedBox.expand(),
      injectUserScripts: scripts,
    );
    _anxController = LinuxCefWebViewController(_cefController);
    _init();
  }

  Future<void> _init() async {
    try {
      await LinuxCefView.ensureInitialized();
      if (_disposed) return;

      _cefController.setWebviewListener(
        cef.WebviewEventsListener(
          onConsoleMessage: (level, message, source, line) {
            widget.onConsoleMessage?.call(level, message);
          },
          onLoadStart: (controller, url) {
            if (_disposed) return;
            _cefController.setJavaScriptChannels(
              _anxController.createChannels(),
            );
            _cefController.executeJavaScript(_kCefBridgeScript);
          },
          onLoadEnd: (controller, url) {
            if (_disposed) return;
            _cefController.setJavaScriptChannels(
              _anxController.createChannels(),
            );
            if (!_createdNotified) {
              _createdNotified = true;
              widget.onWebViewCreated(_anxController);
            }
          },
        ),
      );

      await _cefController.initialize(widget.url);
      if (_disposed) return;

      await _cefController.setJavaScriptChannels(
        _anxController.createChannels(),
      );
      if (!_createdNotified) {
        _createdNotified = true;
        widget.onWebViewCreated(_anxController);
      }
      if (mounted) {
        setState(() {});
      }
    } catch (e, st) {
      AnxLog.severe('LinuxCefView init failed: $e\n$st');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _anxController.dispose();
    _cefController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _cefController,
      builder: (_, ready, __) =>
          ready ? _cefController.webviewWidget : _cefController.loadingWidget,
    );
  }
}
