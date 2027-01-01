part of 'shared_preference_provider.dart';

extension PrefsAffinite on Prefs {
  static const String _bunkerBubbleEnabledKey = 'bunkerBubbleEnabled';
  static const String _affiniteModuleEnabledKey = 'affiniteModuleEnabled';
  static const String _affiniteCustomUrlKey = 'affiniteCustomUrl';

  /// Individual toggle to show/hide the Bunker quick-access icon bubble.
  bool get bunkerBubbleEnabled {
    try {
      return prefs.getBool(_bunkerBubbleEnabledKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  set bunkerBubbleEnabled(bool value) {
    prefs.setBool(_bunkerBubbleEnabledKey, value);
    notifyListeners();
  }

  /// Individual toggle to enable/disable the embedded offline AFFiNITe module
  /// and its quick-access icon bubble.
  bool get affiniteModuleEnabled {
    try {
      return prefs.getBool(_affiniteModuleEnabledKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  set affiniteModuleEnabled(bool value) {
    prefs.setBool(_affiniteModuleEnabledKey, value);
    notifyListeners();
  }

  /// Optional custom AFFiNITe Selfhost server URL (e.g. http://192.168.1.50:5320).
  /// When empty, AFFiNITe runs 100% offline using the embedded mobile bundle
  /// served locally over loopback.
  String get affiniteCustomUrl {
    try {
      return prefs.getString(_affiniteCustomUrlKey)?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  set affiniteCustomUrl(String value) {
    final trimmed = value.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) {
      prefs.remove(_affiniteCustomUrlKey);
    } else {
      prefs.setString(_affiniteCustomUrlKey, trimmed);
    }
    notifyListeners();
  }
}
