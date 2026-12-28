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

  test('PrefsTts persists volume, rate, service, and online config', () async {
    expect(Prefs().ttsVolume, 1.0);
    expect(Prefs().ttsService, 'system');

    Prefs().ttsVolume = 0.8;
    Prefs().ttsRate = 1.2;
    Prefs().ttsService = 'openai';
    await Prefs().saveOnlineTtsConfig('openai', {'voice': 'alloy'});

    expect(Prefs().ttsVolume, 0.8);
    expect(Prefs().ttsRate, 1.2);
    expect(Prefs().ttsService, 'openai');
    expect(Prefs().getOnlineTtsConfig('openai'), {'voice': 'alloy'});
  });

  test('TTS sync keeps active engine and system voice local while syncing provider configs',
      () async {
    Prefs().ttsService = 'openai';
    Prefs().setTtsVoiceModel('system', 'espeak-es');
    Prefs().setTtsVoiceModel('openai', 'alloy');
    await Prefs().saveOnlineTtsConfig('openai', {'apiKey': 'sk-test'});

    final syncMap = await Prefs().buildPrefsBackupMapForSync();
    expect(syncMap.containsKey('ttsService'), isFalse);
    expect(syncMap.containsKey('ttsVoiceModel_system'), isFalse);
    expect(syncMap.containsKey('onlineTtsConfig_openai'), isTrue);
    expect(syncMap.containsKey('ttsVoiceModel_openai'), isTrue);

    // Even if an older remote backup contains ttsService / system voice,
    // applying it must NOT overwrite this device's local selection.
    await Prefs().applyPrefsBackupMapForSync({
      'ttsService': {'type': 'string', 'value': 'system'},
      'ttsVoiceModel_system': {'type': 'string', 'value': 'android-voice'},
      'onlineTtsConfig_azure': {
        'type': 'string',
        'value': '{"region":"eastus"}',
      },
    });

    expect(Prefs().ttsService, 'openai');
    expect(Prefs().getTtsVoiceModel('system'), 'espeak-es');
    expect(Prefs().getOnlineTtsConfig('azure'), {'region': 'eastus'});
  });

  test('PrefsAi persists selected service, config, cache limit, and font size',
      () {
    expect(Prefs().selectedAiService, 'openai');
    expect(Prefs().maxAiCacheCount, 300);
    expect(Prefs().aiChatFontSize, 14.0);

    Prefs().selectedAiService = 'claude';
    Prefs().saveAiConfig('claude', {'model': 'sonnet'});
    Prefs().maxAiCacheCount = 500;
    Prefs().aiChatFontSize = 16.0;

    expect(Prefs().selectedAiService, 'claude');
    expect(Prefs().getAiConfig('claude'), {'model': 'sonnet'});
    expect(Prefs().maxAiCacheCount, 500);
    expect(Prefs().aiChatFontSize, 16.0);

    Prefs().deleteAiConfig('claude');
    expect(Prefs().getAiConfig('claude'), isEmpty);
  });

  test('dailyReadingGoalMinutes defaults to 30 and clamps to 5..360', () {
    expect(Prefs().dailyReadingGoalMinutes, 30);

    Prefs().dailyReadingGoalMinutes = 45;
    expect(Prefs().dailyReadingGoalMinutes, 45);

    Prefs().dailyReadingGoalMinutes = 1;
    expect(Prefs().dailyReadingGoalMinutes, 5);

    Prefs().dailyReadingGoalMinutes = 999;
    expect(Prefs().dailyReadingGoalMinutes, 360);
  });
}
