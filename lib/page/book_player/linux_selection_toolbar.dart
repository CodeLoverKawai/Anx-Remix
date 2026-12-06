import 'dart:convert';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/constants/note_annotations.dart';
import 'package:anx_reader/dao/book_note.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/service/tts/tts_handler.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/utils/webView/anx_webview_controller.dart';
import 'package:anx_reader/widgets/book_share/excerpt_share_service.dart';
import 'package:anx_reader/widgets/context_menu/context_menu.dart';
import 'package:anx_reader/widgets/context_menu/dictionary_lookup.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Quick selection actions for Linux.
///
/// WebKitGTK cannot be overlaid by Flutter widgets, so the quick actions
/// (copy, search, colors, underline, delete and the shortcuts to heavier
/// actions) are drawn as HTML by `window.anxToolbar` in foliate-js. Heavier
/// actions (translate, notes) open the Flutter dock pane on demand.
class LinuxSelectionToolbar {
  LinuxSelectionToolbar._();

  static String _content = '';
  static String _cfi = '';
  static int? _id;
  static bool _footnote = false;
  static String? _contextText;
  static Axis _axis = Axis.horizontal;
  static bool _active = false;

  static bool get isActive => _active;

  static void show({
    required BuildContext context,
    required double left,
    required double top,
    required double right,
    required double bottom,
    required String content,
    required String cfi,
    required int? id,
    required bool footnote,
    required Axis axis,
    String? contextText,
  }) {
    final player = epubPlayerKey.currentState;
    if (player == null) return;
    _content = content;
    _cfi = cfi;
    _id = id;
    _footnote = footnote;
    _contextText = contextText;
    _axis = axis;
    _active = true;

    final l10n = L10n.of(context);
    final config = {
      'colors': notesColors,
      'hasNote': id != null,
      'footnote': footnote,
      'ai': EnvVar.enableAIFeature,
      'labels': {
        'copy': l10n.contextMenuCopy,
        'search': l10n.contextMenuSearch,
        'dictionary': l10n.settingsDictionary,
        'translate': l10n.contextMenuTranslate,
        'narrate': l10n.contextMenuNarrate,
        'note': l10n.contextMenuWriteIdea,
        'ai': l10n.navBarAI,
        'share': l10n.contextMenuShare,
        'delete': l10n.commonDelete,
        'underline': 'U',
      },
    };
    final pos = {
      'left': left,
      'top': top,
      'right': right,
      'bottom': bottom,
    };
    player.webViewController.evaluateJavascript(
      source: 'window.anxToolbar && window.anxToolbar.show('
          '${jsonEncode(pos)}, ${jsonEncode(config)})',
    );
  }

  static void hide({bool clearSelection = false}) {
    _active = false;
    final player = epubPlayerKey.currentState;
    if (player == null) return;
    player.webViewController.evaluateJavascript(
      source: 'window.anxToolbar && window.anxToolbar.hide()'
          '${clearSelection ? '; clearSelection()' : ''}',
    );
  }

  static Future<BookNote?> _saveNote({String? color, String? type}) async {
    final player = epubPlayerKey.currentState;
    if (player == null) return null;

    BookNote? existing;
    if (_id != null) {
      try {
        existing = await bookNoteDao.selectBookNoteById(_id!);
      } catch (_) {
        existing = null;
      }
    }
    final now = DateTime.now();
    final note = BookNote(
      id: existing?.id ?? _id,
      bookId: existing?.bookId ?? player.widget.book.id,
      content: existing?.content ?? _content,
      cfi: existing?.cfi ?? _cfi,
      chapter: existing?.chapter ?? player.chapterTitle,
      type: type ?? existing?.type ?? Prefs().annotationType,
      color: color ?? existing?.color ?? Prefs().annotationColor,
      readerNote: existing?.readerNote,
      createTime: existing?.createTime ?? now,
      updateTime: now,
    );
    if (color != null) Prefs().annotationColor = color;
    if (type != null) Prefs().annotationType = type;
    final id = await bookNoteDao.save(note);
    note.setId(id);
    _id = id;
    player.addAnnotation(note);
    return note;
  }

  static Future<void> handleAction(Map<dynamic, dynamic> data) async {
    final player = epubPlayerKey.currentState;
    final context = navigatorKey.currentContext;
    if (player == null || context == null || !_active) return;
    final action = data['action']?.toString() ?? '';

    switch (action) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: _content));
        AnxToast.show(L10n.of(context).notesPageCopied);
        hide(clearSelection: true);
        break;
      case 'search':
        hide(clearSelection: true);
        await launchUrl(
          Uri.parse('https://www.bing.com/search?q=${Uri.encodeComponent(_content)}'),
          mode: LaunchMode.externalApplication,
        );
        break;
      case 'color':
        await _saveNote(color: data['color']?.toString());
        hide(clearSelection: true);
        break;
      case 'underline':
        await _saveNote(type: 'underline');
        hide(clearSelection: true);
        break;
      case 'highlight':
        await _saveNote(type: 'highlight');
        hide(clearSelection: true);
        break;
      case 'delete':
        if (_id != null) {
          await bookNoteDao.deleteBookNoteById(_id!);
          player.removeAnnotation(_cfi);
        }
        hide(clearSelection: true);
        break;
      case 'translate':
        hide();
        await showContextMenu(
          context,
          0,
          0,
          0,
          0,
          _content,
          _cfi,
          _id,
          _footnote,
          _axis,
          contextText: _contextText,
          forceDock: true,
          openTranslation: true,
        );
        break;
      case 'note':
        await _saveNote();
        hide();
        if (!context.mounted) return;
        await showContextMenu(
          context,
          0,
          0,
          0,
          0,
          _content,
          _cfi,
          _id,
          _footnote,
          _axis,
          contextText: _contextText,
          forceDock: true,
          openNote: true,
        );
        break;
      case 'dictionary':
        hide(clearSelection: true);
        player.setLinuxLayoutMode(LinuxWebKitLayoutMode.fullscreenFlutter);
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) => DictionaryLookupBottomSheet(
            word: _content,
            bookLanguage: null,
          ),
        );
        readingPageKey.currentState?.syncLinuxLayoutMode();
        break;
      case 'narrate':
        hide(clearSelection: true);
        await audioHandler.stop();
        await TtsHandler().init(
          () => player.initTts(fromCfi: _cfi),
          player.ttsNext,
          player.ttsPrev,
        );
        await audioHandler.play();
        break;
      case 'ai':
        hide(clearSelection: true);
        final key = readingPageKey.currentState;
        if (key != null) {
          final text = _content;
          await key.showAiChat(content: text, sendImmediate: false);
          key.aiChatKey.currentState?.inputController.text = text;
        }
        break;
      case 'share':
        hide(clearSelection: true);
        player.setLinuxLayoutMode(LinuxWebKitLayoutMode.fullscreenFlutter);
        await ExcerptShareService.showShareExcerpt(
          context: context,
          bookTitle: player.book.title,
          author: player.book.author,
          excerpt: _content,
          chapter: player.chapterTitle,
        );
        readingPageKey.currentState?.syncLinuxLayoutMode();
        break;
    }
  }
}
