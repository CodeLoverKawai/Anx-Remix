import 'package:anx_reader/main.dart';
import 'package:flutter/material.dart';

/// Lightweight bilingual helper (Spanish / English fallback) for dashboard tiles.
String tileStr(
  BuildContext? context, {
  required String es,
  required String en,
}) {
  final ctx = context ?? navigatorKey.currentContext;
  if (ctx == null) return es;
  final lang = Localizations.maybeLocaleOf(ctx)?.languageCode ?? 'es';
  return lang == 'es' ? es : en;
}
