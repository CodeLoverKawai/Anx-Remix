import 'dart:convert';

import 'package:anx_reader/utils/webView/anx_webview_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LinuxCefWebViewController helpers', () {
    test('decodeChannelPayload decodes single-encoded JSON object', () {
      final raw = jsonEncode({
        'id': 7,
        'name': 'onLoadEnd',
        'args': [
          {'cfi': 'epubcfi(/6/2)'}
        ],
      });
      final decoded = LinuxCefWebViewController.decodeChannelPayload(raw);
      expect(decoded, isNotNull);
      expect(decoded!['id'], 7);
      expect(decoded['name'], 'onLoadEnd');
      expect((decoded['args'] as List).length, 1);
    });

    test('decodeChannelPayload unwraps double-encoded JSON string', () {
      final inner = jsonEncode({'id': 3, 'name': 'onClick', 'args': []});
      final doubleEncoded = jsonEncode(inner);
      final decoded =
          LinuxCefWebViewController.decodeChannelPayload(doubleEncoded);
      expect(decoded, isNotNull);
      expect(decoded!['id'], 3);
      expect(decoded['name'], 'onClick');
    });

    test('decodeChannelPayload returns null for non-map JSON values', () {
      expect(LinuxCefWebViewController.decodeChannelPayload('[1,2,3]'), isNull);
      expect(LinuxCefWebViewController.decodeChannelPayload('42'), isNull);
    });

    test('isStatementScript routes const/if/multiline scripts to executeJavaScript',
        () {
      expect(
        LinuxCefWebViewController.isStatementScript(
          'const allAnnotations = []\nrenderAnnotations()',
        ),
        isTrue,
      );
      expect(
        LinuxCefWebViewController.isStatementScript(
          'if (typeof window.setTranslationMode === "function") { setTranslationMode("off") }',
        ),
        isTrue,
      );
      expect(
        LinuxCefWebViewController.isStatementScript('let x = 1; nextPage()'),
        isTrue,
      );
    });

    test('isStatementScript keeps single expressions on evaluateJavascript', () {
      expect(
        LinuxCefWebViewController.isStatementScript('theChapterContent()'),
        isFalse,
      );
      expect(
        LinuxCefWebViewController.isStatementScript('window.isFootNoteOpen()'),
        isFalse,
      );
      expect(
        LinuxCefWebViewController.isStatementScript('ttsPrepare()'),
        isFalse,
      );
    });

    test('buildResolveBridgeScript encodes results and errors as valid JS', () {
      final okScript = LinuxCefWebViewController.buildResolveBridgeScript(
        5,
        {'translated': 'Hola'},
        null,
      );
      expect(
        okScript,
        'window.__anxResolveCef && window.__anxResolveCef(5, {"translated":"Hola"}, null)',
      );

      final errScript = LinuxCefWebViewController.buildResolveBridgeScript(
        9,
        null,
        "Quote 'and' \"double\"",
      );
      expect(
        errScript,
        contains('window.__anxResolveCef(9, null, "Quote \'and\' \\"double\\"")'),
      );
    });
  });
}
