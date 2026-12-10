import 'dart:io';

import 'package:anx_reader/main.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/show_loading.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

Future<void> shareFile({
  File? file,
  String? filePath,
  String? title,
}) async {
  if (filePath == null && file == null) {
    return;
  }
  final resolvedPath = filePath ?? file?.path;
  if (resolvedPath == null || resolvedPath.isEmpty) {
    return;
  }

  final fileName = p.basename(resolvedPath);

  if (AnxPlatform.isLinux) {
    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: title ?? fileName,
      fileName: fileName,
    );
    if (outputPath != null && outputPath.isNotEmpty) {
      await File(resolvedPath).copy(outputPath);
      AnxToast.show(outputPath);
    }
    return;
  }

  showLoading();
  try {
    final box = navigatorKey.currentContext?.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(ShareParams(
      title: title ?? fileName,
      files: [XFile(resolvedPath)],
      sharePositionOrigin: box != null
          ? box.localToGlobal(Offset.zero) & box.size
          : null,
    ));
  } finally {
    SmartDialog.dismiss();
  }
}
