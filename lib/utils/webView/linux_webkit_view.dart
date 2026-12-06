import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/webView/anx_webview_controller.dart';
import 'package:flutter/material.dart';

/// Drives the native Linux WebKitGTK 4.1 reader hosted in a non-overlapping
/// vertical GtkBox alongside FlView.
class LinuxWebKitView extends StatefulWidget {
  const LinuxWebKitView({
    super.key,
    required this.initialUrl,
    required this.layoutMode,
    this.flutterHeight = 320,
    required this.onLoadStop,
    this.onEscapeKey,
  });

  final String initialUrl;
  final LinuxWebKitLayoutMode layoutMode;
  final double flutterHeight;
  final void Function(AnxWebViewController controller) onLoadStop;
  final VoidCallback? onEscapeKey;

  @override
  State<LinuxWebKitView> createState() => _LinuxWebKitViewState();
}

class _LinuxWebKitViewState extends State<LinuxWebKitView> {
  late final LinuxWebKitController _controller;

  @override
  void initState() {
    super.initState();
    _controller = LinuxWebKitController(
      onLoadStop: (ctrl, _) {
        if (mounted) {
          widget.onLoadStop(ctrl);
        }
      },
      onEscapeKey: () {
        if (mounted) {
          widget.onEscapeKey?.call();
        }
      },
      onConsoleMessage: (level, message) {
        if (level == 'error') {
          AnxLog.severe('Webview: $message');
        } else if (level == 'warn') {
          AnxLog.warning('Webview: $message');
        } else {
          AnxLog.info('Webview: $message');
        }
      },
    );
    _controller.create(
      url: widget.initialUrl,
      mode: widget.layoutMode,
      flutterHeight: widget.flutterHeight,
    );
  }

  @override
  void didUpdateWidget(covariant LinuxWebKitView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layoutMode != widget.layoutMode ||
        oldWidget.flutterHeight != widget.flutterHeight) {
      _controller.setLayoutMode(
        widget.layoutMode,
        flutterHeight: widget.flutterHeight,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.expand();
  }
}
