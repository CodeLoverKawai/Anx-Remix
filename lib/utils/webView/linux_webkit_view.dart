import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/webView/anx_webview_controller.dart';
import 'package:flutter/material.dart';

/// Hosts the native Linux WebKitGTK 4.1 overlay positioned to match this
/// widget's global screen rectangle.
class LinuxWebKitView extends StatefulWidget {
  const LinuxWebKitView({
    super.key,
    required this.initialUrl,
    required this.visible,
    this.inputPassthrough = false,
    required this.onLoadStop,
  });

  final String initialUrl;
  final bool visible;
  final bool inputPassthrough;
  final void Function(AnxWebViewController controller) onLoadStop;

  @override
  State<LinuxWebKitView> createState() => _LinuxWebKitViewState();
}

class _LinuxWebKitViewState extends State<LinuxWebKitView> {
  final GlobalKey _boxKey = GlobalKey();
  late final LinuxWebKitController _controller;
  bool _created = false;
  Rect? _lastBounds;

  @override
  void initState() {
    super.initState();
    _controller = LinuxWebKitController(
      onLoadStop: (ctrl, _) {
        if (mounted) {
          widget.onLoadStop(ctrl);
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncGeometry());
  }

  @override
  void didUpdateWidget(covariant LinuxWebKitView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible && _created) {
      _controller.setVisible(widget.visible);
    }
    if (oldWidget.inputPassthrough != widget.inputPassthrough && _created) {
      _controller.setInputPassthrough(widget.inputPassthrough);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncGeometry());
  }

  void _syncGeometry() {
    if (!mounted) return;
    final box = _boxKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final offset = box.localToGlobal(Offset.zero);
    final rect = offset & box.size;
    if (rect.width <= 1 || rect.height <= 1) return;

    if (!_created) {
      _created = true;
      _lastBounds = rect;
      _controller.create(
        url: widget.initialUrl,
        bounds: rect,
        visible: widget.visible,
      );
    } else if (_lastBounds != rect) {
      _lastBounds = rect;
      _controller.setBounds(rect);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncGeometry());
        return SizedBox.expand(
          key: _boxKey,
          child: const ColoredBox(color: Colors.transparent),
        );
      },
    );
  }
}
