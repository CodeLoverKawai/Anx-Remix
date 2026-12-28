import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  group('PrefsSafe', () {
    test('stores, verifies, updates, and clears salted SHA-256 PIN', () {
      expect(Prefs().hasSafePin, isFalse);
      expect(Prefs().verifySafePin('1234'), isFalse);

      Prefs().setSafePin('1234');
      expect(Prefs().hasSafePin, isTrue);
      expect(Prefs().verifySafePin('1234'), isTrue);
      expect(Prefs().verifySafePin(' 1234 '), isTrue);
      expect(Prefs().verifySafePin('9999'), isFalse);

      // Raw PIN is never stored in plain text
      expect(Prefs().prefs.getString('safePinHash'), isNot('1234'));
      expect(Prefs().prefs.getString('safePinHash')?.length, 64);

      Prefs().setSafePin('abcd');
      expect(Prefs().verifySafePin('1234'), isFalse);
      expect(Prefs().verifySafePin('abcd'), isTrue);

      Prefs().clearSafePin();
      expect(Prefs().hasSafePin, isFalse);
      expect(Prefs().verifySafePin('abcd'), isFalse);
    });

    test('adds, checks, and removes safeBookIds cleanly', () {
      expect(Prefs().safeBookIds, isEmpty);
      expect(Prefs().isBookInSafe(10), isFalse);

      Prefs().addBooksToSafe([10, 42, 7]);
      expect(Prefs().safeBookIds, {7, 10, 42});
      expect(Prefs().isBookInSafe(10), isTrue);
      expect(Prefs().isBookInSafe(99), isFalse);

      Prefs().removeBooksFromSafe([10]);
      expect(Prefs().safeBookIds, {7, 42});
      expect(Prefs().isBookInSafe(10), isFalse);
    });

    test('bunkerLocalOnly defaults true and Bunker keys stay excluded from sync',
        () async {
      expect(Prefs().bunkerLocalOnly, isTrue);
      expect(Prefs().bunkerBiometricEnabled, isFalse);

      Prefs().setSafePin('4321');
      Prefs().addBooksToSafe([5, 9]);
      Prefs().bunkerBiometricEnabled = true;

      final syncMap = await Prefs().buildPrefsBackupMapForSync();
      expect(syncMap.containsKey('safeBookIds'), isFalse);
      expect(syncMap.containsKey('safePinHash'), isFalse);
      expect(syncMap.containsKey('safePinSalt'), isFalse);
      expect(syncMap.containsKey('bunkerLocalOnly'), isFalse);
      expect(syncMap.containsKey('bunkerBiometricEnabled'), isFalse);
    });
  });
}
