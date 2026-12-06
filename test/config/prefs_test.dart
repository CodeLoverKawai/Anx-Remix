import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/sync_protocol.dart';
import 'package:anx_reader/providers/prefs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  test('provides expected defaults and persists themeMode', () {
    expect(Prefs().themeMode, ThemeMode.system);

    Prefs().saveThemeModeToPrefs('dark');
    expect(Prefs().themeMode, ThemeMode.dark);
  });

  test('prefsProvider exposes singleton Prefs and notifies Riverpod listeners',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    var notifications = 0;
    container.listen(prefsProvider, (_, __) => notifications++);

    final prefs = container.read(prefsProvider);
    expect(prefs, same(Prefs()));

    await prefs.saveThemeModeToPrefs('dark');
    expect(notifications, greaterThan(0));
    expect(container.read(prefsProvider).themeMode, ThemeMode.dark);
  });

  test('persists and retrieves sync configuration per protocol', () {
    Prefs().syncProtocol = SyncProtocol.webdav.name;
    Prefs().setSyncInfo(SyncProtocol.webdav, {
      'url': 'https://dav.example.com',
      'username': 'reader',
    });

    expect(Prefs().syncProtocol, 'webdav');
    final info = Prefs().getSyncInfo(SyncProtocol.webdav);
    expect(info['url'], 'https://dav.example.com');
    expect(info['username'], 'reader');
  });

  test('buildPrefsBackupMapForSync excludes prefsLastChangedTime', () async {
    Prefs().saveThemeModeToPrefs('light');
    final backup = await Prefs().buildPrefsBackupMapForSync();

    expect(backup.containsKey('prefsLastChangedTime'), isFalse);
    expect(backup['themeMode'], {'type': 'string', 'value': 'light'});
  });
}
