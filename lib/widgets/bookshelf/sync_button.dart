import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/widgets/bookshelf/sync_status_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SyncButton extends ConsumerStatefulWidget {
  const SyncButton({super.key});

  @override
  ConsumerState createState() => _SyncButtonState();
}

class _SyncButtonState extends ConsumerState<SyncButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _syncAnimationController;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _syncAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );

    _animation = Tween(begin: 1.0, end: 0.0).animate(_syncAnimationController);
  }

  @override
  void dispose() {
    _syncAnimationController.dispose();
    super.dispose();
  }

  String _buildSyncLabel(
    SyncDirection direction,
    String fileName,
    int count,
    int total,
  ) {
    final lower = fileName.toLowerCase();
    final isDb = lower.endsWith('.db') || lower.contains('database');
    final isPrefs = lower.contains('prefs');

    final verb = switch (direction) {
      SyncDirection.upload => 'Subiendo',
      SyncDirection.download => 'Bajando',
      SyncDirection.both => 'Sincronizando',
    };

    if (isDb) {
      return direction == SyncDirection.both ? 'BD...' : '$verb BD';
    }
    if (isPrefs) {
      return direction == SyncDirection.both ? 'Config...' : '$verb config';
    }
    if (total > 0 && count >= 0) {
      final pct = ((count / total) * 100).clamp(0, 100).round();
      return '$verb $pct%';
    }
    return verb;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncProvider.select((value) => value.isSyncing), (_, isSyncing) {
      if (isSyncing) {
        _syncAnimationController.repeat();
      } else {
        _syncAnimationController.stop();
      }
    });

    final syncState = ref.watch(syncProvider);
    final isSyncing = syncState.isSyncing;

    if (!isSyncing) {
      return IconButton(
        tooltip: 'Sincronización',
        icon: const Icon(Icons.sync),
        onPressed: () {
          showSyncStatusBottomSheet(context);
        },
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final (IconData dirIcon, Color accentColor) = switch (syncState.direction) {
      SyncDirection.upload => (
          Icons.cloud_upload_rounded,
          colorScheme.primary,
        ),
      SyncDirection.download => (
          Icons.cloud_download_rounded,
          Colors.teal,
        ),
      SyncDirection.both => (
          Icons.sync,
          colorScheme.primary,
        ),
    };

    final label = _buildSyncLabel(
      syncState.direction,
      syncState.fileName,
      syncState.count,
      syncState.total,
    );

    return Tooltip(
      message: syncState.fileName.isNotEmpty
          ? '$label (${syncState.fileName})'
          : label,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          showSyncStatusBottomSheet(context);
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: accentColor.withAlpha(30),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: accentColor.withAlpha(110),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              syncState.direction == SyncDirection.both
                  ? RepaintBoundary(
                      child: RotationTransition(
                        turns: _animation,
                        child: Icon(dirIcon, size: 16, color: accentColor),
                      ),
                    )
                  : Icon(dirIcon, size: 16, color: accentColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accentColor,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: syncState.total > 0
                      ? (syncState.count / syncState.total).clamp(0.0, 1.0)
                      : null,
                  color: accentColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
