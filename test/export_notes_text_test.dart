import 'package:flutter_test/flutter_test.dart';
import 'package:notel/infrastructure/date_only.dart';
import 'package:notel/infrastructure/db.dart';
import 'package:notel/settings_page/settings_page_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Database db;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE Category(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              sortOrder INTEGER NOT NULL DEFAULT 0,
              showNoteDate INTEGER NOT NULL DEFAULT 1,
              showLastModified INTEGER
            )
          ''');
          await db.execute('''
            CREATE TABLE Note(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              title TEXT,
              text TEXT,
              date TEXT,
              lastModified TEXT,
              categoryId INTEGER,
              hidden INTEGER NOT NULL DEFAULT 0
            )
          ''');
        },
      ),
    );
    Db.instance = db;
  });

  tearDown(() async {
    await db.close();
  });

  test('exportNotesAsText includes only non-category notes across full range',
      () async {
    await db.insert('Category', {'id': 1, 'name': 'Shopping List'});

    await db.insert('Note', {
      'title': null,
      'text': r'[{"insert":"Oct 1 entry\n"}]',
      'date': '2026-10-01',
      'categoryId': null,
    });
    await db.insert('Note', {
      'title': 'Milk',
      'text': r'[{"insert":"2 liters\n"}]',
      'date': '2026-10-15',
      'categoryId': 1,
    });
    await db.insert('Note', {
      'title': null,
      'text': r'[{"insert":"Nov entry\n"}]',
      'date': '2026-11-20',
      'categoryId': null,
    });
    await db.insert('Note', {
      'title': 'Dec summary',
      'text': r'[{"insert":"Dec 26 entry\n"}]',
      'date': '2026-12-26',
      'categoryId': null,
    });
    await db.insert('Note', {
      'title': null,
      'text': r'[{"insert":"Sept entry\n"}]',
      'date': '2026-09-30',
      'categoryId': null,
    });

    final result = await SettingsPageRepository.exportNotesAsText(
      const DateOnly(2026, 10, 1),
      const DateOnly(2026, 12, 26),
    );

    expect(result, contains('2026-10-01'));
    expect(result, contains('Oct 1 entry'));
    expect(result, contains('2026-11-20'));
    expect(result, contains('Nov entry'));
    expect(result, contains('2026-12-26 — Dec summary'));
    expect(result, contains('Dec 26 entry'));

    expect(result, isNot(contains('Milk')));
    expect(result, isNot(contains('2 liters')));
    expect(result, isNot(contains('Sept entry')));
  });
}
