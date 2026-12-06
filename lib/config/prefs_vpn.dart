part of 'shared_preference_provider.dart';

extension PrefsVpn on Prefs {
  bool get vpnEnabled => prefs.getBool('vpnEnabled') ?? false;

  set vpnEnabled(bool value) {
    prefs.setBool('vpnEnabled', value);
    notifyListeners();
  }

  String get vpnProvider => prefs.getString('vpnProvider') ?? 'tailscale';

  set vpnProvider(String value) {
    prefs.setString('vpnProvider', value);
    notifyListeners();
  }

  String get vpnAuthKey => prefs.getString('vpnAuthKey') ?? '';

  set vpnAuthKey(String value) {
    prefs.setString('vpnAuthKey', value.trim());
    notifyListeners();
  }

  String get vpnHostname => prefs.getString('vpnHostname') ?? 'anx-remix';

  set vpnHostname(String value) {
    final trimmed = value.trim();
    prefs.setString('vpnHostname', trimmed.isEmpty ? 'anx-remix' : trimmed);
    notifyListeners();
  }

  String get vpnControlUrl => prefs.getString('vpnControlUrl') ?? '';

  set vpnControlUrl(String value) {
    prefs.setString('vpnControlUrl', value.trim());
    notifyListeners();
  }

  bool get vpnAutoConnect => prefs.getBool('vpnAutoConnect') ?? true;

  set vpnAutoConnect(bool value) {
    prefs.setBool('vpnAutoConnect', value);
    notifyListeners();
  }

  bool get vpnStarting => prefs.getBool('vpnStarting') ?? false;

  set vpnStarting(bool value) {
    prefs.setBool('vpnStarting', value);
  }
}
