import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

bool _ffiInitialized = false;

/// Opens a fresh in-memory SQLite database upgraded to [currentDbVersion]
/// and registers it on [DBHelper.databaseForTest].
Future<Database> openTestDatabase() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  await Prefs().initPrefs();

  if (!_ffiInitialized) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    _ffiInitialized = true;
  }

  final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
  DBHelper.databaseForTest = db;
  await DBHelper().onUpgradeDatabase(db, 0, currentDbVersion);
  return db;
}

Future<void> closeTestDatabase() async {
  await DBHelper.close();
}
