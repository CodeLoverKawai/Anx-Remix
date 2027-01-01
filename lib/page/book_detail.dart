import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/dao/book_note.dart';
import 'package:anx_reader/dao/reading_time.dart';
import 'package:anx_reader/enums/hint_key.dart';
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/enums/sync_trigger.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/models/tag.dart';
import 'package:anx_reader/page/book_notes_page.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/safe_refresh.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/providers/tags.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/service/statistics/book_detail_stats.dart';
import 'package:anx_reader/utils/color/hash_color.dart';
import 'package:anx_reader/utils/date/convert_seconds.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/share_file.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/bookshelf/safe_pin_dialog.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/common/color_picker_sheet.dart';
import 'package:anx_reader/widgets/common/container/filled_container.dart';
import 'package:anx_reader/widgets/common/tag_chip.dart';
import 'package:anx_reader/widgets/hint/hint_banner.dart';
import 'package:anx_reader/widgets/statistic/book_reading_chart.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

class BookDetail extends ConsumerStatefulWidget {
  const BookDetail({super.key, required this.book});

  final Book book;

  @override
  ConsumerState<BookDetail> createState() => _BookDetailState();
}

class _BookDetailState extends ConsumerState<BookDetail> {
  late double rating;
  bool isEditing = false;
  late Book _book;
  bool _isCollapsed = false;
  final TextEditingController _newTagController = TextEditingController();
  Color? _pendingTagColor;

  late Future<BookDetailStats> _statsFuture;
  int? _chartWindowDays = 30; // 14, 30, or null (All)
  bool _showAllSessions = false;

  @override
  void initState() {
    super.initState();
    rating = widget.book.rating;
    _book = widget.book;
    _statsFuture = _loadStats(_book);
  }

  Future<BookDetailStats> _loadStats(Book target) async {
    final sessions = await readingTimeDao.selectReadingTimeByBookId(target.id);
    final notes = await bookNoteDao.selectBookNotesByBookId(target.id);
    return computeBookDetailStats(
      book: target,
      sessions: sessions,
      notes: notes,
    );
  }

  Future<void> _reloadBookAndStats() async {
    try {
      final fresh = await bookDao.selectBookById(_book.id);
      if (!mounted) return;
      setState(() {
        _book = fresh;
        rating = fresh.rating;
        _statsFuture = _loadStats(fresh);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statsFuture = _loadStats(_book);
      });
    }
  }

  Future<void> _openNotesPage(int count) async {
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BookNotesPage(
          book: _book,
          numberOfNotes: count,
          isMobile: isMobile,
        ),
      ),
    );
    await _reloadBookAndStats();
  }

  Future<void> _toggleCompleted() async {
    final isCompleted = _book.readingPercentage >= 0.99;
    if (isCompleted) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reiniciar progreso'),
          content: const Text(
            '¿Quieres devolver el progreso de lectura de este libro a 0%? (Se conservará tu historial de tiempo y notas).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(L10n.of(context).commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reiniciar'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
      _book.readingPercentage = 0.0;
      _book.lastReadPosition = '';
    } else {
      _book.readingPercentage = 1.0;
    }

    await bookDao.updateBook(_book);
    Sync().syncData(SyncDirection.upload, ref, trigger: SyncTrigger.auto);
    ref.read(bookListProvider.notifier).refresh();
    await refreshSafeDependentProviders(ref);
    await _reloadBookAndStats();
    AnxToast.show(
      isCompleted ? 'Progreso reiniciado a 0%' : 'Libro marcado como terminado',
    );
  }

  Future<void> _showRereadDialog() async {
    final currentCount = Prefs().getBookRereadCount(_book.id);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Registrar relectura'),
        content: Text(
          currentCount == 0
              ? '¿Cómo quieres registrar esta relectura?'
              : 'Llevas $currentCount ${currentCount == 1 ? 'relectura' : 'relecturas'} de este libro. ¿Cómo quieres registrar una nueva?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(L10n.of(context).commonCancel),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, 'count_only'),
            child: const Text('Solo sumar +1'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'reset_and_count'),
            child: const Text('Sumar +1 y reiniciar a 0%'),
          ),
        ],
      ),
    );
    if (choice == null) return;

    final nextCount = Prefs().recordBookReread(_book.id);
    if (choice == 'reset_and_count') {
      _book.readingPercentage = 0.0;
      _book.lastReadPosition = '';
      await bookDao.updateBook(_book);
      ref.read(bookListProvider.notifier).refresh();
    }
    Sync().syncData(SyncDirection.upload, ref, trigger: SyncTrigger.auto);
    await refreshSafeDependentProviders(ref);
    await _reloadBookAndStats();
    AnxToast.show('Relectura #$nextCount registrada');
  }

  Color _parseHexColor(String hex, Color fallback) {
    try {
      final clean = hex.replaceAll('#', '');
      if (clean.length == 6) {
        return Color(int.parse('FF$clean', radix: 16));
      }
      if (clean.length == 8) {
        return Color(int.parse(clean, radix: 16));
      }
    } catch (_) {}
    return fallback;
  }

  @override
  void dispose() {
    _newTagController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    Widget buildBackground() {
      var bg = ShaderMask(
        shaderCallback: (rect) {
          return LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              colors.surface.withAlpha(200),
              colors.surface.withAlpha(150),
              colors.surface.withAlpha(10),
            ],
          ).createShader(
            Rect.fromLTRB(0, 0, rect.width, rect.height),
          );
        },
        blendMode: BlendMode.dstATop,
        child: BookCover(
          book: _book,
          height: MediaQuery.of(context).size.height * 0.8,
          width: MediaQuery.of(context).size.width,
        ),
      );
      return Transform.scale(
        scale: 1.1,
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
          child: bg,
        ),
      );
    }

    Widget buildBookBaseDetail(double width) {
      TextStyle bookTitleStyle = TextStyle(
        fontSize: 24,
        fontFamily: 'SourceHanSerif',
        fontWeight: FontWeight.bold,
        color: theme.textTheme.bodyLarge!.color,
      );
      TextStyle bookAuthorStyle = TextStyle(
        fontSize: 15,
        fontFamily: 'SourceHanSerif',
        color: theme.textTheme.bodyLarge!.color,
      );
      double top = 60;

      return SizedBox(
        height: 280 + top,
        child: Stack(
          children: [
            // background card
            Positioned(
              left: 0,
              top: 150 + top,
              child: SizedBox(
                height: 120,
                width: width,
                child: FilledContainer(
                  margin: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    children: [
                      const Spacer(),
                      // progress ring
                      Stack(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            width: 100,
                            height: 100,
                            child: CircularProgressIndicator(
                              value: _book.readingPercentage.clamp(0.0, 1.0),
                              strokeWidth: 6,
                              strokeCap: StrokeCap.round,
                              backgroundColor: Colors.grey[400],
                              valueColor: AlwaysStoppedAnimation<Color>(
                                _book.readingPercentage >= 0.99
                                    ? colors.tertiary
                                    : colors.primary,
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: Center(
                              child: Text(
                                '${(_book.readingPercentage * 100).toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // book cover
            Positioned(
              left: 20,
              top: 0 + top,
              child: GestureDetector(
                onTap: () async {
                  if (!isEditing) return;

                  FilePickerResult? result =
                      await FilePicker.platform.pickFiles(
                    type: FileType.image,
                    allowMultiple: false,
                  );

                  if (result == null || result.files.single.path == null) {
                    return;
                  }

                  File image = File(result.files.single.path!);

                  AnxLog.info('BookDetail: Image path: ${image.path}');
                  final File oldCoverImageFile = File(_book.coverFullPath);
                  if (await oldCoverImageFile.exists()) {
                    await oldCoverImageFile.delete();
                  }

                  String oldName = _book.coverPath
                      .split('-')
                      .sublist(0, _book.coverPath.split('-').length - 1)
                      .join('');
                  if (!oldName.startsWith('cover/')) {
                    oldName = 'cover/$oldName';
                  }

                  String newPath =
                      '$oldName-${DateTime.now().millisecondsSinceEpoch.toString()}.png'
                          .trim();

                  AnxLog.info('BookDetail: New path: $newPath');
                  String newFullPath = getBasePath(newPath);

                  final File newCoverImageFile = File(newFullPath);
                  await newCoverImageFile
                      .writeAsBytes(await image.readAsBytes());

                  setState(() {
                    _book.coverPath = newPath;
                    bookDao.updateBook(_book);
                    Sync().syncData(SyncDirection.upload, ref,
                        trigger: SyncTrigger.auto);
                    ref.read(bookListProvider.notifier).refresh();
                  });
                },
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withAlpha(128),
                        spreadRadius: 6,
                        blurRadius: 30,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Hero(
                    tag: _book.coverFullPath,
                    child: BookCover(book: _book, height: 230, width: 160),
                  ),
                ),
              ),
            ),
            // rating bar
            Positioned(
              left: 30,
              top: 240 + top,
              child: RatingBar.builder(
                initialRating: rating,
                minRating: 0,
                direction: Axis.horizontal,
                allowHalfRating: true,
                itemCount: 5,
                itemSize: 20,
                itemPadding: const EdgeInsets.symmetric(horizontal: 4.0),
                itemBuilder: (context, _) => const Icon(
                  Icons.star,
                  color: Colors.amber,
                ),
                onRatingUpdate: (newRating) {
                  setState(() {
                    rating = newRating;
                    _book.rating = newRating;
                    updateBookRating(_book, newRating);
                  });
                },
              ),
            ),
            // book title and author
            Positioned(
              left: 190,
              top: 5 + top,
              child: SizedBox(
                width: math.max(120, width - 190),
                height: 140,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        key: ValueKey('title_${_book.id}_${_book.title}'),
                        initialValue: _book.title,
                        enabled: isEditing,
                        style: bookTitleStyle,
                        maxLines: null,
                        minLines: 1,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isCollapsed: true,
                        ),
                        onChanged: (value) {
                          _book.title = value.replaceAll('\n', ' ');
                        },
                      ),
                      const SizedBox(height: 5),
                      TextFormField(
                        key: ValueKey('author_${_book.id}_${_book.author}'),
                        initialValue: _book.author,
                        enabled: isEditing,
                        style: bookAuthorStyle,
                        maxLines: null,
                        minLines: 1,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isCollapsed: true,
                        ),
                        onChanged: (value) {
                          _book.author = value;
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget buildEditButton() {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: HintBanner(
              hintKey: HintKey.editBookDetails,
              margin: const EdgeInsets.only(right: 10),
              child: Text(L10n.of(context).bookDetailEditHint),
            ),
          ),
          isEditing
              ? OutlinedButton(
                  child: Row(
                    children: [
                      const Icon(Icons.save),
                      const SizedBox(width: 5),
                      Text(L10n.of(context).bookDetailSave),
                    ],
                  ),
                  onPressed: () async {
                    setState(() => isEditing = false);
                    await bookDao.updateBook(_book);
                    Sync().syncData(SyncDirection.upload, ref,
                        trigger: SyncTrigger.manual);
                    ref.read(bookListProvider.notifier).refresh();
                    await _reloadBookAndStats();
                  },
                )
              : OutlinedButton(
                  child: Row(
                    children: [
                      const Icon(Icons.edit),
                      const SizedBox(width: 5),
                      Text(L10n.of(context).bookDetailEdit),
                    ],
                  ),
                  onPressed: () {
                    setState(() => isEditing = true);
                  },
                ),
        ],
      );
    }

    Widget buildBookStatistics(BookDetailStats? stats) {
      final isFinished = _book.readingPercentage >= 0.99;

      Widget kpiTile({
        required IconData icon,
        required Color color,
        required String label,
        required String value,
        String? sublabel,
      }) {
        return Container(
          constraints: const BoxConstraints(minWidth: 112),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: color),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (sublabel != null) ...[
                const SizedBox(height: 2),
                Text(
                  sublabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        );
      }

      final bestDayStr = stats?.bestDayDate != null
          ? DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag())
              .format(stats!.bestDayDate!)
          : null;

      final etaValue = isFinished
          ? 'Terminado ✓'
          : (stats?.estimatedRemainingSeconds != null
              ? '~${convertSeconds(stats!.estimatedRemainingSeconds!)}'
              : '—');

      return FilledContainer(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        child: SizedBox(
          height: 92,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              kpiTile(
                icon: Icons.schedule_rounded,
                color: colors.primary,
                label: 'Tiempo total',
                value: stats != null ? convertSeconds(stats.totalSeconds) : '…',
                sublabel: 'Libro #${_book.id}',
              ),
              const SizedBox(width: 8),
              kpiTile(
                icon: Icons.calendar_today_rounded,
                color: colors.secondary,
                label: 'Días activos',
                value: stats != null ? '${stats.activeDays}' : '…',
                sublabel: stats != null && stats.averageDaySeconds > 0
                    ? 'Prom ${convertSeconds(stats.averageDaySeconds)}/d'
                    : null,
              ),
              const SizedBox(width: 8),
              kpiTile(
                icon: Icons.hourglass_bottom_rounded,
                color: isFinished ? colors.tertiary : colors.primary,
                label: 'Restante est.',
                value: etaValue,
                sublabel: '${(_book.readingPercentage * 100).round()}% leído',
              ),
              const SizedBox(width: 8),
              kpiTile(
                icon: Icons.emoji_events_outlined,
                color: Colors.amber.shade700,
                label: 'Mejor sesión',
                value: stats != null && stats.bestDaySeconds > 0
                    ? convertSeconds(stats.bestDaySeconds)
                    : '—',
                sublabel: bestDayStr,
              ),
              const SizedBox(width: 8),
              kpiTile(
                icon: Icons.local_fire_department_rounded,
                color: Colors.deepOrange,
                label: 'Racha libro',
                value: stats != null ? '${stats.currentStreak}d' : '…',
                sublabel: stats != null ? 'Máx ${stats.longestStreak}d' : null,
              ),
              const SizedBox(width: 8),
              kpiTile(
                icon: Icons.repeat_rounded,
                color: colors.tertiary,
                label: 'Relecturas',
                value: '${Prefs().getBookRereadCount(_book.id)}x',
                sublabel: () {
                  final list = Prefs().getBookRereads(_book.id);
                  if (list.isEmpty) return 'Primera lectura';
                  return DateFormat(
                    'd MMM yy',
                    Localizations.localeOf(context).toLanguageTag(),
                  ).format(list.last);
                }(),
              ),
              const SizedBox(width: 8),
              kpiTile(
                icon: Icons.star_rounded,
                color: Colors.amber.shade600,
                label: 'Calificación',
                value: '${rating.toStringAsFixed(1)} / 5',
                sublabel: stats != null ? '${stats.notesTotal} notas' : null,
              ),
            ],
          ),
        ),
      );
    }

    Widget buildTagEditor() {
      return FilledContainer(
        width: MediaQuery.of(context).size.width,
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.all(12),
        child: AsyncSkeletonWrapper(
          asyncValue: ref.watch(bookTagEditorProvider(_book.id)),
          builder: (state, _) {
            final notifier = ref.read(bookTagEditorProvider(_book.id).notifier);
            Future<void> showTagEditDialog(Tag tag) async {
              await TagChip.showEditDialog(
                context: context,
                initialName: tag.name,
                initialColor: tag.color ?? hashColor(tag.name),
                onRename: (newName) async {
                  await ref
                      .read(tagListProvider.notifier)
                      .updateTag(tag.id, newName: newName);
                  ref.read(bookListProvider.notifier).refresh();
                  ref.invalidate(bookTagEditorProvider(_book.id));
                },
                onColorChange: (color) async {
                  await ref
                      .read(tagListProvider.notifier)
                      .updateTag(tag.id, color: color);
                  ref.read(bookListProvider.notifier).refresh();
                  ref.invalidate(bookTagEditorProvider(_book.id));
                },
                onDelete: () async {
                  await ref.read(tagListProvider.notifier).deleteTag(tag.id);
                  await notifier.detach(tag);
                  ref.read(bookListProvider.notifier).refresh();
                  ref.invalidate(bookTagEditorProvider(_book.id));
                },
              );
            }

            Future<void> toggle(Tag tag) async {
              final currentlySelected = state.isAttached(tag.id);
              if (currentlySelected) {
                await notifier.detach(tag);
              } else {
                await notifier.attachExisting(tag);
              }
              ref.read(bookListProvider.notifier).refresh();
            }

            final attachedTags =
                state.tags.where((t) => state.isAttached(t.id)).toList();

            if (!isEditing) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    L10n.of(context).tagsSectionTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  attachedTags.isEmpty
                      ? Column(
                          children: [
                            HintBanner(
                              margin: const EdgeInsets.symmetric(vertical: 8),
                              hintKey: HintKey.addTags,
                              child: Text(L10n.of(context).tagsEditHint),
                            ),
                            Text(L10n.of(context).tagsEmptyHint),
                          ],
                        )
                      : Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: attachedTags
                              .map(
                                (tag) => TagChip(
                                  label: tag.name,
                                  color: tag.color,
                                  selected: true,
                                  dense: true,
                                ),
                              )
                              .toList(),
                        ),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      L10n.of(context).tagsSectionTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Flexible(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 180),
                              child: TextField(
                                controller: _newTagController,
                                decoration: InputDecoration(
                                  hintText: L10n.of(context).tagNewPlaceholder,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 8),
                                ),
                                onChanged: (_) {
                                  setState(() {
                                    final text = _newTagController.text.trim();
                                    _pendingTagColor =
                                        text.isEmpty ? null : hashColor(text);
                                  });
                                },
                                onSubmitted: (value) async {
                                  if (value.trim().isEmpty) return;
                                  final color = _pendingTagColor ??
                                      hashColor(value.trim());
                                  await notifier.createAndAttach(
                                    value.trim(),
                                    color: color,
                                  );
                                  ref.read(bookListProvider.notifier).refresh();
                                  _newTagController.clear();
                                  _pendingTagColor = null;
                                  setState(() {});
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Builder(builder: (context) {
                            final currentText = _newTagController.text.trim();
                            final defaultColor = _pendingTagColor ??
                                (currentText.isEmpty
                                    ? hashColor('tag')
                                    : hashColor(currentText));
                            return IconButton(
                              tooltip: L10n.of(context).tagColorTooltip,
                              icon: Icon(Icons.circle, color: defaultColor),
                              onPressed: currentText.isEmpty
                                  ? null
                                  : () async {
                                      final picked = await showRgbColorPicker(
                                        context: context,
                                        initialColor: defaultColor,
                                        allowAlpha: false,
                                      );
                                      if (picked != null) {
                                        setState(() {
                                          _pendingTagColor = picked;
                                        });
                                      }
                                    },
                            );
                          }),
                          const SizedBox(width: 4),
                          OutlinedButton(
                            onPressed: () async {
                              final value = _newTagController.text.trim();
                              if (value.isEmpty) return;
                              final color =
                                  _pendingTagColor ?? hashColor(value);
                              await notifier.createAndAttach(value,
                                  color: color);
                              ref.read(bookListProvider.notifier).refresh();
                              _newTagController.clear();
                              _pendingTagColor = null;
                              setState(() {});
                            },
                            child: Text(L10n.of(context).tagAddButton),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (state.tags.isNotEmpty)
                  HintBanner(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    hintKey: HintKey.editOrRemoveTags,
                    child: Text(L10n.of(context).tagsEditOrRemoveHint),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: state.tags
                      .map((tag) => TagChip(
                            label: tag.name,
                            color: tag.color,
                            selected: state.isAttached(tag.id),
                            onTap: () => toggle(tag),
                            onLongPress: () => showTagEditDialog(tag),
                            dense: false,
                          ))
                      .toList(),
                ),
              ],
            );
          },
        ),
      );
    }

    Widget buildActivityCard(BookDetailStats stats) {
      final chartData = buildBookChartSeries(
        dailySeries: stats.dailySeries,
        days: _chartWindowDays,
      );
      final sessionsDesc = stats.dailySeries.reversed.toList();
      final visibleSessions = _showAllSessions
          ? sessionsDesc
          : sessionsDesc.take(8).toList();
      final maxSessionSecs = math.max(1, stats.bestDaySeconds);

      Widget rangeChip(String label, int? days) {
        final selected = _chartWindowDays == days;
        return ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 12)),
          selected: selected,
          visualDensity: VisualDensity.compact,
          onSelected: (_) => setState(() => _chartWindowDays = days),
        );
      }

      return FilledContainer(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.show_chart_rounded,
                    size: 20, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Actividad de lectura',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 4,
                  children: [
                    rangeChip('14d', 14),
                    rangeChip('30d', 30),
                    rangeChip('Todo', null),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (chartData.dates.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'Aún no hay sesiones registradas para este libro.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else ...[
              SizedBox(
                height: 135,
                child: BookReadingChart(
                  cumulativeValues: chartData.cumulative,
                  dailySeconds: chartData.daily,
                  dates: chartData.dates,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Historial de sesiones (${sessionsDesc.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              ...visibleSessions.map((pt) {
                final dateLabel = DateFormat('yyyy-MM-dd').format(pt.date);
                final frac = (pt.seconds / maxSessionSecs).clamp(0.05, 1.0);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 88,
                        child: Text(
                          dateLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: frac,
                            minHeight: 7,
                            backgroundColor: colors.surfaceContainerHighest,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 64,
                        child: Text(
                          convertSeconds(pt.seconds),
                          textAlign: TextAlign.end,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              if (sessionsDesc.length > 8)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () =>
                        setState(() => _showAllSessions = !_showAllSessions),
                    child: Text(
                      _showAllSessions
                          ? 'Mostrar menos'
                          : 'Ver todas (${sessionsDesc.length})',
                    ),
                  ),
                ),
            ],
          ],
        ),
      );
    }

    Widget buildNotesPreviewCard(BookDetailStats stats) {
      final topColors = stats.noteColorCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      return FilledContainer(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.sticky_note_2_outlined,
                    size: 20, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Notas y resaltados (${stats.notesTotal})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (stats.notesTotal > 0)
                  TextButton(
                    onPressed: () => _openNotesPage(stats.notesTotal),
                    child: const Text('Ver todas'),
                  ),
              ],
            ),
            if (stats.notesTotal == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Todavía no tienes subrayados ni notas en este libro.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('${stats.highlightsCount} subrayados',
                        style: const TextStyle(fontSize: 12)),
                  ),
                  if (stats.notesWithCommentCount > 0)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text('${stats.notesWithCommentCount} con nota',
                          style: const TextStyle(fontSize: 12)),
                    ),
                  if (stats.bookmarksCount > 0)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text('${stats.bookmarksCount} marcadores',
                          style: const TextStyle(fontSize: 12)),
                    ),
                  ...topColors.take(5).map((e) => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: _parseHexColor(e.key, colors.primary),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${e.value}',
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
                      )),
                ],
              ),
              if (stats.recentNotes.isNotEmpty) ...[
                const SizedBox(height: 10),
                ...stats.recentNotes.map((BookNote note) {
                  final accent = _parseHexColor(note.color, colors.primary);
                  final quote = note.content.trim().isNotEmpty
                      ? note.content.trim()
                      : (note.readerNote ?? '').trim();
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest
                          .withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border(
                        left: BorderSide(color: accent, width: 3.5),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          quote,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                        if (note.readerNote != null &&
                            note.readerNote!.trim().isNotEmpty &&
                            note.content.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            note.readerNote!.trim(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                        if (note.chapter.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            note.chapter.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ],
          ],
        ),
      );
    }

    Widget buildMoreDetail(BookDetailStats? stats) {
      String formatFileSize(int bytes) {
        if (bytes <= 0) return '0 B';
        const units = ['B', 'KB', 'MB', 'GB'];
        final i = (math.log(bytes) / math.log(1024))
            .floor()
            .clamp(0, units.length - 1);
        return '${(bytes / math.pow(1024, i)).toStringAsFixed(2)} ${units[i]}';
      }

      String fileFormat() {
        final ext = p.extension(_book.filePath).replaceFirst('.', '').trim();
        return ext.isEmpty ? 'N/A' : ext.toUpperCase();
      }

      String fileSizeLabel() {
        try {
          if (_book.fileFullPath.isEmpty) return 'N/A';
          final f = File(_book.fileFullPath);
          if (!f.existsSync()) return 'Solo en la nube';
          return formatFileSize(f.lengthSync());
        } catch (_) {
          return 'N/A';
        }
      }

      final isInSafe = Prefs().isBookInSafe(_book.id);

      Widget metadataRow(IconData icon, String label, String value) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(icon, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Text(
                '$label: ',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Expanded(
                child: Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledContainer(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Información del libro',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                metadataRow(
                    Icons.description_outlined, 'Formato', fileFormat()),
                metadataRow(Icons.storage_outlined, 'Tamaño', fileSizeLabel()),
                metadataRow(
                  isInSafe ? Icons.lock : Icons.menu_book_outlined,
                  'Ubicación',
                  isInSafe ? 'Búnker' : 'Estantería principal',
                ),
                metadataRow(
                  Icons.file_download_outlined,
                  'Importado',
                  _book.createTime.toString().substring(0, 10),
                ),
                if (stats?.firstReadDate != null)
                  metadataRow(
                    Icons.play_arrow_outlined,
                    'Primera lectura',
                    DateFormat('yyyy-MM-dd').format(stats!.firstReadDate!),
                  ),
                metadataRow(
                  Icons.history_rounded,
                  'Última lectura',
                  _book.updateTime.toString().substring(0, 10),
                ),
                if (isEditing ||
                    (_book.description != null &&
                        _book.description!.trim().isNotEmpty)) ...[
                  const Divider(height: 20),
                  Text(
                    'Descripción',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (isEditing)
                    TextFormField(
                      initialValue: _book.description ?? '',
                      maxLines: 5,
                      minLines: 2,
                      decoration: const InputDecoration(
                        hintText: 'Agrega una sinopsis o notas del libro...',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (value) {
                        _book.description = value;
                      },
                    )
                  else
                    SelectableText(
                      _book.description!.trim(),
                      style: theme.textTheme.bodyMedium,
                    ),
                ],
              ],
            ),
          ),
          if (stats != null) ...[
            const SizedBox(height: 12),
            buildActivityCard(stats),
            const SizedBox(height: 12),
            Builder(builder: (_) {
              final rereads = Prefs().getBookRereads(_book.id);
              if (rereads.isEmpty) return const SizedBox.shrink();

              int? avgIntervalDays;
              if (rereads.length >= 2) {
                var totalGap = 0;
                for (var i = 1; i < rereads.length; i++) {
                  totalGap += rereads[i].difference(rereads[i - 1]).inDays;
                }
                avgIntervalDays = (totalGap / (rereads.length - 1)).round();
              }
              final totalReads = rereads.length +
                  (_book.readingPercentage >= 0.99 ? 1 : 0);

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: FilledContainer(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.repeat_rounded,
                              size: 20, color: colors.tertiary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Historial de relecturas (${rereads.length}x)',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _showRereadDialog,
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('+1'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              '$totalReads lecturas totales',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          if (avgIntervalDays != null)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                'Cada ~$avgIntervalDays días',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...List.generate(rereads.length, (i) {
                        final revIndex = rereads.length - 1 - i;
                        final dt = rereads[revIndex];
                        final dateStr = DateFormat('yyyy-MM-dd').format(dt);
                        return Row(
                          children: [
                            Text(
                              'Relectura #${revIndex + 1}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              dateStr,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              iconSize: 16,
                              tooltip: 'Eliminar registro',
                              onPressed: () async {
                                Prefs().removeBookRereadAt(_book.id, revIndex);
                                Sync().syncData(SyncDirection.upload, ref,
                                    trigger: SyncTrigger.auto);
                                await refreshSafeDependentProviders(ref);
                                if (mounted) setState(() {});
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        );
                      }),
                    ],
                  ),
                ),
              );
            }),
            buildNotesPreviewCard(stats),
          ],
        ],
      );
    }

    Widget buildQuickActions(BookDetailStats? stats) {
      final isInSafe = Prefs().isBookInSafe(_book.id);
      final isFinished = _book.readingPercentage >= 0.99;
      final notesCount = stats?.notesTotal ?? 0;

      return Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () async {
                await pushToReadingPage(ref, context, _book);
                await _reloadBookAndStats();
              },
              icon: const Icon(Icons.menu_book_rounded, size: 18),
              label: const Text('Leer'),
            ),
            if (notesCount > 0)
              OutlinedButton.icon(
                onPressed: () => _openNotesPage(notesCount),
                icon: const Icon(Icons.sticky_note_2_outlined, size: 18),
                label: Text('Notas ($notesCount)'),
              ),
            OutlinedButton.icon(
              onPressed: _toggleCompleted,
              icon: Icon(
                isFinished
                    ? Icons.restart_alt_rounded
                    : Icons.check_circle_outline_rounded,
                size: 18,
              ),
              label: Text(isFinished ? 'Reiniciar' : 'Terminado'),
            ),
            OutlinedButton.icon(
              onPressed: _showRereadDialog,
              icon: const Icon(Icons.repeat_rounded, size: 18),
              label: Text(() {
                final count = Prefs().getBookRereadCount(_book.id);
                return count > 0 ? 'Releer (${count}x)' : 'Releer';
              }()),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                if (isInSafe) {
                  Prefs().removeBooksFromSafe([_book.id]);
                  await refreshSafeDependentProviders(ref);
                  if (mounted) setState(() {});
                  AnxToast.show('Libro devuelto a la estantería');
                } else {
                  final ready = await ensureSafePinConfigured(context);
                  if (!ready) return;
                  Prefs().addBooksToSafe([_book.id]);
                  await refreshSafeDependentProviders(ref);
                  if (mounted) setState(() {});
                  AnxToast.show('Libro movido al Búnker');
                }
              },
              icon: Icon(
                isInSafe ? Icons.lock_open : Icons.lock_outline,
                size: 18,
              ),
              label: Text(
                isInSafe ? 'Sacar del Búnker' : 'Mover al Búnker',
              ),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final ext = p.extension(_book.filePath).replaceFirst('.', '');
                await shareFile(
                  title: ext.isEmpty ? _book.title : '${_book.title}.$ext',
                  filePath: _book.fileFullPath,
                );
              },
              icon: const Icon(Icons.share_outlined, size: 18),
              label: Text(L10n.of(context).shareFile),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: FutureBuilder<BookDetailStats>(
        future: _statsFuture,
        builder: (context, snapshot) {
          final stats = snapshot.data;
          return NotificationListener<ScrollNotification>(
            onNotification: (ScrollNotification notification) {
              if (notification is ScrollUpdateNotification) {
                final collapsed = notification.metrics.pixels > 0;
                if (collapsed != _isCollapsed) {
                  setState(() => _isCollapsed = collapsed);
                }
              }
              return false;
            },
            child: Stack(
              children: [
                buildBackground(),
                CustomScrollView(
                  slivers: [
                    SliverAppBar(
                      expandedHeight: 0,
                      pinned: true,
                      stretch: true,
                      backgroundColor: _isCollapsed
                          ? colors.surface.withAlpha(80)
                          : Colors.transparent,
                      title: AnimatedOpacity(
                        opacity: _isCollapsed ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 300),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _book.title,
                            style: const TextStyle(fontSize: 16),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      centerTitle: true,
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            if (constraints.maxWidth > 680) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 1,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        buildBookBaseDetail(
                                            constraints.maxWidth / 2 - 20),
                                        buildQuickActions(stats),
                                        buildTagEditor(),
                                        buildEditButton(),
                                        const SizedBox(height: 8),
                                        buildBookStatistics(stats),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 20),
                                  Expanded(
                                    flex: 1,
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                          top: 20, bottom: 20),
                                      child: buildMoreDetail(stats),
                                    ),
                                  ),
                                ],
                              );
                            } else {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  buildBookBaseDetail(constraints.maxWidth),
                                  buildQuickActions(stats),
                                  buildTagEditor(),
                                  buildEditButton(),
                                  const SizedBox(height: 8),
                                  buildBookStatistics(stats),
                                  const SizedBox(height: 12),
                                  buildMoreDetail(stats),
                                ],
                              );
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
