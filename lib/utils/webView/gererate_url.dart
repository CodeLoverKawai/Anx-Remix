import 'dart:convert';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/models/book_style.dart';
import 'package:anx_reader/models/read_theme.dart';
import 'package:anx_reader/service/book_player/book_player_server.dart';
import 'package:anx_reader/utils/js/convert_dart_color_to_js.dart';
import 'package:anx_reader/utils/platform_utils.dart';

const String _envFoliateUrl = String.fromEnvironment('ANX_FOLIATE_URL');

/// Resolves the `foliate-js` entry HTML URL for Web or native local server.
/// On Web, `--dart-define=ANX_FOLIATE_URL=...` overrides the default
/// `assets://./foliate/index.html` scheme used by embedded hosts.
String resolveFoliateIndexUrl({
  required bool isWeb,
  required int serverPort,
  String envFoliateUrl = _envFoliateUrl,
}) {
  if (isWeb) {
    final trimmed = envFoliateUrl.trim();
    return trimmed.isNotEmpty ? trimmed : 'assets://./foliate/index.html';
  }
  return 'http://127.0.0.1:$serverPort/foliate-js/index.html';
}

String generateUrl(
  String url,
  String cfi, {
  BookStyle? bookStyle,
  int? textIndent,
  String? textColor,
  String? fontName,
  String? fontPath,
  String? backgroundColor,
  bool? importing,
  bool isDarkMode = false,
}) {
  String indexHtmlPath = resolveFoliateIndexUrl(
    isWeb: AnxPlatform.isWeb,
    serverPort: Server().port,
  );

  ReadTheme readTheme = Prefs().readTheme;
  bookStyle ??= Prefs().bookStyle;
  textColor ??= readTheme.textColor;
  fontName ??= Prefs().font.name;
  fontPath ??= Prefs().font.path;
  backgroundColor ??= readTheme.backgroundColor;
  importing ??= false;

  textColor = convertDartColorToJs(textColor);
  backgroundColor = convertDartColorToJs(backgroundColor);

  // Get effective background image URL using the new method
  String bgimgUrl = Prefs().bgimg.getEffectiveUrl(
        isDarkMode: isDarkMode,
        autoAdjust: Prefs().autoAdjustReadingTheme,
      );
  // const importing = $importing
  // const url = '${replaceSingleQuote(url)}'
  // let initialCfi = '${replaceSingleQuote(cfi)}'
  // let style = {
  //     fontSize: ${bookStyle.fontSize},
  //     fontName: '${replaceSingleQuote(fontName)}',
  //     fontPath: '${replaceSingleQuote(fontPath)}',
  //     fontWeight: ${bookStyle.fontWeight},
  //     letterSpacing: ${bookStyle.letterSpacing},
  //     spacing: ${bookStyle.lineHeight},
  //     paragraphSpacing: ${bookStyle.paragraphSpacing},
  //     textIndent: ${bookStyle.indent},
  //     fontColor: '#$textColor',
  //     backgroundColor: '#$backgroundColor',
  //     topMargin: ${bookStyle.topMargin},
  //     bottomMargin: ${bookStyle.bottomMargin},
  //     sideMargin: ${bookStyle.sideMargin},
  //     justify: true,
  //     hyphenate: true,
  //     pageTurnStyle: '${Prefs().pageTurnStyle.name}',
  //     maxColumnCount: ${bookStyle.maxColumnCount},
  // }

  // let readingRules = {
  //   convertChineseMode: '${Prefs().readingRules.convertChineseMode.name}',
  //   bionicReadingMode: ${Prefs().readingRules.bionicReading},
  // }

  Map<String, dynamic> style = {
    'fontSize': bookStyle.fontSize,
    'fontName': fontName,
    'fontPath': fontPath,
    'fontWeight': bookStyle.fontWeight,
    'letterSpacing': bookStyle.letterSpacing,
    'spacing': bookStyle.lineHeight,
    'paragraphSpacing': bookStyle.paragraphSpacing,
    'textIndent': bookStyle.indent,
    'fontColor': '#$textColor',
    'backgroundColor': '#$backgroundColor',
    'topMargin': bookStyle.topMargin,
    'bottomMargin': bookStyle.bottomMargin,
    'sideMargin': bookStyle.sideMargin,
    'justify': true,
    'hyphenate': false,
    'pageTurnStyle': Prefs().pageTurnStyle.name,
    'maxColumnCount': bookStyle.maxColumnCount,
    'columnThreshold': bookStyle.columnThreshold,
    'writingMode': Prefs().writingMode.code,
    'textAlign': Prefs().textAlignment.code,
    'backgroundImage': bgimgUrl,
    'bgimgBlur': Prefs().bgimg.blur,
    'bgimgOpacity': Prefs().bgimg.opacity,
    'bgimgFit': Prefs().bgimgFit.code,
    'allowScript': Prefs().enableJsForEpub,
    'customCSS': Prefs().customCSS,
    'customCSSEnabled': Prefs().customCSSEnabled,
    'useBookStyles': Prefs().useBookStyles,
    'headingFontSize': bookStyle.headingFontSize,
    'codeHighlightTheme': Prefs().codeHighlightTheme.code,
    'ttsHighlightColor': Prefs().ttsHighlightColor,
    'ttsHighlightOpacity': Prefs().ttsHighlightOpacity,
  };

  Map<String, dynamic> readingRules = {
    'convertChineseMode': Prefs().readingRules.convertChineseMode.name,
    'bionicReadingMode': Prefs().readingRules.bionicReading,
  };

  Map<String, dynamic> params = {
    'importing': importing,
    'url': url,
    'initialCfi': cfi,
    'style': style,
    'readingRules': readingRules,
  };

  String query = '';

  for (var key in params.keys) {
    query += '$key=${Uri.encodeComponent(jsonEncode(params[key]))}&';
  }
  //remove last &
  query = query.substring(0, query.length - 1);

  // query += 'importing=$importing';
  // query += '&url=$url';
  // query += '&initialCfi=$cfi';
  // query += '&style=$style';
  // query += '&readingRules=$readingRules';
  // query += '&style=$style';
  // query += '&readingRules=$readingRules';

  final uri = '$indexHtmlPath?$query';

  return uri;
}
