import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/dao/reading_time.dart';
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/book_detail.dart';
import 'package:anx_reader/providers/safe_refresh.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/utils/date/convert_seconds.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/bookshelf/book_cover.dart';
import 'package:anx_reader/widgets/bookshelf/book_item.dart';
import 'package:anx_reader/widgets/bookshelf/safe_pin_dialog.dart';
import 'package:anx_reader/widgets/common/container/filled_container.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SafePage extends ConsumerStatefulWidget {
  const SafePage({super.key});

  @override
  ConsumerState<SafePage> createState() => _SafePageState();
}

class _SafePageState extends ConsumerState<SafePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController =
      TabController(length: 2, vsync: this);
  List<Book> _safeBooks = [];
  bool _loading = true;
  bool _isSelectionMode = false;
  final Set<int> _selectedBookIds = {};

  int _bunkerTotalSeconds = 0;
  int _bunkerDays = 0;
  int _bunkerNotes = 0;
  List<Map<Book, int>> _bunkerBookTimes = const [];

  @override
  void initState() {
    super.initState();
    _loadSafeData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadSafeData() async {
    final allBooks = await bookDao.selectNotDeleteBooks();
    final safeIds = Prefs().safeBookIds;
    final filtered = allBooks.where((b) => safeIds.contains(b.id)).toList();

    final totalSeconds = await readingTimeDao.selectSafeTotalReadingTime();
    final days = await readingTimeDao.selectSafeTotalNumberOfDate();
    final notes = await readingTimeDao.selectSafeTotalNumberOfNotes();
    final bookTimes = await readingTimeDao.selectSafeBookReadingTimeOfAll();

    if (!mounted) return;
    setState(() {
      _safeBooks = filtered;
      _bunkerTotalSeconds = totalSeconds;
      _bunkerDays = days;
      _bunkerNotes = notes;
      _bunkerBookTimes = bookTimes;
      _loading = false;
      _selectedBookIds.removeWhere((id) => !safeIds.contains(id));
      if (_selectedBookIds.isEmpty) {
        _isSelectionMode = false;
      }
    });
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
    await _loadSafeData();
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
    if (Prefs().webdavStatus) {
      ref.read(syncProvider.notifier).syncData(SyncDirection.upload, ref);
    }
    _exitSelectionMode();
    await _loadSafeData();
    AnxToast.show('$count libro(s) eliminado(s)');
  }

  Future<void> _showAddBooksDialog() async {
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
          title: const Text('Agregar libros al Búnker'),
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
      await _loadSafeData();
      AnxToast.show('${pickedIds.length} libro(s) movido(s) al Búnker');
    }
  }

  Widget _buildBooksTab() {
    if (_safeBooks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lock_outline,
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
                'Los libros que guardes aquí se ocultan de la estantería principal, búsqueda, notas y listas de libros.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).hintColor,
                    ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _showAddBooksDialog,
                icon: const Icon(Icons.add),
                label: const Text('Agregar libros'),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount =
            (constraints.maxWidth ~/ Prefs().bookCoverWidth).clamp(2, 12);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            childAspectRatio: 1 / 2.1,
            mainAxisSpacing: 30,
            crossAxisSpacing: 20,
          ),
          itemCount: _safeBooks.length,
          itemBuilder: (context, index) {
            final book = _safeBooks[index];
            return BookItem(
              book: book,
              isSelectionMode: _isSelectionMode,
              isSelected: _selectedBookIds.contains(book.id),
              onToggleSelect: () => _toggleSelection(book.id),
              onEnterSelectionMode: () => _enterSelectionMode(book.id),
              onSafeStatusChanged: _loadSafeData,
            );
          },
        );
      },
    );
  }

  Widget _buildStatsTab() {
    Widget statCard(IconData icon, String label, String value) {
      return Expanded(
        child: FilledContainer(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Column(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 6),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).hintColor,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadSafeData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              statCard(
                Icons.timer_outlined,
                'Tiempo en Búnker',
                convertSeconds(_bunkerTotalSeconds),
              ),
              const SizedBox(width: 10),
              statCard(
                Icons.calendar_today_outlined,
                'Días leídos',
                '$_bunkerDays',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              statCard(
                Icons.menu_book_outlined,
                'Libros en Búnker',
                '${_safeBooks.length}',
              ),
              const SizedBox(width: 10),
              statCard(
                Icons.sticky_note_2_outlined,
                'Notas y resaltados',
                '$_bunkerNotes',
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Lectura por libro (solo Búnker)',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 10),
          if (_bunkerBookTimes.isEmpty)
            FilledContainer(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Aún no hay sesiones de lectura registradas para libros del Búnker.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).hintColor,
                    ),
              ),
            )
          else
            ..._bunkerBookTimes.map((entry) {
              final book = entry.keys.first;
              final seconds = entry.values.first;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FilledContainer(
                  padding: const EdgeInsets.all(10),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: BookCover(book: book, width: 42, height: 60),
                    title: Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${book.author} • ${(book.readingPercentage * 100).toStringAsFixed(0)}%',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          convertSeconds(seconds),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        IconButton(
                          icon: const Icon(Icons.info_outline),
                          tooltip: L10n.of(context).notesPageDetail,
                          onPressed: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => BookDetail(book: book),
                              ),
                            );
                            _loadSafeData();
                          },
                        ),
                      ],
                    ),
                    onTap: () async {
                      await pushToReadingPage(ref, context, book);
                      _loadSafeData();
                    },
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                  Tab(icon: Icon(Icons.bar_chart_rounded), text: 'Estadísticas'),
                ],
              ),
              actions: [
                if (_safeBooks.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.checklist_rounded),
                    tooltip: 'Seleccionar varios',
                    onPressed: () {
                      _tabController.animateTo(0);
                      _enterSelectionMode();
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: 'Agregar libros al Búnker',
                  onPressed: _showAddBooksDialog,
                ),
                PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'change_pin') {
                      final ok = await showChangeSafePinDialog(context);
                      if (ok) {
                        AnxToast.show('PIN actualizado');
                      }
                    } else if (value == 'lock') {
                      if (context.mounted) Navigator.of(context).pop();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'change_pin',
                      child: Row(
                        children: [
                          Icon(Icons.password),
                          SizedBox(width: 8),
                          Text('Cambiar PIN'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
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
                _buildStatsTab(),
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
