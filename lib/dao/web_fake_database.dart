import 'package:sqflite_common/sqlite_api.dart';

class _EmptyQueryCursor implements QueryCursor {
  @override
  Future<bool> moveNext() async => false;

  @override
  Map<String, Object?> get current => const <String, Object?>{};

  @override
  Future<void> close() async {}
}

mixin _WebFakeDatabaseExecutorMixin implements DatabaseExecutor {
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {}

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) async => 0;

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async =>
      0;

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async =>
      <Map<String, Object?>>[];

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async =>
      <Map<String, Object?>>[];

  @override
  Future<QueryCursor> rawQueryCursor(
    String sql,
    List<Object?>? arguments, {
    int? bufferSize,
  }) async =>
      _EmptyQueryCursor();

  @override
  Future<QueryCursor> queryCursor(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
    int? bufferSize,
  }) async =>
      _EmptyQueryCursor();

  @override
  Future<int> rawUpdate(String sql, [List<Object?>? arguments]) async => 0;

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) async =>
      0;

  @override
  Future<int> rawDelete(String sql, [List<Object?>? arguments]) async => 0;

  @override
  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async =>
      0;

  @override
  Batch batch() => WebFakeBatch();
}

/// Typed, minification-safe in-memory no-op [Database] used on Web where
/// `sqflite` is unavailable.
class WebFakeDatabase
    with _WebFakeDatabaseExecutorMixin
    implements Database {
  @override
  Database get database => this;

  @override
  String get path => ':memory:';

  @override
  bool get isOpen => true;

  @override
  Future<void> close() async {}

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) {
    return action(WebFakeTransaction(this));
  }

  @override
  Future<T> readTransaction<T>(Future<T> Function(Transaction txn) action) {
    return action(WebFakeTransaction(this));
  }

  @override
  @Deprecated('Dev only')
  Future<T> devInvokeMethod<T>(String method, [Object? arguments]) {
    throw UnsupportedError('devInvokeMethod is not supported on Web');
  }

  @override
  @Deprecated('Dev only')
  Future<T> devInvokeSqlMethod<T>(
    String method,
    String sql, [
    List<Object?>? arguments,
  ]) {
    throw UnsupportedError('devInvokeSqlMethod is not supported on Web');
  }
}

/// Typed no-op [Transaction] for [WebFakeDatabase].
class WebFakeTransaction
    with _WebFakeDatabaseExecutorMixin
    implements Transaction {
  WebFakeTransaction(this._database);

  final Database _database;

  @override
  Database get database => _database;
}

/// Typed no-op [Batch] for [WebFakeDatabase].
class WebFakeBatch implements Batch {
  int _length = 0;

  @override
  int get length => _length;

  @override
  Future<List<Object?>> commit({
    bool? exclusive,
    bool? noResult,
    bool? continueOnError,
  }) async =>
      <Object?>[];

  @override
  Future<List<Object?>> apply({bool? noResult, bool? continueOnError}) async =>
      <Object?>[];

  @override
  void rawInsert(String sql, [List<Object?>? arguments]) {
    _length++;
  }

  @override
  void insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) {
    _length++;
  }

  @override
  void rawUpdate(String sql, [List<Object?>? arguments]) {
    _length++;
  }

  @override
  void update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) {
    _length++;
  }

  @override
  void rawDelete(String sql, [List<Object?>? arguments]) {
    _length++;
  }

  @override
  void delete(String table, {String? where, List<Object?>? whereArgs}) {
    _length++;
  }

  @override
  void execute(String sql, [List<Object?>? arguments]) {
    _length++;
  }

  @override
  void query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    _length++;
  }

  @override
  void rawQuery(String sql, [List<Object?>? arguments]) {
    _length++;
  }
}
