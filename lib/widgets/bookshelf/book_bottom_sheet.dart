import 'dart:io';
import 'dart:math';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/enums/hint_key.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/book_detail.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/safe_refresh.dart';
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/providers/sync_status.dart';
import 'package:anx_reader/service/convert_to_epub/md/convert_from_md.dart';
import 'package:anx_reader/service/convert_to_epub/md/convert_from_md_zip.dart';
import 'package:anx_reader/service/convert_to_epub/txt/convert_from_txt.dart';
import 'package:anx_reader/service/md5_service.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/service/web_bridge.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/share_file.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/bookshelf/safe_pin_dialog.dart';
import 'package:anx_reader/widgets/delete_confirm.dart';
import 'package:anx_reader/widgets/icon_and_text.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:icons_plus/icons_plus.dart';
import 'package:path/path.dart' as p;

class BookBottomSheet extends ConsumerWidget {
  const BookBottomSheet({
    super.key,
    required this.book,
    this.onEnterSelectionMode,
    this.onSafeStatusChanged,
  });

  final Book book;
  final VoidCallback? onEnterSelectionMode;
  final VoidCallback? onSafeStatusChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> handleDelete(BuildContext context) async {
      Navigator.pop(context);
      if (AnxPlatform.isWeb) {
        WebBridge.deleteBook(book);
        BookDao.webBooks.removeWhere((b) => b.id == book.id || b.filePath == book.filePath);
        ref.read(bookListProvider.notifier).refresh();
        return;
      }
      await bookDao.updateBook(Book(
        id: book.id,
        title: book.title,
        coverPath: book.coverPath,
        filePath: book.filePath,
        lastReadPosition: book.lastReadPosition,
        readingPercentage: book.readingPercentage,
        author: book.author,
        isDeleted: true,
        description: book.description,
        rating: book.rating,
        md5: book.md5,
        createTime: book.createTime,
        updateTime: DateTime.now(),
      ));
      ref.read(bookListProvider.notifier).refresh();
      if (!AnxPlatform.isWeb && book.fileFullPath.isNotEmpty && File(book.fileFullPath).existsSync()) {
        try {
          File(book.fileFullPath).deleteSync();
        } catch (_) {}
      }
      if (!AnxPlatform.isWeb && book.coverFullPath.isNotEmpty && File(book.coverFullPath).existsSync()) {
        try {
          File(book.coverFullPath).deleteSync();
        } catch (_) {}
      }
    }

    void handleDetail(BuildContext context) {
      Navigator.pop(context);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => BookDetail(book: book),
        ),
      );
    }

    void handleUpload(BuildContext context) {
      Future<void> core() async {
        await ref.read(syncProvider.notifier).releaseBook(book);
        ref.read(syncStatusProvider.notifier).refresh();
      }

      if (Prefs().shouldShowHint(HintKey.releaseLocalSpace)) {
        SmartDialog.show(
          builder: (context) => AlertDialog(
            title: Text(L10n.of(context).bookSyncStatusReleaseSpaceDialogTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(L10n.of(context).bookSyncStatusReleaseSpaceDialogContent),
                Row(
                  children: [
                    StatefulBuilder(builder: (context, setState) {
                      return Checkbox(
                          value: !Prefs()
                              .shouldShowHint(HintKey.releaseLocalSpace),
                          onChanged: (value) {
                            value = !(value ?? false);
                            Prefs()
                                .setShowHint(HintKey.releaseLocalSpace, value);
                            setState(() {});
                          });
                    }),
                    Text(L10n.of(context).bookSyncStatusDoNotShowAgain),
                  ],
                )
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  SmartDialog.dismiss();
                },
                child: Text(L10n.of(context).commonCancel),
              ),
              TextButton(
                onPressed: () {
                  SmartDialog.dismiss();
                  core();
                },
                child: Text(L10n.of(context).commonConfirm),
              ),
            ],
          ),
        );
      } else {
        ref.read(syncProvider.notifier).releaseBook(book);
      }
    }

    Future<void> handleShare() async {
      await shareFile(
        title: '${book.title}.${book.filePath.split('.').last}',
        filePath: book.fileFullPath,
      );
    }

    String formatSize(int bytes) {
      if (bytes <= 0) return '0 B';
      const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
      var i = (log(bytes) / log(1024)).floor();
      return '${(bytes / pow(1024, i)).toStringAsFixed(2)} ${suffixes[i]}';
    }

    Future<void> handleReplace(BuildContext context) async {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );

      if (result == null) return;
      PlatformFile newFile = result.files.first;
      String extension =
          p.extension(newFile.name).replaceAll('.', '').toLowerCase();
      if (!allowBookExtensions.contains(extension)) {
        AnxToast.show(
            L10n.of(context).bookBottomSheetUnsupportedFileFormat(extension));
        return;
      }

      File newFileObj = File(newFile.path!);

      if (!context.mounted) return;

      int newSize = await newFileObj.length();
      int oldSize = 0;
      if (await File(book.fileFullPath).exists()) {
        oldSize = await File(book.fileFullPath).length();
      }

      bool? confirm = await SmartDialog.show(
        builder: (context) => AlertDialog(
          title: Text(L10n.of(context).commonAttention),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(L10n.of(context)
                  .bookBottomSheetOriginalFileSize(formatSize(oldSize))),
              Text(L10n.of(context)
                  .bookBottomSheetNewFileSize(formatSize(newSize))),
              const SizedBox(height: 10),
              Text(
                L10n.of(context).bookBottomSheetReplaceWarning,
                style: const TextStyle(color: Colors.red),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                SmartDialog.dismiss(result: false);
              },
              child: Text(L10n.of(context).commonCancel),
            ),
            TextButton(
              onPressed: () {
                SmartDialog.dismiss(result: true);
              },
              child: Text(L10n.of(context).commonConfirm),
            ),
          ],
        ),
      );

      if (confirm != true) return;

      try {
        String extension = p.extension(newFile.name);
        File fileToProcess = newFileObj;

        // Convert TXT / Markdown / Markdown ZIP to EPUB if needed
        final lowerExt = extension.toLowerCase();
        if (lowerExt == '.txt') {
          fileToProcess = await convertFromTxt(newFileObj);
          extension = '.epub';
        } else if (lowerExt == '.md' || lowerExt == '.markdown') {
          fileToProcess = await convertFromMd(newFileObj);
          extension = '.epub';
        } else if (lowerExt == '.zip') {
          fileToProcess = await convertFromMdZip(newFileObj);
          extension = '.epub';
        }

        String title = book.title;
        String nameWithoutExtension =
            '${title.length > 20 ? title.substring(0, 20) : title}-${DateTime.now().millisecondsSinceEpoch}'
                .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
                .replaceAll('\n', '')
                .replaceAll('\r', '')
                .trim();
        String newFileName = '$nameWithoutExtension$extension';
        String newRelativePath = 'file/$newFileName';
        String newDestPath = getBasePath(newRelativePath);

        // Copy new file
        await fileToProcess.copy(newDestPath);

        // Calculate MD5
        String? newMd5 = await MD5Service.calculateFileMd5(newDestPath);

        // Update DB
        await bookDao.updateBook(book.copyWith(
          filePath: newRelativePath,
          md5: newMd5,
          updateTime: DateTime.now(),
        ));

        // Delete old file if path is different
        if (book.fileFullPath != newDestPath) {
          final oldFile = File(book.fileFullPath);
          if (await oldFile.exists()) {
            await oldFile.delete();
          }
        }

        // Clean up temporary file if TXT conversion happened
        if (fileToProcess != newFileObj) {
          if (await fileToProcess.exists()) {
            await fileToProcess.delete();
          }
        }

        ref.read(bookListProvider.notifier).refresh();
        if (context.mounted) Navigator.pop(context);

        if (Prefs().webdavStatus) {
          ref.read(syncProvider.notifier).syncData(SyncDirection.upload, ref);
        }
      } catch (e) {
        AnxToast.show(
            L10n.of(context).bookBottomSheetReplaceFailed(e.toString()));
      }
    }

    Future<void> handleExport(BuildContext context) async {
      if (book.fileFullPath.isEmpty || !File(book.fileFullPath).existsSync()) {
        AnxToast.show(L10n.of(context).bookDeleted);
        return;
      }

      final ext = p.extension(book.fileFullPath).replaceAll('.', '');
      final sanitizedTitle = book.title
          .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
          .replaceAll('\n', '')
          .replaceAll('\r', '')
          .trim();
      final defaultFileName = '$sanitizedTitle.$ext';

      try {
        final savePath = await FilePicker.platform.saveFile(
          dialogTitle: L10n.of(context).exportAndImportExport,
          fileName: defaultFileName,
          type: FileType.any,
        );

        if (savePath != null && savePath.isNotEmpty) {
          final targetPath = p.extension(savePath).isEmpty ? '$savePath.$ext' : savePath;
          await File(book.fileFullPath).copy(targetPath);
          AnxToast.show(L10n.of(context).exportTo(targetPath));
        }
      } catch (e) {
        AnxToast.show(e.toString());
      }
    }

    final isInSafe = Prefs().isBookInSafe(book.id);

    Future<void> handleToggleSafe(BuildContext context) async {
      if (isInSafe) {
        Prefs().removeBooksFromSafe([book.id]);
        await refreshSafeDependentProviders(ref);
        onSafeStatusChanged?.call();
        if (context.mounted) Navigator.pop(context);
        AnxToast.show('Libro devuelto a la estantería');
      } else {
        final ready = await ensureSafePinConfigured(context);
        if (!ready) return;
        Prefs().addBooksToSafe([book.id]);
        await refreshSafeDependentProviders(ref);
        onSafeStatusChanged?.call();
        if (context.mounted) Navigator.pop(context);
        AnxToast.show('Libro movido al Búnker');
      }
    }

    final actions = [
      if (onEnterSelectionMode != null)
        {
          "icon": Icons.checklist_rounded,
          "text": 'Seleccionar',
          "onTap": () {
            Navigator.pop(context);
            onEnterSelectionMode!.call();
          }
        },
      {
        "icon": isInSafe ? Icons.lock_open : Icons.lock_outline,
        "text": isInSafe ? 'Sacar del Búnker' : 'Mover al Búnker',
        "onTap": () => handleToggleSafe(context),
      },
      {
        "icon": Icons.visibility_off,
        "text": L10n.of(context).readIncognito,
        "onTap": () {
          Navigator.pop(context);
          pushToReadingPage(ref, context, book, isIncognito: true);
        }
      },
      {
        "icon": EvaIcons.download,
        "text": L10n.of(context).exportAndImportExport,
        "onTap": () => handleExport(context)
      },
      {
        "icon": EvaIcons.share,
        "text": L10n.of(context).shareFile,
        "onTap": () => handleShare()
      },
      {
        "icon": EvaIcons.refresh,
        "text": L10n.of(context).bookBottomSheetReplaceFile,
        "onTap": () => handleReplace(context)
      },
      {
        "icon": EvaIcons.cloud_upload,
        "text": L10n.of(context).bookSyncStatusReleaseSpace,
        "onTap": () => handleUpload(context)
      },
      {
        "icon": EvaIcons.more_vertical,
        "text": L10n.of(context).notesPageDetail,
        "onTap": () => handleDetail(context)
      },
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      height: 100,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          BookCover(book: book, width: 40),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              child: Text(book.title,
                  style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => handleDetail(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: IconAndText(
                icon: const Icon(Icons.info_outline),
                text: L10n.of(context).notesPageDetail,
              ),
            ),
          ),
          const SizedBox(width: 4),
          DeleteConfirm(
            delete: () {
              handleDelete(context);
            },
            deleteIcon: IconAndText(
              icon: const Icon(EvaIcons.trash),
              text: L10n.of(context).commonDelete,
            ),
            confirmIcon: IconAndText(
              icon: const Icon(
                EvaIcons.checkmark_circle_2,
                color: Colors.red,
              ),
              text: L10n.of(context).commonConfirm,
            ),
          ),
          PopupMenuButton(
              itemBuilder: (context) {
                return actions.map((action) {
                  return PopupMenuItem(
                      onTap: () {
                        (action["onTap"] as Function())();
                      },
                      child: Row(
                        children: [
                          Icon(action["icon"] as IconData),
                          const SizedBox(width: 8),
                          Text(action["text"] as String),
                        ],
                      ));
                }).toList();
              },
              child: IconAndText(
                icon: const Icon(EvaIcons.more_vertical),
                text: L10n.of(context).more,
              ))
        ],
      ),
    );
  }
}
