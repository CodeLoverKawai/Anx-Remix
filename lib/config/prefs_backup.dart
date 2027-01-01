part of 'shared_preference_provider.dart';

extension PrefsBackup on Prefs {
  Future<Map<String, dynamic>> buildPrefsBackupMap() async {
    Map<String, Object?>? encodePrefsBackupEntry(Object? value) {
      if (value is bool) {
        return <String, Object?>{
          _prefsBackupEntryTypeKey: 'bool',
          _prefsBackupEntryValueKey: value,
        };
      }
      if (value is int) {
        return <String, Object?>{
          _prefsBackupEntryTypeKey: 'int',
          _prefsBackupEntryValueKey: value,
        };
      }
      if (value is double) {
        return <String, Object?>{
          _prefsBackupEntryTypeKey: 'double',
          _prefsBackupEntryValueKey: value,
        };
      }
      if (value is String) {
        return <String, Object?>{
          _prefsBackupEntryTypeKey: 'string',
          _prefsBackupEntryValueKey: value,
        };
      }
      if (value is List) {
        final bool allStrings =
            value.every((dynamic element) => element is String);
        if (allStrings) {
          return <String, Object?>{
            _prefsBackupEntryTypeKey: 'stringList',
            _prefsBackupEntryValueKey:
                List<String>.from(value, growable: false),
          };
        }
      }
      return null;
    }

    final Map<String, dynamic> backup = <String, dynamic>{
      prefsBackupVersionKey: prefsBackupSchemaVersion,
    };
    for (final String key in prefs.getKeys()) {
      final Object? value = prefs.get(key);
      final Map<String, Object?>? encoded = encodePrefsBackupEntry(value);
      if (encoded != null) {
        backup[key] = encoded;
      }
    }
    return backup;
  }

  Future<void> applyPrefsBackupMap(Map<String, dynamic> backup) async {
    for (final MapEntry<String, dynamic> entry in backup.entries) {
      final String key = entry.key;
      if (key == prefsBackupVersionKey ||
          _prefsImportSkipKeys.contains(key) ||
          (key == 'safeBookIds' && bunkerLocalOnly)) {
        continue;
      }
      final dynamic entryValue = entry.value;
      if (entryValue is! Map) continue;
      final dynamic type = entryValue[_prefsBackupEntryTypeKey];
      final dynamic value = entryValue[_prefsBackupEntryValueKey];
      if (type is! String) continue;
      switch (type) {
        case 'bool':
          if (value is bool) await prefs.setBool(key, value);
          break;
        case 'int':
          if (value is int) await prefs.setInt(key, value);
          break;
        case 'double':
          if (value is num) await prefs.setDouble(key, value.toDouble());
          break;
        case 'string':
          if (value is String) await prefs.setString(key, value);
          break;
        case 'stringList':
          if (value is List) {
            final List<String> list =
                value.map((dynamic v) => v as String).toList();
            await prefs.setStringList(key, list);
          }
          break;
        default:
          continue;
      }
    }
    notifyListeners();
  }

  Future<Map<String, dynamic>> buildPrefsBackupMapForSync() async {
    final Map<String, dynamic> backup = await buildPrefsBackupMap();
    final excludeKeys = {
      'webdavUrl',
      'webdavUsername',
      'webdavPassword',
      'webdavStatus',
      'syncProtocol',
      'iapPurchaseStatus',
      'iapLastCheckTime',
      'webdavInfo',
      'calibreInfo',
      'gdriveInfo',
      'prefsLastChangedTime',
      'safePinHash',
      'safePinSalt',
      if (bunkerLocalOnly) 'safeBookIds',
      'bunkerLocalOnly',
      'bunkerBiometricEnabled',
      'vpnStarting',
      'ttsService',
      'isSystemTts',
      'onlineTtsService',
      'ttsVoiceModel_system',
    };
    backup.removeWhere((key, value) => excludeKeys.contains(key));

    // When Bunker is local-only, strip Bunker book IDs from reread history
    // before uploading so private Bunker books never leak to remote prefs.
    if (bunkerLocalOnly && backup.containsKey('bookRereadHistory')) {
      final entry = backup['bookRereadHistory'];
      final safeIds = safeBookIds;
      if (entry is Map && safeIds.isNotEmpty) {
        final raw = entry[_prefsBackupEntryValueKey];
        if (raw is String) {
          try {
            final decoded = jsonDecode(raw);
            if (decoded is Map) {
              final filtered = <String, dynamic>{};
              for (final kv in decoded.entries) {
                final id = int.tryParse(kv.key.toString());
                if (id == null || !safeIds.contains(id)) {
                  filtered[kv.key.toString()] = kv.value;
                }
              }
              backup['bookRereadHistory'] = {
                ...entry,
                _prefsBackupEntryValueKey: jsonEncode(filtered),
              };
            }
          } catch (_) {}
        }
      }
    }

    return backup;
  }

  Future<void> applyPrefsBackupMapForSync(Map<String, dynamic> backup) async {
    // Preserve local Bunker reread entries when Bunker is local-only.
    final preservedBunkerRereads = <int, List<DateTime>>{};
    if (bunkerLocalOnly) {
      final safeIds = safeBookIds;
      if (safeIds.isNotEmpty) {
        for (final entry in allRereadHistory.entries) {
          if (safeIds.contains(entry.key)) {
            preservedBunkerRereads[entry.key] = entry.value;
          }
        }
      }
    }

    _isImporting = true;
    try {
      await applyPrefsBackupMap(backup);
      if (preservedBunkerRereads.isNotEmpty) {
        final merged = Map<int, List<DateTime>>.from(
          allRereadHistory.map((k, v) => MapEntry(k, List<DateTime>.from(v))),
        );
        for (final entry in preservedBunkerRereads.entries) {
          merged[entry.key] = entry.value;
        }
        _saveRereadHistory(merged);
      }
    } finally {
      _isImporting = false;
    }
  }
}
