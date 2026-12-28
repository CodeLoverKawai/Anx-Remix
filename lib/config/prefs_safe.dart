part of 'shared_preference_provider.dart';

/// In-memory flag indicating whether the user is currently inside the unlocked
/// Bunker view. Never persisted to disk so the app always starts in public mode.
class BunkerScope {
  static bool isActive = false;
}

extension PrefsSafe on Prefs {
  static const String _safeBookIdsKey = 'safeBookIds';
  static const String _safePinHashKey = 'safePinHash';
  static const String _safePinSaltKey = 'safePinSalt';

  Set<int> get safeBookIds {
    try {
      final raw = prefs.getStringList(_safeBookIdsKey);
      if (raw == null || raw.isEmpty) return <int>{};
      return raw
          .map((e) => int.tryParse(e))
          .whereType<int>()
          .toSet();
    } catch (_) {
      return <int>{};
    }
  }

  set safeBookIds(Set<int> ids) {
    final sorted = ids.toList()..sort();
    prefs.setStringList(
      _safeBookIdsKey,
      sorted.map((e) => e.toString()).toList(growable: false),
    );
    notifyListeners();
  }

  bool isBookInSafe(int bookId) => safeBookIds.contains(bookId);

  void addBooksToSafe(Iterable<int> bookIds) {
    final next = safeBookIds..addAll(bookIds);
    safeBookIds = next;
  }

  void removeBooksFromSafe(Iterable<int> bookIds) {
    final next = safeBookIds..removeAll(bookIds);
    safeBookIds = next;
  }

  bool get hasSafePin {
    try {
      final hash = prefs.getString(_safePinHashKey);
      return hash != null && hash.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  String _hashSafePin(String pin, String salt) {
    final bytes = utf8.encode('$salt::$pin');
    return sha256.convert(bytes).toString();
  }

  void setSafePin(String pin) {
    final trimmed = pin.trim();
    if (trimmed.isEmpty) return;
    final salt =
        '${DateTime.now().microsecondsSinceEpoch}_${trimmed.length}_anx_safe';
    final hash = _hashSafePin(trimmed, salt);
    prefs.setString(_safePinSaltKey, salt);
    prefs.setString(_safePinHashKey, hash);
    notifyListeners();
  }

  bool verifySafePin(String pin) {
    final storedHash = prefs.getString(_safePinHashKey);
    final storedSalt = prefs.getString(_safePinSaltKey);
    if (storedHash == null ||
        storedHash.isEmpty ||
        storedSalt == null ||
        storedSalt.isEmpty) {
      return false;
    }
    return _hashSafePin(pin.trim(), storedSalt) == storedHash;
  }

  void clearSafePin() {
    prefs.remove(_safePinHashKey);
    prefs.remove(_safePinSaltKey);
    notifyListeners();
  }

  /// When `true` (default), Bunker books, notes, reading sessions, files, and
  /// covers remain strictly local to this device and are stripped from remote
  /// DB/file sync while preserved across remote DB downloads.
  bool get bunkerLocalOnly {
    try {
      return prefs.getBool('bunkerLocalOnly') ?? true;
    } catch (_) {
      return true;
    }
  }

  set bunkerLocalOnly(bool value) {
    prefs.setBool('bunkerLocalOnly', value);
    notifyListeners();
  }

  /// Whether biometric unlock (fingerprint/face on Android/iOS) is enabled
  /// for the Bunker on this device.
  bool get bunkerBiometricEnabled {
    try {
      return prefs.getBool('bunkerBiometricEnabled') ?? false;
    } catch (_) {
      return false;
    }
  }

  set bunkerBiometricEnabled(bool value) {
    prefs.setBool('bunkerBiometricEnabled', value);
    notifyListeners();
  }
}
