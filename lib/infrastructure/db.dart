import 'package:notel/infrastructure/settings_repository.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class Db {
  static const databaseName = 'notel.db';
  static const debugDatabaseName = 'notel_debug.db';
  static const noteTable = "Note";
  static const settingsTable = "Settings";
  static const categoryTable = "Category";
  static const commentTable = "NoteComment";

  // ignore: null_check_always_fails
  static Database instance = null!;

  static Future<void> _upgradeDatabase(db, oldVersion, newVersion) async {
    if (oldVersion < 2) {
      await _version2(db);
    }

    if (oldVersion < 3) {
      await _version3(db);
    }

    if (oldVersion < 4) {
      await _version4(db);
    }

    if (oldVersion < 5) {
      await _version5(db);
    }
    if (oldVersion < 6) {
      await _version6(db);
    }
    if (oldVersion < 7) {
      await _version7(db);
    }
    if (oldVersion < 8) {
      await _version8(db);
    }
    if (oldVersion < 9) {
      await _version9(db);
    }
    if (oldVersion < 10) {
      await _version10(db);
    }
  }

  static Future<void> _setupDatabase(Database db, int version) async {
    await db.execute("""CREATE TABLE Note(
  id INTEGER PRIMARY KEY, text TEXT, date TEXT
  )""");

    await _version2(db);
    await _version3(db);
    await _version4(db);
    await _version5(db);
    await _version6(db);
    await _version7(db);
    await _version8(db);
    await _version9(db);
    await _version10(db);
  }

  static Future<void> _version2(Database db) async {
    await db.execute("""CREATE TABLE Settings(
  id TEXT PRIMARY KEY, value TEXT
  )""");

    await SettingsRepository(db).insertOrUpdate(BoolSettings.hideNoteTextKey,
        BoolSettings(BoolSettings.hideNoteTextKey, false).toMap);
  }

  static Future<void> _version3(Database db) async {
    await db.execute("""ALTER TABLE Note
  ADD COLUMN title TEXT""");
  }

  static Future<void> _version4(Database db) async {
    await db.execute("""ALTER TABLE Note
  ADD COLUMN lastModified TEXT""");
  }

  static Future<void> _version5(Database db) async {
    await db.execute("""CREATE TABLE IF NOT EXISTS Category(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL
  )""");
    final columns = await db.rawQuery("PRAGMA table_info(Note)");
    final hasCategoryId = columns.any((c) => c['name'] == 'categoryId');
    if (!hasCategoryId) {
      await db.execute("ALTER TABLE Note ADD COLUMN categoryId INTEGER");
    }
  }

  static Future<void> _version6(Database db) async {
    final columns = await db.rawQuery("PRAGMA table_info(Note)");
    if (!columns.any((c) => c['name'] == 'hidden')) {
      await db.execute(
          "ALTER TABLE Note ADD COLUMN hidden INTEGER NOT NULL DEFAULT 0");
    }
  }

  static Future<void> _version7(Database db) async {
    final columns = await db.rawQuery("PRAGMA table_info(Category)");
    if (!columns.any((c) => c['name'] == 'sortOrder')) {
      await db.execute(
          "ALTER TABLE Category ADD COLUMN sortOrder INTEGER NOT NULL DEFAULT 0");
      // Keep the current order stable for existing categories during the upgrade.
      await db.execute("UPDATE Category SET sortOrder = id");
    }
    if (!columns.any((c) => c['name'] == 'showNoteDate')) {
      await db.execute(
          "ALTER TABLE Category ADD COLUMN showNoteDate INTEGER NOT NULL DEFAULT 1");
    }
    if (!columns.any((c) => c['name'] == 'showLastModified')) {
      await db
          .execute("ALTER TABLE Category ADD COLUMN showLastModified INTEGER");
    }
  }

  static Future<void> _version8(Database db) async {
    final columns = await db.rawQuery("PRAGMA table_info(Category)");
    if (!columns.any((c) => c['name'] == 'iconKey')) {
      await db.execute(
          "ALTER TABLE Category ADD COLUMN iconKey TEXT NOT NULL DEFAULT 'folder_outlined'");
    }
    if (!columns.any((c) => c['name'] == 'iconColor')) {
      await db.execute("ALTER TABLE Category ADD COLUMN iconColor INTEGER");
    }
  }

  static Future<void> _version9(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $commentTable(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        noteId INTEGER NOT NULL,
        parentId INTEGER,
        quotedText TEXT NOT NULL,
        startOffset INTEGER NOT NULL,
        endOffset INTEGER NOT NULL,
        body TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_${commentTable}_noteId ON $commentTable(noteId)',
    );
  }

  static Future<void> _version10(Database db) async {
    // Remove reply rows (parentId IS NOT NULL) — replies are no longer supported.
    try {
      await db.delete(commentTable, where: 'parentId IS NOT NULL');
    } catch (_) {
      // Table may not exist yet on fresh installs going through _setupDatabase.
    }
  }

  static Future initialize({bool useDebugDatabase = false}) async {
    final documentsDirectory = await getApplicationDocumentsDirectory();
    final dbName = useDebugDatabase ? debugDatabaseName : databaseName;
    instance = await openDatabase(path.join(documentsDirectory.path, dbName),
        onCreate: _setupDatabase,
        onUpgrade: _upgradeDatabase, onOpen: (db) async {
      await db.execute("""CREATE TABLE IF NOT EXISTS Category(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            sortOrder INTEGER NOT NULL DEFAULT 0,
            showNoteDate INTEGER NOT NULL DEFAULT 1,
            showLastModified INTEGER,
            iconKey TEXT NOT NULL DEFAULT 'folder_outlined',
            iconColor INTEGER
          )""");
      final columns = await db.rawQuery("PRAGMA table_info(Note)");
      final hasCategoryId = columns.any((c) => c['name'] == 'categoryId');
      if (!hasCategoryId) {
        await db.execute("ALTER TABLE Note ADD COLUMN categoryId INTEGER");
      }
      final hasLastModified = columns.any((c) => c['name'] == 'lastModified');
      if (!hasLastModified) {
        await db.execute("ALTER TABLE Note ADD COLUMN lastModified TEXT");
      }
      final hasHidden = columns.any((c) => c['name'] == 'hidden');
      if (!hasHidden) {
        await db.execute(
            "ALTER TABLE Note ADD COLUMN hidden INTEGER NOT NULL DEFAULT 0");
      }
      await _version7(db);
      await _version8(db);
      await _version9(db);
      await _version10(db);
    }, version: 10);
  }
}
