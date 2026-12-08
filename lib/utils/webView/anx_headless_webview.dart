import 'dart:io';

import 'package:anx_reader/main.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/webView/anx_webview_controller.dart';
import 'package:anx_reader/utils/webView/linux_cef_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:webview_cef/webview_cef.dart' as cef;

class AnxHeadlessWebView {
  HeadlessInAppWebView? _headlessWebView;
  OverlayEntry? _overlayEntry;
  cef.WebViewController? _cefController;
  LinuxCefWebViewController? _cefAnxController;
  bool _disposed = false;

  final URLRequest initialUrlRequest;
  final InAppWebViewSettings? initialSettings;
  final void Function(AnxWebViewController controller)? onWebViewCreated;
  final void Function(AnxWebViewController controller, Uri? url)? onLoadStop;
  final void Function(
          AnxWebViewController controller, ConsoleMessage consoleMessage)?
      onConsoleMessage;
  final void Function(AnxWebViewController controller, Uri? url, int code,
      String message)? onLoadError;
  final void Function(AnxWebViewController controller, Uri? url,
      int statusCode, String description)? onLoadHttpError;
  final WebViewEnvironment? webViewEnvironment;

  AnxHeadlessWebView({
    required this.initialUrlRequest,
    this.initialSettings,
    this.onWebViewCreated,
    this.onLoadStop,
    this.onConsoleMessage,
    this.onLoadError,
    this.onLoadHttpError,
    this.webViewEnvironment,
  });

  Future<void> run() async {
    if (AnxPlatform.isLinux) {
      await _runLinuxCef();
      return;
    }

    bool useOverlay = false;
    try {
      if (Platform.operatingSystem == 'ohos') {
        useOverlay = true;
      }
    } catch (e) {
      // ignore
    }

    if (Platform.isWindows && webViewEnvironment == null) {
      AnxLog.severe(
          'AnxHeadlessWebView: webViewEnvironment is null on Windows, falling back to Overlay');
      _runOverlay();
      return;
    }

    if (useOverlay) {
      _runOverlay();
    } else {
      _headlessWebView = HeadlessInAppWebView(
        webViewEnvironment: webViewEnvironment,
        initialUrlRequest: initialUrlRequest,
        initialSettings: initialSettings,
        onWebViewCreated: onWebViewCreated == null
            ? null
            : (controller) => onWebViewCreated!(
                  AnxWebViewController.fromInAppWebView(controller),
                ),
        onLoadStop: onLoadStop == null
            ? null
            : (controller, url) => onLoadStop!(
                  AnxWebViewController.fromInAppWebView(controller),
                  url,
                ),
        onConsoleMessage: onConsoleMessage == null
            ? null
            : (controller, msg) => onConsoleMessage!(
                  AnxWebViewController.fromInAppWebView(controller),
                  msg,
                ),
        onLoadError: onLoadError == null
            ? null
            : (controller, url, code, message) => onLoadError!(
                  AnxWebViewController.fromInAppWebView(controller),
                  url,
                  code,
                  message,
                ),
        onLoadHttpError: onLoadHttpError == null
            ? null
            : (controller, url, statusCode, description) => onLoadHttpError!(
                  AnxWebViewController.fromInAppWebView(controller),
                  url,
                  statusCode,
                  description,
                ),
      );
      try {
        await _headlessWebView?.run();
      } catch (e) {
        AnxLog.info(
            "HeadlessInAppWebView failed to run, falling back to Overlay: $e");
        _headlessWebView = null;
        _runOverlay();
      }
    }
  }

  Future<void> _runLinuxCef() async {
    final url = initialUrlRequest.url?.toString() ?? 'about:blank';
    await LinuxCefView.ensureInitialized();
    if (_disposed) return;

    final scripts = cef.InjectUserScripts()
      ..add(cef.UserScript(kCefBridgeScript, cef.ScriptInjectTime.LOAD_START));
    final cefController = cef.WebviewManager().createWebView(
      loading: const SizedBox.shrink(),
      injectUserScripts: scripts,
    );
    final anxController = LinuxCefWebViewController(cefController);
    _cefController = cefController;
    _cefAnxController = anxController;

    cefController.setWebviewListener(
      cef.WebviewEventsListener(
        onConsoleMessage: (level, message, source, line) {
          if (_disposed || onConsoleMessage == null) return;
          final msgLevel = level >= 4
              ? ConsoleMessageLevel.ERROR
              : level == 3
                  ? ConsoleMessageLevel.WARNING
                  : ConsoleMessageLevel.LOG;
          onConsoleMessage!(
            anxController,
            ConsoleMessage(message: message, messageLevel: msgLevel),
          );
        },
        onLoadStart: (controller, loadedUrl) {
          if (_disposed) return;
          cefController.setJavaScriptChannels(anxController.createChannels());
          cefController.executeJavaScript(kCefBridgeScript);
        },
        onLoadEnd: (controller, loadedUrl) {
          if (_disposed) return;
          cefController.setJavaScriptChannels(anxController.createChannels());
          onLoadStop?.call(anxController, Uri.tryParse(loadedUrl));
        },
      ),
    );

    await cefController.initialize(url);
    if (_disposed) return;

    await cefController.setJavaScriptChannels(anxController.createChannels());
    onWebViewCreated?.call(anxController);
  }

  void _runOverlay() {
    final context = navigatorKey.currentContext;
    if (context == null) {
      AnxLog.severe("No context available for AnxHeadlessWebView overlay");
      return;
    }

    _overlayEntry = OverlayEntry(
      builder: (context) => Offstage(
        offstage: true,
        child: SizedBox(
          width: 1,
          height: 1,
          child: InAppWebView(
            initialUrlRequest: initialUrlRequest,
            initialSettings: initialSettings,
            onLoadStop: onLoadStop == null
                ? null
                : (controller, url) => onLoadStop!(
                      AnxWebViewController.fromInAppWebView(controller),
                      url,
                    ),
            onConsoleMessage: onConsoleMessage == null
                ? null
                : (controller, msg) => onConsoleMessage!(
                      AnxWebViewController.fromInAppWebView(controller),
                      msg,
                    ),
            onLoadError: onLoadError == null
                ? null
                : (controller, url, code, message) => onLoadError!(
                      AnxWebViewController.fromInAppWebView(controller),
                      url,
                      code,
                      message,
                    ),
            onLoadHttpError: onLoadHttpError == null
                ? null
                : (controller, url, statusCode, description) =>
                    onLoadHttpError!(
                      AnxWebViewController.fromInAppWebView(controller),
                      url,
                      statusCode,
                      description,
                    ),
            onWebViewCreated: onWebViewCreated == null
                ? null
                : (controller) => onWebViewCreated!(
                      AnxWebViewController.fromInAppWebView(controller),
                    ),
          ),
        ),
      ),
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  Future<void> dispose() async {
    _disposed = true;
    if (_cefAnxController != null) {
      await _cefAnxController?.dispose();
      _cefAnxController = null;
    }
    if (_cefController != null) {
      _cefController?.dispose();
      _cefController = null;
    }
    if (_headlessWebView != null) {
      await _headlessWebView?.dispose();
      _headlessWebView = null;
    }
    if (_overlayEntry != null) {
      _overlayEntry?.remove();
      _overlayEntry = null;
    }
  }
}
