import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/enums/sync_trigger.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/utils/get_path/get_temp_dir.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/remote_file.dart';
import 'package:anx_reader/models/sync_state_model.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/sync_status.dart';
import 'package:anx_reader/providers/tb_groups.dart';
import 'package:anx_reader/service/sync/sync_client_factory.dart';
import 'package:anx_reader/service/sync/sync_client_base.dart';
import 'package:anx_reader/service/database_sync_manager.dart';
import 'package:anx_reader/dao/database.dart';
import 'package:anx_reader/utils/get_path/databases_path.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:path/path.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/dao/dictionary.dart';
import 'package:anx_reader/models/dictionary.dart';
import 'package:anx_reader/service/md5_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'sync.g.dart';

@Riverpod(keepAlive: true)
class Sync extends _$Sync {
  static final Sync _instance = Sync._internal();

  factory Sync() {
    return _instance;
  }

  Sync._internal();

  // Flag to prevent multiple sync direction dialogs
  bool _isShowingDirectionDialog = false;

  @override
  SyncStateModel build() {
    return const SyncStateModel(
      direction: SyncDirection.both,
      isSyncing: false,
      total: 0,
      count: 0,
      fileName: '',
    );
  }

  void changeState(SyncStateModel s) {
    state = s;
  }

  SyncClientBase? get _syncClient {
    if (SyncClientFactory.currentClient == null) {
      SyncClientFactory.initializeCurrentClient();
    }
    return SyncClientFactory.currentClient;
  }

  Future<void> init() async {
    final client = _syncClient;
    if (client == null) {
      AnxLog.severe('No sync client configured');
      return;
    }

    AnxLog.info('${client.protocolName}: init');
  }

  Future<void> _createAnxDir() async {
    final client = _syncClient;
    if (client == null) return;

    if (!await client.isExist('/anx/data/file')) {
      await client.mkdirAll('anx/data/file');
      await client.mkdirAll('anx/data/cover');
    }
  }

  Future<bool> shouldSync() async {
    if (!Prefs().webdavStatus) {
      return false;
    }

    if (Prefs().onlySyncWhenWifi &&
        !(await Connectivity().checkConnectivity())
            .contains(ConnectivityResult.wifi)) {
      if (Prefs().syncCompletedToast) {
        AnxToast.show(L10n.of(navigatorKey.currentContext!).webdavOnlyWifi);
      }
      return false;
    }

    return true;
  }

  Future<SyncDirection?> determineSyncDirection(
      SyncDirection requestedDirection) async {
    final client = _syncClient;
    if (client == null) return null;

    String remoteDbFileName = 'database$currentDbVersion.db';

    // Check for version mismatch
    List<RemoteFile> remoteFiles = [];
    try {
      remoteFiles = await client.safeReadDir('/anx');
    } catch (e) {
      await _createAnxDir();
      remoteFiles = await client.safeReadDir('/anx');
    }

    for (var file in remoteFiles) {
      if (file.name != null &&
          file.name!.startsWith('database') &&
          file.name!.endsWith('.db')) {
        String versionStr =
            file.name!.replaceAll('database', '').replaceAll('.db', '');
        int version = int.tryParse(versionStr) ?? 0;
        if (version > currentDbVersion) {
          await _showDatabaseVersionMismatchDialog(version);
          return null;
        }
      }
    }

    RemoteFile? remoteDb = await client.readProps('anx/$remoteDbFileName');
    final databasePath = await getAnxDataBasesPath();
    final localDbPath = join(databasePath, 'app_database.db');
    io.File localDb = io.File(localDbPath);

    // Use getLatestModTime to include WAL file modification time
    final localDbTime = DBHelper.getLatestModTime(localDbPath);
    AnxLog.info('localDbTime: $localDbTime, remoteDbTime: ${remoteDb?.mTime}');

    // Less than 5s difference, no sync needed
    if (remoteDb != null &&
        localDbTime.difference(remoteDb.mTime!).inSeconds.abs() < 5) {
      return null;
    }

    if (remoteDb == null) {
      return SyncDirection.upload;
    }

    if (requestedDirection == SyncDirection.both) {
      if (Prefs().lastUploadBookDate == null ||
          Prefs()
                  .lastUploadBookDate!
                  .difference(remoteDb.mTime!)
                  .inSeconds
                  .abs() >
              5) {
        return await _showSyncDirectionDialog(localDb, remoteDb);
      }
    }

    return requestedDirection;
  }

  Future<SyncDirection?> _showSyncDirectionDialog(
      io.File localDb, RemoteFile remoteDb) async {
    // Prevent multiple dialogs from showing simultaneously
    if (_isShowingDirectionDialog) {
      AnxLog.info('Sync direction dialog already showing, skipping');
      return null;
    }

    _isShowingDirectionDialog = true;
    try {
      return await showDialog<SyncDirection>(
        context: navigatorKey.currentContext!,
        barrierDismissible: false, // Prevent dismissing by tapping outside
        builder: (context) => AlertDialog(
          title: Text(L10n.of(context).commonAttention),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(L10n.of(context).webdavSyncDirection),
              SizedBox(height: 10),
              Text(
                  '${L10n.of(context).bookSyncStatusLocalUpdateTime} ${localDb.lastModifiedSync()}'),
              Text(
                  '${L10n.of(context).syncRemoteDataUpdateTime} ${remoteDb.mTime}'),
            ],
          ),
          actionsOverflowDirection: VerticalDirection.up,
          actionsOverflowAlignment: OverflowBarAlignment.center,
          actionsOverflowButtonSpacing: 10,
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(SyncDirection.upload);
              },
              child: Text(L10n.of(context).webdavUpload),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop(SyncDirection.download);
              },
              child: Text(L10n.of(context).webdavDownload),
            ),
          ],
        ),
      );
    } finally {
      _isShowingDirectionDialog = false;
    }
  }

  Future<void> _showDatabaseVersionMismatchDialog(int remoteVersion) async {
    await SmartDialog.show(
      clickMaskDismiss: false,
      builder: (context) => AlertDialog(
        title: Text(L10n.of(context).webdavSyncAborted),
        content: Text(
            L10n.of(context).syncMismatchTip(currentDbVersion, remoteVersion)),
        actions: [
          TextButton(
            onPressed: () {
              SmartDialog.dismiss();
            },
            child: Text(L10n.of(context).commonOk),
          ),
        ],
      ),
    );
  }

  Future<void> syncData(
    SyncDirection direction,
    WidgetRef? ref, {
    SyncTrigger trigger = SyncTrigger.auto,
  }) async {
    final client = _syncClient;
    if (client == null) {
      AnxLog.info('No sync client configured');
      return;
    }

    if (trigger == SyncTrigger.auto && !Prefs().autoSync) {
      return;
    }

    if (!(await shouldSync())) {
      return;
    }

    // Check if already syncing - MOVED BEFORE determineSyncDirection
    if (state.isSyncing) {
      AnxLog.info('Sync already in progress, skipping');
      return;
    }

    // Test ping and initialize
    try {
      await client.ping();
      await _createAnxDir();
    } catch (e) {
      AnxLog.severe('Sync connection failed, ping failed2\n${e.toString()}');
      return;
    }

    AnxLog.info('Sync ping success');

    // Determine sync direction
    SyncDirection? finalDirection = await determineSyncDirection(direction);
    if (finalDirection == null) {
      return; // User cancelled or no sync needed
    }

    changeState(state.copyWith(isSyncing: true));

    if (Prefs().syncCompletedToast) {
      AnxToast.show(L10n.of(navigatorKey.currentContext!).webdavSyncing);
    }

    try {
      await syncDatabase(finalDirection);
      await syncSettings(finalDirection);

      if (await isCurrentEmpty()) {
        await _showSyncAbortedDialog();
        changeState(state.copyWith(isSyncing: false));
        return;
      }

      if (Prefs().syncCompletedToast) {
        AnxToast.show(L10n.of(navigatorKey.currentContext!).webdavSyncingFiles);
      }

      await syncFiles();
      await syncDictionaries(finalDirection);

      imageCache.clear();
      imageCache.clearLiveImages();

      try {
        final ctx = navigatorKey.currentContext;
        if (ctx != null && ctx.mounted) {
          final container = ProviderScope.containerOf(ctx, listen: false);
          container.read(bookListProvider.notifier).refresh();
          container.read(groupDaoProvider.notifier).refresh();
        } else {
          ref?.read(bookListProvider.notifier).refresh();
          ref?.read(groupDaoProvider.notifier).refresh();
        }
      } catch (e) {
        AnxLog.info('Failed to refresh book list: $e');
      }

      // Backup cleanup is now handled by DatabaseSyncManager

      if (Prefs().syncCompletedToast) {
        AnxToast.show(L10n.of(navigatorKey.currentContext!).webdavSyncComplete);
      }
    } catch (e, s) {
      if (e is DioException && e.type == DioExceptionType.connectionError) {
        AnxToast.show('Sync connection failed, check your network');
        AnxLog.severe('Sync connection failed, connection error\n$e, $s');
      } else {
        AnxToast.show('Sync failed\n$e');
        AnxLog.severe('Sync failed\n$e, $s');
      }
    } finally {
      changeState(state.copyWith(isSyncing: false));
      // _deleteBackUpDb();
    }
  }

  Future<void> syncFiles() async {
    final client = _syncClient;
    if (client == null) return;

    AnxLog.info('Sync: syncFiles');
    List<String> currentBooks = await bookDao.getCurrentBooks();
    List<String> currentCover = await bookDao.getCurrentCover();
    final Set<String> bunkerLocalFiles = await bookDao.getBunkerLocalFiles();

    List<String> remoteBooksName = [];
    List<String> remoteCoversName = [];

    List<RemoteFile> remoteBooks = await client.safeReadDir('/anx/data/file');
    remoteBooksName = List.generate(
        remoteBooks.length, (index) => 'file/${remoteBooks[index].name!}');

    List<RemoteFile> remoteCovers = await client.safeReadDir('/anx/data/cover');
    remoteCoversName = List.generate(
        remoteCovers.length, (index) => 'cover/${remoteCovers[index].name!}');

    List<String> totalCurrentFiles = [...currentCover, ...currentBooks];
    List<String> totalRemoteFiles = [...remoteBooksName, ...remoteCoversName];

    List<String> localBooks =
        io.Directory(getBasePath('file')).listSync().map((e) {
      return 'file/${basename(e.path)}';
    }).toList();
    List<String> localCovers =
        io.Directory(getBasePath('cover')).listSync().map((e) {
      return 'cover/${basename(e.path)}';
    }).toList();
    List<String> totalLocalFiles = [...localBooks, ...localCovers];

    // Abort if totalCurrentFiles is empty (unless only local Bunker books exist)
    if (totalCurrentFiles.isEmpty && bunkerLocalFiles.isEmpty) {
      await _showSyncAbortedDialog();
      return;
    }

    // Sync cover files
    for (var file in currentCover) {
      if (!remoteCoversName.contains(file) && localCovers.contains(file)) {
        await uploadFile(getBasePath(file), 'anx/data/$file');
      }
      if (!io.File(getBasePath(file)).existsSync() &&
          remoteCoversName.contains(file)) {
        await downloadFile('anx/data/$file', getBasePath(file));
      }
    }

    // Sync book files
    for (var file in currentBooks) {
      if (!remoteBooksName.contains(file) && localBooks.contains(file)) {
        await uploadFile(getBasePath(file), 'anx/data/$file');
      }
    }

    // Remove remote files not in database (never remove files protected by Bunker)
    for (var file in totalRemoteFiles) {
      if (!totalCurrentFiles.contains(file) &&
          !bunkerLocalFiles.contains(file)) {
        await client.remove('anx/data/$file');
      }
    }

    // Remove local files not in database (never delete local Bunker files/covers!)
    for (var file in totalLocalFiles) {
      if (!totalCurrentFiles.contains(file) &&
          !bunkerLocalFiles.contains(file)) {
        await io.File(getBasePath(file)).delete();
      }
    }
    ref.read(syncStatusProvider.notifier).refresh();
  }

  Future<void> syncSettings(SyncDirection direction) async {
    final client = _syncClient;
    if (client == null) return;

    const String remoteSettingsFileName = 'settings.json';
    RemoteFile? remoteSettings = await client.readProps('anx/$remoteSettingsFileName');
    final int localLastChanged = Prefs().prefs.getInt('prefsLastChangedTime') ?? 0;

    try {
      switch (direction) {
        case SyncDirection.upload:
          final settingsMap = await Prefs().buildPrefsBackupMapForSync();
          final tempDir = await getAnxTempDir();
          final tempFile = io.File('${tempDir.path}/temp_settings.json');
          await tempFile.writeAsString(jsonEncode(settingsMap));
          await uploadFile(tempFile.path, 'anx/$remoteSettingsFileName');
          if (tempFile.existsSync()) await tempFile.delete();
          break;

        case SyncDirection.download:
          if (remoteSettings != null) {
            final tempDir = await getAnxTempDir();
            final tempFile = io.File('${tempDir.path}/temp_settings.json');
            await client.downloadFile('anx/$remoteSettingsFileName', tempFile.path);
            final String content = await tempFile.readAsString();
            final decoded = jsonDecode(content);
            if (decoded is Map<String, dynamic>) {
              await Prefs().applyPrefsBackupMapForSync(decoded);
            }
            if (tempFile.existsSync()) await tempFile.delete();
          }
          break;

        case SyncDirection.both:
          if (remoteSettings == null) {
            final settingsMap = await Prefs().buildPrefsBackupMapForSync();
            final tempDir = await getAnxTempDir();
            final tempFile = io.File('${tempDir.path}/temp_settings.json');
            await tempFile.writeAsString(jsonEncode(settingsMap));
            await uploadFile(tempFile.path, 'anx/$remoteSettingsFileName');
            if (tempFile.existsSync()) await tempFile.delete();
          } else {
            final remoteTime = remoteSettings.mTime!;
            final localTime = DateTime.fromMillisecondsSinceEpoch(localLastChanged);
            if (remoteTime.isAfter(localTime)) {
              final tempDir = await getAnxTempDir();
              final tempFile = io.File('${tempDir.path}/temp_settings.json');
              await client.downloadFile('anx/$remoteSettingsFileName', tempFile.path);
              final String content = await tempFile.readAsString();
              final decoded = jsonDecode(content);
              if (decoded is Map<String, dynamic>) {
                await Prefs().applyPrefsBackupMapForSync(decoded);
              }
              if (tempFile.existsSync()) await tempFile.delete();
            } else if (remoteTime.isBefore(localTime)) {
              final settingsMap = await Prefs().buildPrefsBackupMapForSync();
              final tempDir = await getAnxTempDir();
              final tempFile = io.File('${tempDir.path}/temp_settings.json');
              await tempFile.writeAsString(jsonEncode(settingsMap));
              await uploadFile(tempFile.path, 'anx/$remoteSettingsFileName');
              if (tempFile.existsSync()) await tempFile.delete();
            }
          }
          break;
      }
    } catch (e) {
      AnxLog.severe('Sync: Settings sync failed: $e');
    }
  }

  Future<void> syncDictionaries(SyncDirection direction) async {
    final client = _syncClient;
    if (client == null) return;

    final localDicts = await dictionaryDao.selectAll();
    
    // Ensure all local dictionaries have MD5
    for (final dict in localDicts) {
      if (dict.md5 == null || dict.md5!.isEmpty) {
        final computed = await MD5Service.calculateFileMd5(dict.path);
        if (computed != null) {
          dict.md5 = computed;
          await dictionaryDao.update(dict);
        }
      }
    }

    const String manifestPath = 'anx/dictionaries/manifest.json';
    List<Map<String, dynamic>> remoteManifestList = [];
    
    try {
      if (await client.isExist(manifestPath)) {
        final tempDir = await getAnxTempDir();
        final tempFile = io.File('${tempDir.path}/manifest_temp.json');
        await client.downloadFile(manifestPath, tempFile.path);
        final manifestStr = await tempFile.readAsString();
        final decoded = jsonDecode(manifestStr);
        if (decoded is Map<String, dynamic> && decoded['dictionaries'] is List) {
          remoteManifestList = List<Map<String, dynamic>>.from(decoded['dictionaries']);
        }
        if (tempFile.existsSync()) await tempFile.delete();
      }
    } catch (e) {
      AnxLog.warning('Failed to load remote dictionary manifest: $e');
    }

    // Upload dictionaries missing from remote
    if (direction == SyncDirection.upload || direction == SyncDirection.both) {
      bool manifestChanged = false;
      for (final dict in localDicts) {
        if (dict.md5 == null || dict.md5!.isEmpty) continue;
        if (!io.File(dict.path).existsSync()) continue;

        final existsInRemote = remoteManifestList.any((r) => r['md5'] == dict.md5);
        if (!existsInRemote) {
          if (!await client.isExist('anx/dictionaries')) {
            await client.mkdirAll('anx/dictionaries');
          }
          final remoteFilePath = 'anx/dictionaries/${dict.md5}.mdx';
          await uploadFile(dict.path, remoteFilePath);
          
          remoteManifestList.add({
            'name': dict.name,
            'md5': dict.md5,
            'isActive': dict.isActive,
            'createdAt': dict.createdAt.toIso8601String(),
          });
          manifestChanged = true;
        }
      }

      if (manifestChanged) {
        if (!await client.isExist('anx/dictionaries')) {
          await client.mkdirAll('anx/dictionaries');
        }
        final tempDir = await getAnxTempDir();
        final tempFile = io.File('${tempDir.path}/manifest_temp.json');
        await tempFile.writeAsString(jsonEncode({'dictionaries': remoteManifestList}));
        await uploadFile(tempFile.path, manifestPath);
        if (tempFile.existsSync()) await tempFile.delete();
      }
    }

    // Download dictionaries missing locally
    if (direction == SyncDirection.download || direction == SyncDirection.both) {
      final docDir = await getApplicationDocumentsDirectory();
      final dictDir = io.Directory(join(docDir.path, 'dictionaries'));
      if (!dictDir.existsSync()) {
        dictDir.createSync(recursive: true);
      }

      for (final remoteDict in remoteManifestList) {
        final String rMd5 = remoteDict['md5'];
        final String rName = remoteDict['name'];
        
        final localDictIndex = localDicts.indexWhere((l) => l.md5 == rMd5);
        final bool localHas = localDictIndex != -1;
        
        bool needDownload = false;
        String targetLocalPath = '';
        int? existingId;
        
        if (!localHas) {
          targetLocalPath = join(dictDir.path, '${DateTime.now().millisecondsSinceEpoch}_$rName.mdx');
          needDownload = true;
        } else {
          final localDict = localDicts[localDictIndex];
          existingId = localDict.id;
          if (!io.File(localDict.path).existsSync()) {
            targetLocalPath = join(dictDir.path, '${DateTime.now().millisecondsSinceEpoch}_$rName.mdx');
            localDict.path = targetLocalPath;
            await dictionaryDao.update(localDict);
            needDownload = true;
          }
        }
        
        if (needDownload) {
          final remoteFilePath = 'anx/dictionaries/$rMd5.mdx';
          final int dictId;
          
          if (!localHas) {
            final newDict = DictionaryModel(
              name: rName,
              path: targetLocalPath,
              isActive: false,
              createdAt: DateTime.parse(remoteDict['createdAt']),
              md5: rMd5,
            );
            final newId = await dictionaryDao.insert(newDict);
            dictId = newId;
          } else {
            dictId = existingId!;
          }

          // Async download without awaiting the full file transfer sequentially inside the main loop
          Future<void>(() async {
            try {
              await client.downloadFile(remoteFilePath, targetLocalPath);
              if (remoteDict['isActive'] == true) {
                await dictionaryDao.setActive(dictId);
              }
            } catch (e) {
              AnxLog.severe('Failed to download dictionary $rName: $e');
              if (!localHas) {
                await dictionaryDao.delete(dictId);
              }
            }
          });
        }
      }
    }
  }

  Future<void> syncDatabase(SyncDirection direction) async {
    final client = _syncClient;
    if (client == null) return;

    String remoteDbFileName = 'database$currentDbVersion.db';
    RemoteFile? remoteDb = await client.readProps('anx/$remoteDbFileName');

    final databasePath = await getAnxDataBasesPath();
    final localDbPath = join(databasePath, 'app_database.db');
    io.File localDb = io.File(localDbPath);

    try {
      switch (direction) {
        case SyncDirection.upload:
          // Use VACUUM INTO to create a snapshot, avoiding database locking/closing
          final snapshotPath = await DBHelper.prepareUploadSnapshot();
          try {
            await uploadFile(snapshotPath, 'anx/$remoteDbFileName');
          } finally {
            // Clean up snapshot file
            final snapshotFile = io.File(snapshotPath);
            if (snapshotFile.existsSync()) {
              await snapshotFile.delete();
            }
          }
          break;

        case SyncDirection.download:
          if (remoteDb != null) {
            // Use safe database download method
            final result = await DatabaseSyncManager.safeDownloadDatabase(
              client: client,
              remoteDbFileName: remoteDbFileName,
              onProgress: (received, total) {
                changeState(state.copyWith(
                  direction: SyncDirection.download,
                  fileName: remoteDbFileName,
                  isSyncing: received < total,
                  count: received,
                  total: total,
                ));
              },
            );

            if (!result.isSuccess) {
              await DatabaseSyncManager.showSyncErrorDialog(result);
              AnxLog.severe('Database sync failed: ${result.message}');
              // Don't throw exception, let sync continue with file sync
              return;
            }
          } else {
            await _showSyncAbortedDialog();
            return;
          }
          break;

        case SyncDirection.both:
          if (remoteDb == null ||
              remoteDb.mTime!.isBefore(localDb.lastModifiedSync())) {
            // Use VACUUM INTO to create a snapshot, avoiding database locking/closing
            final snapshotPath = await DBHelper.prepareUploadSnapshot();
            try {
              await uploadFile(snapshotPath, 'anx/$remoteDbFileName');
            } finally {
              // Clean up snapshot file
              final snapshotFile = io.File(snapshotPath);
              if (snapshotFile.existsSync()) {
                await snapshotFile.delete();
              }
            }
          } else if (remoteDb.mTime!.isAfter(localDb.lastModifiedSync())) {
            // Use safe database download method
            final result = await DatabaseSyncManager.safeDownloadDatabase(
              client: client,
              remoteDbFileName: remoteDbFileName,
              onProgress: (received, total) {
                changeState(state.copyWith(
                  direction: SyncDirection.download,
                  fileName: remoteDbFileName,
                  isSyncing: received < total,
                  count: received,
                  total: total,
                ));
              },
            );

            if (!result.isSuccess) {
              await DatabaseSyncManager.showSyncErrorDialog(result);
              AnxLog.severe('Database sync failed: ${result.message}');
              // Don't throw exception, let sync continue with file sync
              return;
            }
          }
          break;
      }

      // Update last sync time
      RemoteFile? newRemoteDb = await client.readProps('anx/$remoteDbFileName');
      if (newRemoteDb != null) {
        Prefs().lastUploadBookDate = newRemoteDb.mTime;
      }
    } catch (e) {
      AnxLog.severe('Failed to sync database\n$e');
      rethrow;
    }
  }

  Future<void> uploadFile(
    String localPath,
    String remotePath, [
    bool replace = true,
  ]) async {
    changeState(state.copyWith(
      direction: SyncDirection.upload,
      fileName: localPath.split('/').last,
    ));

    final client = _syncClient;
    if (client != null) {
      ref.read(syncStatusProvider.notifier).addUploading(remotePath);
      await client.uploadFile(
        localPath,
        remotePath,
        replace: replace,
        onProgress: (sent, total) {
          changeState(state.copyWith(
            isSyncing: true,
            count: sent,
            total: total,
          ));
        },
      );
      ref.read(syncStatusProvider.notifier).removeUploading(remotePath);
    }

    changeState(state.copyWith(isSyncing: false));
  }

  Future<void> downloadFile(String remotePath, String localPath) async {
    changeState(state.copyWith(
      direction: SyncDirection.download,
      fileName: remotePath.split('/').last,
    ));

    final client = _syncClient;
    if (client != null) {
      ref.read(syncStatusProvider.notifier).addDownloading(remotePath);
      await client.downloadFile(
        remotePath,
        localPath,
        onProgress: (received, total) {
          changeState(state.copyWith(
            isSyncing: true,
            count: received,
            total: total,
          ));
        },
      );
      ref.read(syncStatusProvider.notifier).removeDownloading(remotePath);
    }

    changeState(state.copyWith(isSyncing: false));
  }

  Future<List<String>> listRemoteBookFiles() async {
    final client = _syncClient;
    if (client == null) return [];

    final remoteFiles = await client.safeReadDir('/anx/data/file');
    return remoteFiles.map((e) => e.name!).toList();
  }

  Future<void> downloadBook(Book book) async {
    final syncStatus = await ref.read(syncStatusProvider.future);

    if (!syncStatus.remoteOnly.contains(book.id)) {
      AnxToast.show(L10n.of(navigatorKey.currentContext!)
          .bookSyncStatusBookNotFoundRemote);
      return;
    }

    try {
      await _downloadBook(book);
    } catch (e) {
      // Error handling is done in _downloadBook
    }
  }

  Future<void> releaseBook(Book book) async {
    final syncStatus = await ref.read(syncStatusProvider.future);

    Future<void> deleteLocalBook() async {
      if (book.filePath.isNotEmpty && io.File(getBasePath(book.filePath)).existsSync()) {
        try {
          await io.File(getBasePath(book.filePath)).delete();
        } catch (_) {}
      }
    }

    Future<void> uploadBook() async {
      try {
        final remotePath = 'anx/data/${book.filePath}';
        final localPath = getBasePath(book.filePath);
        await uploadFile(localPath, remotePath);
      } catch (e) {
        AnxToast.show(
            L10n.of(navigatorKey.currentContext!).bookSyncStatusUploadFailed);
        AnxLog.severe('Failed to upload book\n$e');
        rethrow;
      }
    }

    if (syncStatus.remoteOnly.contains(book.id)) {
      AnxToast.show(
          L10n.of(navigatorKey.currentContext!).bookSyncStatusSpaceReleased);
      return;
    } else if (syncStatus.both.contains(book.id)) {
      await deleteLocalBook();
      ref.read(syncStatusProvider.notifier).refresh();
    } else {
      try {
        await uploadBook();
        await deleteLocalBook();
      } catch (e) {
        AnxToast.show(
            L10n.of(navigatorKey.currentContext!).bookSyncStatusUploadFailed);
      }
    }
  }

  Future<void> downloadMultipleBooks(List<int> bookIds) async {
    AnxLog.info(
        'WebDAV: Starting download for ${bookIds.length} remote books.');
    int successCount = 0;
    int failCount = 0;

    try {
      final client = _syncClient;
      if (client != null) {
        await client.ping();
      } else {
        throw Exception('No sync client configured');
      }
    } catch (e) {
      AnxLog.severe(
          'WebDAV connection failed before batch download, ping failed\n${e.toString()}');
      return;
    }

    for (final bookId in bookIds) {
      try {
        final book = await bookDao.selectBookById(bookId);
        AnxLog.info('WebDAV: Downloading book ID $bookId: ${book.title}');
        await _downloadBook(book);
        successCount++;
      } catch (e) {
        AnxLog.severe('WebDAV: Failed to download book ID $bookId: $e');
        failCount++;
      }
    }

    AnxLog.info(L10n.of(navigatorKey.currentContext!)
        .webdavBatchDownloadFinishedReport(successCount, failCount));
    AnxToast.show(L10n.of(navigatorKey.currentContext!)
        .webdavBatchDownloadFinishedReport(successCount, failCount));
  }

  Future<void> _downloadBook(Book book) async {
    try {
      AnxToast.show(L10n.of(navigatorKey.currentContext!)
          .bookSyncStatusDownloadingBook(book.filePath));
      final remotePath = 'anx/data/${book.filePath}';
      final localPath = getBasePath(book.filePath);
      await downloadFile(remotePath, localPath);
    } catch (e) {
      AnxToast.show(
          L10n.of(navigatorKey.currentContext!).bookSyncStatusDownloadFailed);
      AnxLog.severe('Failed to download book\n$e');
      rethrow;
    }
  }

  Future<bool> isCurrentEmpty() async {
    List<String> currentBooks = await bookDao.getCurrentBooks();
    List<String> currentCover = await bookDao.getCurrentCover();
    List<String> totalCurrentFiles = [...currentCover, ...currentBooks];
    return totalCurrentFiles.isEmpty;
  }

  /// Get available database backup list
  Future<List<String>> getAvailableBackups() async {
    return await DatabaseSyncManager.getAvailableBackups();
  }

  /// Show database backup management dialog
  Future<void> showBackupManagementDialog() async {
    try {
      final backups = await getAvailableBackups();

      await SmartDialog.show(
        builder: (context) => AlertDialog(
          title: Text(L10n.of(context).databaseBackupManagement),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(L10n.of(context).availableBackups),
                const SizedBox(height: 12),
                if (backups.isEmpty)
                  Text(
                    L10n.of(context).noBackupsAvailable,
                    style: const TextStyle(color: Colors.grey),
                  )
                else
                  SizedBox(
                    height: 200,
                    child: ListView.builder(
                      itemCount: backups.length,
                      itemBuilder: (context, index) {
                        final backup = backups[index];
                        final fileName = backup.split('/').last;
                        final timestamp = fileName
                            .replaceAll('backup_database_', '')
                            .replaceAll('.db', '');

                        return ListTile(
                          title: Text('Backup ${index + 1}'),
                          subtitle: Text(timestamp),
                          trailing: ElevatedButton(
                            onPressed: () async {
                              // Navigator.of(context).pop();
                              await _restoreFromBackup(backup);
                            },
                            child: Text(L10n.of(context).restore),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(L10n.of(context).commonCancel),
            ),
          ],
        ),
      );
    } catch (e) {
      AnxLog.severe('Failed to show backup management dialog: $e');
      AnxToast.show('Failed to get backup list: $e');
    }
  }

  /// Restore database from specified backup
  Future<void> _restoreFromBackup(String backupPath) async {
    try {
      final databasePath = await getAnxDataBasesPath();
      final localDbPath = join(databasePath, 'app_database.db');

      // Confirmation dialog
      final confirmed = await SmartDialog.show<bool>(
        builder: (context) => AlertDialog(
          title: Text(L10n.of(context).confirmRestore),
          content: Text(L10n.of(context).restoreWarning),
          actions: [
            TextButton(
              onPressed: () => SmartDialog.dismiss(result: false),
              child: Text(L10n.of(context).commonCancel),
            ),
            FilledButton(
              onPressed: () => SmartDialog.dismiss(result: true),
              child: Text(L10n.of(context).commonConfirm),
            ),
          ],
        ),
      );

      if (confirmed != true) return;

      // Execute restore
      await DBHelper.close();
      await io.File(backupPath).copy(localDbPath);
      await DBHelper().initDB();

      // Refresh related providers
      try {
        ref.read(bookListProvider.notifier).refresh();
        ref.read(groupDaoProvider.notifier).refresh();
      } catch (e) {
        AnxLog.info('Failed to refresh providers after restore: $e');
      }

      AnxToast.show(L10n.of(navigatorKey.currentContext!).restoreSuccess);
      AnxLog.info('Database restored from backup: $backupPath');
    } catch (e) {
      AnxLog.severe('Failed to restore from backup: $e');
      AnxToast.show('Restore failed: $e');
    }
  }

  Future<void> _showSyncAbortedDialog() async {
    await SmartDialog.show(
      builder: (context) => AlertDialog(
        title: Text(L10n.of(context).webdavSyncAborted),
        content: Text(L10n.of(context).webdavSyncAbortedContent),
        actions: [
          TextButton(
            onPressed: () {
              SmartDialog.dismiss();
            },
            child: Text(L10n.of(context).commonOk),
          ),
        ],
      ),
    );
  }
}
