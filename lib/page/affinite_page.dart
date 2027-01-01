import 'dart:convert';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/affinite/affinite_local_server.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/webView/anx_webview_controller.dart';
import 'package:anx_reader/utils/webView/linux_cef_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Embedded offline-first AFFiNITe page hosted inside Anx-Remix.
///
/// Uses [AffiniteLocalServer] (100% offline, persistent IndexedDB on Android &
/// Linux) by default, or connects to [Prefs.affiniteCustomUrl] when configured.
class AffinitePage extends StatefulWidget {
  const AffinitePage({super.key});

  @override
  State<AffinitePage> createState() => _AffinitePageState();
}

class _AffinitePageState extends State<AffinitePage> {
  String? _targetUrl;
  String? _errorMessage;
  bool _isLoading = true;
  bool _isCustomServer = false;
  InAppWebViewController? _mobileController;
  AnxWebViewController? _linuxController;

  @override
  void initState() {
    super.initState();
    _initTargetUrl();
  }

  Future<void> _initTargetUrl() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final customUrl = Prefs().affiniteCustomUrl;
      if (customUrl.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _isCustomServer = true;
          _targetUrl = customUrl;
          _isLoading = false;
        });
        return;
      }

      final localUrl = await AffiniteLocalServer().ensureStarted();
      if (!mounted) return;
      setState(() {
        _isCustomServer = false;
        _targetUrl = localUrl;
        _isLoading = false;
      });
    } catch (e, st) {
      AnxLog.severe('AffinitePage: Failed to start AFFiNITe: $e\n$st');
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _reload() async {
    if (AnxPlatform.isLinux) {
      await _linuxController?.evaluateJavascript(
        source: 'window.location.reload();',
      );
    } else {
      await _mobileController?.reload();
    }
  }

  Future<void> _goHome() async {
    final url = _targetUrl;
    if (url == null) return;
    if (AnxPlatform.isLinux) {
      await _linuxController?.evaluateJavascript(
        source: 'window.location.href = ${jsonEncode(url)};',
      );
    } else {
      await _mobileController?.loadUrl(
        urlRequest: URLRequest(url: WebUri(url)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (!AnxPlatform.isLinux && _mobileController != null) {
          final canGoBack = await _mobileController!.canGoBack();
          if (canGoBack) {
            await _mobileController!.goBack();
            return;
          }
        }
        if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 46,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Volver a Anx-Remix',
            onPressed: () => Navigator.of(context).pop(),
          ),
          titleSpacing: 4,
          title: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset(
                  'assets/icon/affinite_icon.png',
                  width: 22,
                  height: 22,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'AFFiNITe',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _isCustomServer
                      ? colorScheme.tertiaryContainer
                      : colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _isCustomServer ? 'Selfhost' : 'Offline',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: _isCustomServer
                        ? colorScheme.onTertiaryContainer
                        : colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.home_outlined, size: 20),
              tooltip: 'Inicio AFFiNITe',
              onPressed: _targetUrl != null ? _goHome : null,
            ),
            IconButton(
              icon: const Icon(Icons.refresh, size: 20),
              tooltip: 'Recargar',
              onPressed: _targetUrl != null ? _reload : null,
            ),
          ],
        ),
        body: _buildBody(colorScheme),
      ),
    );
  }

  Widget _buildBody(ColorScheme colorScheme) {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              'Preparando AFFiNITe Offline…',
              style: TextStyle(
                fontSize: 14,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null || _targetUrl == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 42, color: colorScheme.error),
              const SizedBox(height: 12),
              const Text(
                'No se pudo iniciar AFFiNITe',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage ?? 'Error desconocido',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _initTargetUrl,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    final url = _targetUrl!;

    if (AnxPlatform.isLinux) {
      return LinuxCefView(
        url: url,
        onWebViewCreated: (controller) {
          _linuxController = controller;
        },
      );
    }

    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(url)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        cacheEnabled: true,
        allowContentAccess: true,
        allowFileAccess: true,
        mediaPlaybackRequiresUserGesture: false,
        transparentBackground: false,
        supportZoom: false,
      ),
      onWebViewCreated: (controller) {
        _mobileController = controller;
      },
    );
  }
}
