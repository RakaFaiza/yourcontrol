import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();
  static const String _databaseName = 'your_control.db';
  static const int _databaseVersion = 5;

  Future<Database>? _databaseFuture;

  Future<Database> get database {
    final existingDatabase = _databaseFuture;
    if (existingDatabase != null) {
      return existingDatabase;
    }

    final databaseFuture = _openDatabase();
    _databaseFuture = databaseFuture;
    return databaseFuture;
  }

  Future<Database> _openDatabase() async {
    final databasePath = await getDatabasesPath();
    return openDatabase(
      path.join(databasePath, _databaseName),
      version: _databaseVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE app_metadata (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        await _createTodosTable(db);
        await _createFinanceTables(db);
        await _createHabitTables(db);
        await _createSecretNotesTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createTodosTable(db);
        }
        if (oldVersion < 3) {
          await _createFinanceTables(db);
        }
        if (oldVersion < 4) {
          await _createHabitTables(db);
        }
        if (oldVersion < 5) {
          await _createSecretNotesTable(db);
        }
      },
    );
  }

  Future<void> _createTodosTable(DatabaseExecutor db) {
    return db.execute('''
      CREATE TABLE todos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        due_date TEXT NOT NULL,
        is_completed INTEGER NOT NULL DEFAULT 0,
        completed_at TEXT
      )
    ''');
  }

  Future<void> _createFinanceTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE savings_accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        balance INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        account_id INTEGER NOT NULL,
        type TEXT NOT NULL CHECK (type IN ('IN', 'OUT')),
        amount INTEGER NOT NULL,
        reason TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (account_id) REFERENCES savings_accounts (id)
          ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX transactions_account_created_at '
      'ON transactions (account_id, created_at DESC)',
    );
  }

  Future<void> _createHabitTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE habits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL CHECK (type IN ('GOOD', 'BAD')),
        effort_count INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE habit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        habit_id INTEGER NOT NULL,
        effort_number INTEGER NOT NULL,
        reason TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (habit_id) REFERENCES habits (id)
          ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX habit_logs_habit_effort '
      'ON habit_logs (habit_id, effort_number DESC)',
    );
  }

  Future<void> _createSecretNotesTable(DatabaseExecutor db) {
    return db.execute('''
      CREATE TABLE secret_notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        encrypted_content TEXT NOT NULL,
        salt TEXT NOT NULL,
        iv TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<String> get databaseFilePath async {
    final databasePath = await getDatabasesPath();
    return path.join(databasePath, _databaseName);
  }

  Future<void> close() async {
    final currentDatabaseFuture = _databaseFuture;
    if (currentDatabaseFuture == null) return;

    try {
      final db = await currentDatabaseFuture;
      await db.close();
    } finally {
      if (identical(_databaseFuture, currentDatabaseFuture)) {
        _databaseFuture = null;
      }
    }
  }

  Future<void> initialize() async {
    await database;
  }
}
