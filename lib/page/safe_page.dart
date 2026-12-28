import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/enums/sort_field.dart';
import 'package:anx_reader/enums/sort_order.dart';
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/home_page/statistics_page.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/current_reading.dart';
import 'package:anx_reader/providers/safe_refresh.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/service/convert_to_epub/md/md_image_resolver.dart';
import 'package:anx_reader/utils/get_path/get_temp_dir.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/bookshelf/book_item.dart';
import 'package:anx_reader/widgets/bookshelf/safe_pin_dialog.dart';
import 'package:anx_reader/widgets/common/anx_segmented_button.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:icons_plus/icons_plus.dart';
import 'package:path/path.dart' as p;

class SafePage extends ConsumerStatefulWidget {
  const SafePage({super.key});

  @override
  ConsumerState<SafePage> createState() => _SafePageState();
}

class _SafePageState extends ConsumerState<SafePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController =
      TabController(length: 2, vsync: this);
  ProviderContainer? _container;
  List<Book> _safeBooks = [];
  bool _loading = true;
  bool _dragging = false;
  bool _biometricsSupported = false;
  bool _isSelectionMode = false;
  final Set<int> _selectedBookIds = {};
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    BunkerScope.isActive = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_container != null) {
        invalidateBunkerStatsProviders(_container!);
      }
    });
    _loadSafeBooks();
    _checkBiometrics();
  }

  Future<void> _checkBiometrics() async {
    final supported = await canUseBunkerBiometrics();
    if (!mounted) return;
    setState(() {
      _biometricsSupported = supported;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container = ProviderScope.containerOf(context, listen: false);
  }

  @override
  void dispose() {
    BunkerScope.isActive = false;
    final container = _container;
    if (container != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        invalidateBunkerStatsProviders(container);
      });
    }
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadSafeBooks() async {
    final allBooks = await bookDao.selectNotDeleteBooks();
    final safeIds = Prefs().safeBookIds;
    final filtered = allBooks.where((b) => safeIds.contains(b.id)).toList();
    final sorted = ref.read(bookListProvider.notifier).sortBooks(filtered);

    if (!mounted) return;
    setState(() {
      _safeBooks = sorted;
      _loading = false;
      _selectedBookIds.removeWhere((id) => !safeIds.contains(id));
      if (_selectedBookIds.isEmpty) {
        _isSelectionMode = false;
      }
    });
  }

  Future<File> _copyToTempFile({
    required String sourcePath,
    required String fileName,
  }) async {
    final tempDir = await getAnxTempDir();
    final targetPath = p.join(tempDir.path, fileName);
    final targetFile = File(targetPath);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    final copied = await File(sourcePath).copy(targetPath);
    final ext = p.extension(fileName).toLowerCase();
    if (ext == '.md' || ext == '.markdown') {
      registerMarkdownSourceDir(copied.path, p.dirname(sourcePath));
    }
    return copied;
  }

  Future<void> _importBooksDirectlyToBunker() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: true,
    );
    if (result == null) return;

    final files = result.files;
    List<File> fileList;
    if (!AnxPlatform.isAndroid) {
      fileList = await Future.wait(
        files.map(
          (f) => _copyToTempFile(sourcePath: f.path!, fileName: f.name),
        ),
      );
    } else {
      fileList = files.map((f) => File(f.path!)).toList();
    }

    if (!mounted) return;
    importBookList(
      fileList,
      context,
      ref,
      importToBunker: true,
      onImportFinished: () {
        if (mounted) {
          _loadSafeBooks();
          refreshSafeDependentProviders(ref);
        }
      },
    );
  }

  void _toggleSelection(int bookId) {
    setState(() {
      if (_selectedBookIds.contains(bookId)) {
        _selectedBookIds.remove(bookId);
        if (_selectedBookIds.isEmpty) {
          _isSelectionMode = false;
        }
      } else {
        _selectedBookIds.add(bookId);
      }
    });
  }

  void _enterSelectionMode([int? initialBookId]) {
    setState(() {
      _isSelectionMode = true;
      if (initialBookId != null) {
        _selectedBookIds.add(initialBookId);
      }
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _isSelectionMode = false;
      _selectedBookIds.clear();
    });
  }

  Future<void> _removeSelectedFromSafe() async {
    if (_selectedBookIds.isEmpty) return;
    final count = _selectedBookIds.length;
    Prefs().removeBooksFromSafe(_selectedBookIds);
    await refreshSafeDependentProviders(ref);
    _exitSelectionMode();
    await _loadSafeBooks();
    AnxToast.show('$count libro(s) devuelto(s) a la estantería');
  }

  Future<void> _deleteSelectedBooks() async {
    if (_selectedBookIds.isEmpty) return;
    final count = _selectedBookIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L10n.of(ctx).commonDelete),
        content: Text(
          '¿Eliminar $count libro(s) seleccionado(s) del Búnker?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(L10n.of(ctx).commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(L10n.of(ctx).commonDelete),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    for (final book in _safeBooks) {
      if (_selectedBookIds.contains(book.id)) {
        await bookDao.updateBook(book.copyWith(isDeleted: true));
      }
    }
    Prefs().removeBooksFromSafe(_selectedBookIds);
    await refreshSafeDependentProviders(ref);
    if (Prefs().webdavStatus && !Prefs().bunkerLocalOnly) {
      ref.read(syncProvider.notifier).syncData(SyncDirection.upload, ref);
    }
    _exitSelectionMode();
    await _loadSafeBooks();
    AnxToast.show('$count libro(s) eliminado(s)');
  }

  Future<void> _showMoveFromBookshelfDialog() async {
    final allBooks = await bookDao.selectNotDeleteBooks();
    final safeIds = Prefs().safeBookIds;
    final candidates = allBooks.where((b) => !safeIds.contains(b.id)).toList();

    if (!mounted) return;
    if (candidates.isEmpty) {
      AnxToast.show('No hay más libros disponibles en la estantería');
      return;
    }

    final pickedIds = <int>{};
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Mover desde la estantería'),
          content: SizedBox(
            width: 420,
            height: 380,
            child: ListView.builder(
              itemCount: candidates.length,
              itemBuilder: (_, index) {
                final book = candidates[index];
                final selected = pickedIds.contains(book.id);
                return CheckboxListTile(
                  value: selected,
                  onChanged: (val) {
                    setDialogState(() {
                      if (val == true) {
                        pickedIds.add(book.id);
                      } else {
                        pickedIds.remove(book.id);
                      }
                    });
                  },
                  secondary: BookCover(book: book, width: 32, height: 46),
                  title: Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(L10n.of(ctx).commonCancel),
            ),
            FilledButton(
              onPressed: pickedIds.isEmpty
                  ? null
                  : () => Navigator.of(ctx).pop(true),
              child: Text('Mover (${pickedIds.length})'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && pickedIds.isNotEmpty) {
      Prefs().addBooksToSafe(pickedIds);
      await refreshSafeDependentProviders(ref);
      await _loadSafeBooks();
      AnxToast.show('${pickedIds.length} libro(s) movido(s) al Búnker');
    }
  }

  List<Book> get _visibleSafeBooks {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _safeBooks;
    return _safeBooks
        .where(
          (b) =>
              b.title.toLowerCase().contains(q) ||
              b.author.toLowerCase().contains(q),
        )
        .toList();
  }

  Widget _buildBooksTab() {
    final visibleBooks = _visibleSafeBooks;
    Widget content;
    if (_safeBooks.isEmpty) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shield_outlined,
                size: 64,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 16),
              Text(
                'Tu Búnker está vacío',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Los libros aquí son privados de este dispositivo y se ocultan de la estantería pública, búsqueda, notas y sync.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).hintColor,
                    ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _importBooksDirectlyToBunker,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: const Text('Importar archivos'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _showMoveFromBookshelfDialog,
                    icon: const Icon(Icons.drive_file_move_outlined),
                    label: const Text('Mover de estantería'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    } else {
      content = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Buscar en el Búnker (título o autor)...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                isDense: true,
                filled: true,
                fillColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest.withAlpha(110),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
              onChanged: (value) {
                setState(() => _searchQuery = value);
              },
            ),
          ),
          Expanded(
            child: visibleBooks.isEmpty
                ? Center(
                    child: Text(
                      'No se encontraron libros para "$_searchQuery"',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).hintColor,
                          ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final crossAxisCount =
                          (constraints.maxWidth ~/ Prefs().bookCoverWidth)
                              .clamp(2, 12);
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          childAspectRatio: 1 / 2.1,
                          mainAxisSpacing: 30,
                          crossAxisSpacing: 20,
                        ),
                        itemCount: visibleBooks.length,
                        itemBuilder: (context, index) {
                          final book = visibleBooks[index];
                          return BookItem(
                            book: book,
                            isSelectionMode: _isSelectionMode,
                            isSelected: _selectedBookIds.contains(book.id),
                            onToggleSelect: () => _toggleSelection(book.id),
                            onEnterSelectionMode: () =>
                                _enterSelectionMode(book.id),
                            onSafeStatusChanged: _loadSafeBooks,
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      );
    }

    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (detail) async {
        final files = <File>[];
        for (final f in detail.files) {
          files.add(await _copyToTempFile(sourcePath: f.path, fileName: f.name));
        }
        if (!mounted) return;
        setState(() => _dragging = false);
        importBookList(
          files,
          context,
          ref,
          importToBunker: true,
          onImportFinished: () {
            if (mounted) {
              _loadSafeBooks();
              refreshSafeDependentProviders(ref);
            }
          },
        );
      },
      child: Stack(
        children: [
          content,
          if (_dragging)
            Container(
              color: Theme.of(context).colorScheme.surface.withAlpha(110),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      EvaIcons.arrowhead_down_outline,
                      size: 48,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Soltar para importar al Búnker',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Live-refresh Bunker books & Bunker stats whenever books change or
    // the user finishes reading a book inside the Bunker.
    ref.listen(bookListProvider, (_, __) {
      _loadSafeBooks();
      if (_container != null) {
        invalidateBunkerStatsProviders(_container!);
      }
    });
    ref.listen(currentReadingProvider, (prev, next) {
      if (prev?.isReading == true && !next.isReading) {
        _loadSafeBooks();
        if (_container != null) {
          invalidateBunkerStatsProviders(_container!);
        }
      }
    });

    final allSelected =
        _safeBooks.isNotEmpty && _selectedBookIds.length == _safeBooks.length;

    return Scaffold(
      appBar: _isSelectionMode
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: _exitSelectionMode,
              ),
              title: Text('${_selectedBookIds.length} seleccionados'),
              actions: [
                IconButton(
                  icon: Icon(
                    allSelected ? Icons.deselect : Icons.select_all,
                  ),
                  tooltip: allSelected
                      ? 'Deseleccionar todos'
                      : 'Seleccionar todos',
                  onPressed: () {
                    setState(() {
                      if (allSelected) {
                        _selectedBookIds.clear();
                        _isSelectionMode = false;
                      } else {
                        _selectedBookIds
                          ..clear()
                          ..addAll(_safeBooks.map((b) => b.id));
                      }
                    });
                  },
                ),
              ],
            )
          : AppBar(
              title: Row(
                children: [
                  const Icon(Icons.shield_outlined, size: 22),
                  const SizedBox(width: 8),
                  Text('Búnker (${_safeBooks.length})'),
                ],
              ),
              bottom: TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(icon: Icon(Icons.menu_book_outlined), text: 'Libros'),
                  Tab(
                      icon: Icon(Icons.bar_chart_rounded),
                      text: 'Estadísticas'),
                ],
              ),
              actions: [
                if (_safeBooks.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.sort),
                    tooltip: L10n.of(context).bookshelfSort,
                    onPressed: () {
                      showMenu(
                        context: context,
                        position: RelativeRect.fromLTRB(
                          MediaQuery.of(context).size.width,
                          MediaQuery.of(context).padding.top + kToolbarHeight,
                          0.0,
                          0.0,
                        ),
                        items: [
                          for (var sortField in SortFieldEnum.values)
                            PopupMenuItem(
                              child: Text(
                                sortField.getL10n(context),
                                style: TextStyle(
                                  color: sortField == Prefs().sortField
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              onTap: () {
                                Prefs().sortField = sortField;
                                _loadSafeBooks();
                                ref.read(bookListProvider.notifier).refresh();
                              },
                            ),
                          PopupMenuItem(
                            enabled: false,
                            child: StatefulBuilder(builder: (_, setMenuState) {
                              return Row(
                                children: [
                                  Expanded(
                                    child: AnxSegmentedButton<SortOrderEnum>(
                                      onSelectionChanged: (value) {
                                        Prefs().sortOrder = value.first;
                                        _loadSafeBooks();
                                        ref
                                            .read(bookListProvider.notifier)
                                            .refresh();
                                        setMenuState(() {});
                                      },
                                      segments: SortOrderEnum.values
                                          .map(
                                            (e) => SegmentButtonItem(
                                              value: e,
                                              label: e.getL10n(
                                                navigatorKey.currentContext!,
                                              ),
                                            ),
                                          )
                                          .toList(),
                                      selected: {Prefs().sortOrder},
                                    ),
                                  ),
                                ],
                              );
                            }),
                          ),
                        ],
                      );
                    },
                  ),
                if (_safeBooks.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.checklist_rounded),
                    tooltip: 'Seleccionar varios',
                    onPressed: () {
                      _tabController.animateTo(0);
                      _enterSelectionMode();
                    },
                  ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.add),
                  tooltip: 'Agregar libros al Búnker',
                  onSelected: (value) {
                    if (value == 'import_files') {
                      _importBooksDirectlyToBunker();
                    } else if (value == 'move_existing') {
                      _showMoveFromBookshelfDialog();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'import_files',
                      child: Row(
                        children: [
                          Icon(Icons.file_upload_outlined),
                          SizedBox(width: 8),
                          Text('Importar archivos al Búnker'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'move_existing',
                      child: Row(
                        children: [
                          Icon(Icons.drive_file_move_outlined),
                          SizedBox(width: 8),
                          Text('Mover desde la estantería'),
                        ],
                      ),
                    ),
                  ],
                ),
                PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'toggle_local_only') {
                      final next = !Prefs().bunkerLocalOnly;
                      Prefs().bunkerLocalOnly = next;
                      setState(() {});
                      AnxToast.show(
                        next
                            ? 'Búnker 100% local (no se sube al sync)'
                            : 'Búnker incluido en sincronización',
                      );
                    } else if (value == 'toggle_biometric') {
                      final next = !Prefs().bunkerBiometricEnabled;
                      if (next) {
                        final ok = await authenticateBunkerWithBiometrics();
                        if (!ok) {
                          AnxToast.show('No se pudo verificar biometría');
                          return;
                        }
                      }
                      Prefs().bunkerBiometricEnabled = next;
                      setState(() {});
                      AnxToast.show(
                        next
                            ? 'Desbloqueo biométrico activado'
                            : 'Desbloqueo biométrico desactivado',
                      );
                    } else if (value == 'change_pin') {
                      final ok = await showChangeSafePinDialog(context);
                      if (ok) {
                        AnxToast.show('PIN actualizado');
                      }
                    } else if (value == 'lock') {
                      if (context.mounted) Navigator.of(context).pop();
                    }
                  },
                  itemBuilder: (_) => [
                    CheckedPopupMenuItem<String>(
                      value: 'toggle_local_only',
                      checked: Prefs().bunkerLocalOnly,
                      child: const Text('Solo local (no sincronizar)'),
                    ),
                    if (_biometricsSupported)
                      CheckedPopupMenuItem<String>(
                        value: 'toggle_biometric',
                        checked: Prefs().bunkerBiometricEnabled,
                        child: const Text('Desbloquear con biometría'),
                      ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: 'change_pin',
                      child: Row(
                        children: [
                          Icon(Icons.password),
                          SizedBox(width: 8),
                          Text('Cambiar PIN'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'lock',
                      child: Row(
                        children: [
                          Icon(Icons.lock),
                          SizedBox(width: 8),
                          Text('Bloquear ahora'),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildBooksTab(),
                const StatisticPage(),
              ],
            ),
      bottomNavigationBar: _isSelectionMode
          ? SafeArea(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  border: Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    TextButton.icon(
                      onPressed: _selectedBookIds.isEmpty
                          ? null
                          : _removeSelectedFromSafe,
                      icon: const Icon(Icons.lock_open),
                      label: const Text('Sacar del Búnker'),
                    ),
                    TextButton.icon(
                      onPressed: _selectedBookIds.isEmpty
                          ? null
                          : _deleteSelectedBooks,
                      icon: Icon(
                        Icons.delete_outline,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      label: Text(
                        L10n.of(context).commonDelete,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}
