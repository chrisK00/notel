import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notel/home_page/category_icon_picker.dart';
import 'package:notel/home_page/category_drawer.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:notel/home_page/home_page.dart';
import 'package:notel/infrastructure/category_repository.dart';
import 'package:notel/infrastructure/date_only.dart';
import 'package:notel/infrastructure/db.dart';
import 'package:notel/note_page/edit_page.dart';
import 'package:notel/notes_provider.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await openDatabase(
      inMemoryDatabasePath,
      version: 5,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE Note(
            id INTEGER PRIMARY KEY,
            text TEXT,
            date TEXT,
            title TEXT,
            lastModified TEXT,
            categoryId INTEGER,
            hidden INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE Settings(
            id TEXT PRIMARY KEY,
            value TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS Category(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            sortOrder INTEGER NOT NULL DEFAULT 0,
            showNoteDate INTEGER NOT NULL DEFAULT 1,
            showLastModified INTEGER
          )
        ''');
      },
    );
    Db.instance = db;

    // Seed notes
    await db.insert('Note', {
      'id': 1,
      'title': 'Flutter Architecture',
      'text':
          r'[{"insert":"Deep dive into state management and performance\n"}]',
      'date': DateOnly.today().toString(),
      'lastModified': '2026-08-28 12:00:00.000',
      'categoryId': null,
    });

    await db.insert('Note', {
      'id': 2,
      'title': 'Grocery Run',
      'text': r'[{"insert":"Almond milk, avocados, dark chocolate\n"}]',
      'date': '2026-08-15',
      'lastModified': null,
      'categoryId': null,
    });

    await db.insert('Note', {
      'id': 3,
      'title': null,
      'text': r'[{"insert":"Quick note preview text\n"}]',
      'date': '2026-08-10',
      'lastModified': null,
      'categoryId': null,
    });

    // Default settings
    await db.insert('Settings', {'id': 'hideNoteText', 'value': 'false'});
    await db.insert('Settings', {'id': 'autoBackupEnabled', 'value': 'false'});
    await db.insert('Settings',
        {'id': 'lastExportReminder', 'value': DateTime.now().toString()});
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('HomePage displays note cards with title, date, and preview',
      (tester) async {
    final notesProvider = NotesProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: const MaterialApp(
          home: HomePage(),
        ),
      ),
    );

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    // Verify note titles are displayed
    expect(find.text('Flutter Architecture'), findsOneWidget);
    expect(find.text('Grocery Run'), findsOneWidget);

    // Verify note preview is displayed for note without title
    expect(find.text('Quick note preview text\n'), findsOneWidget);

    // Verify today's note displays 'today' label
    expect(find.text('today'), findsOneWidget);

    // Verify day numbers
    expect(find.text(DateOnly.today().day.toString()), findsWidgets);
    expect(find.text('15'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);

    // Verify last edited timestamp is shown for Note 1
    expect(find.textContaining('Last edited'), findsOneWidget);
  });

  testWidgets('Recently opened drawer shows date for untitled note',
      (tester) async {
    await tester.runAsync(() async {
      await db.insert('Settings', {
        'id': 'recentNoteId',
        'value': '3',
      });
    });
    final scaffoldKey = GlobalKey<ScaffoldState>();
    final notesProvider = NotesProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: MaterialApp(
          home: Scaffold(
            key: scaffoldKey,
            drawer: const CategoryDrawer(),
            body: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    scaffoldKey.currentState!.openDrawer();
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recently opened'), findsOneWidget);
    expect(find.text('10 Aug 2026'), findsOneWidget);
    expect(find.text('Quick note preview text'), findsNothing);
    expect(find.textContaining('{"insert"'), findsNothing);
  });

  testWidgets('Recently opened drawer shows title when note has title',
      (tester) async {
    await tester.runAsync(() async {
      await db.insert('Settings', {
        'id': 'recentNoteId',
        'value': '1',
      });
    });
    final scaffoldKey = GlobalKey<ScaffoldState>();
    final notesProvider = NotesProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: MaterialApp(
          home: Scaffold(
            key: scaffoldKey,
            drawer: const CategoryDrawer(),
            body: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    scaffoldKey.currentState!.openDrawer();
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recently opened'), findsOneWidget);
    expect(find.text('Flutter Architecture'), findsOneWidget);
  });

  testWidgets('long press opens note actions and can move a note to a folder',
      (tester) async {
    final category =
        await tester.runAsync(() => CategoryRepository.create('Work'));
    final notesProvider = NotesProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: const MaterialApp(home: HomePage()),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Flutter Architecture'));
    await tester.pumpAndSettle();
    expect(find.text('Move to folder'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    expect(find.text('Note details'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Flutter Architecture'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to folder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Work'));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    final rows = await tester.runAsync(
      () => db.query('Note', where: 'id = ?', whereArgs: [1]),
    );
    expect(rows!.single['categoryId'], category!.id);
    expect(find.text('Flutter Architecture'), findsOneWidget);
  });

  testWidgets('note card ripple is reset after leaving the note',
      (tester) async {
    final notesProvider = NotesProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: const MaterialApp(
          home: HomePage(),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    final noteText = find.text('Flutter Architecture');
    final noteCard =
        find.ancestor(of: noteText, matching: find.byType(InkWell));
    final initialInkWell = tester.widget<InkWell>(noteCard);
    final initialInkWellKey = initialInkWell.key;
    final onSurface = Theme.of(tester.element(noteCard)).colorScheme.onSurface;
    expect(initialInkWell.splashColor, onSurface.withOpacity(0.04));
    expect(initialInkWell.highlightColor, onSurface.withOpacity(0.03));

    await tester.tap(noteText);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    expect(find.byType(EditPage), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();

    final returnedNoteCard =
        find.ancestor(of: noteText, matching: find.byType(InkWell));
    expect(
        tester.widget<InkWell>(returnedNoteCard).key, isNot(initialInkWellKey));
  });

  testWidgets('HomePage search bar filters notes with 300ms debounce',
      (tester) async {
    final notesProvider = NotesProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: const MaterialApp(
          home: HomePage(),
        ),
      ),
    );

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    // Both notes should be visible initially
    expect(find.text('Flutter Architecture'), findsOneWidget);
    expect(find.text('Grocery Run'), findsOneWidget);

    // Type query into search bar
    final searchInput = find.byType(TextField).first;
    await tester.enterText(searchInput, 'Grocery');
    await tester.pump();

    // Before debounce (100ms), still showing both
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Flutter Architecture'), findsOneWidget);

    // Advance past 300ms debounce
    await tester.pump(const Duration(milliseconds: 250));
    // Let async DB query run
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    // Filtered: only 'Grocery Run' should be visible
    expect(find.text('Grocery Run'), findsOneWidget);
    expect(find.text('Flutter Architecture'), findsNothing);

    // Clear search
    final clearBtn = find.byIcon(Icons.clear);
    expect(clearBtn, findsOneWidget);
    await tester.tap(clearBtn);
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    // Both notes restored
    expect(find.text('Flutter Architecture'), findsOneWidget);
    expect(find.text('Grocery Run'), findsOneWidget);
  });

  testWidgets(
      'Category popup menu has compact sort options and visible headers',
      (tester) async {
    int catId = 0;
    await tester.runAsync(() async {
      catId = await db.insert('Category', {
        'name': 'Work',
        'showNoteDate': 0,
        'showLastModified': 1,
      });
      await db.insert('Note', {
        'id': 10,
        'title': 'Test Note In Category',
        'text': '',
        'date': '2026-08-10',
        'lastModified': '2026-08-28 12:00:00.000',
        'categoryId': catId,
      });
    });

    final notesProvider = NotesProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: const MaterialApp(
          home: HomePage(),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      final category = (await CategoryRepository.getAll()).first;
      await notesProvider.setSelectedCategory(category);
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final noteTitle = find.text('Test Note In Category');
    expect(noteTitle, findsOneWidget);
    final topLeft = tester.getTopLeft(noteTitle);
    expect(topLeft.dx, greaterThanOrEqualTo(16.0));

    final rowFinder = find
        .ancestor(of: noteTitle, matching: find.byType(ConstrainedBox))
        .first;
    final rowSize = tester.getSize(rowFinder);
    expect(rowSize.height, greaterThanOrEqualTo(54.0));

    final moreBtn = find.byIcon(Icons.more_horiz);
    await tester.tap(moreBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Last edited date'), findsOneWidget);
    expect(find.text('Sort options'), findsOneWidget);

    expect(find.textContaining('Created'), findsOneWidget);
    expect(find.textContaining('Name'), findsOneWidget);
    expect(find.textContaining('Last modified'), findsOneWidget);

    final sortItem = find
        .ancestor(
            of: find.textContaining('Created'),
            matching: find.byType(PopupMenuItem<int>))
        .first;
    final itemSize = tester.getSize(sortItem);
    expect(itemSize.height, greaterThanOrEqualTo(44.0));
  });

  testWidgets('category icon opens its picker and resets color to default',
      (tester) async {
    final notesProvider = NotesProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: const MaterialApp(home: HomePage()),
      ),
    );
    var categoryId = 0;
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
      final category = await CategoryRepository.create(
        'Work',
        iconColor: 0xFFFF0000,
      );
      categoryId = category.id;
      await notesProvider.setSelectedCategory(category);
    });
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Edit category icon'));
    await tester.pumpAndSettle();
    expect(find.text('Change category appearance'), findsNothing);
    expect(find.byType(ColorPicker), findsOneWidget);
    expect(find.byType(CategoryIconPicker), findsOneWidget);
    final resetButton = find.text('Reset to default');
    await tester.ensureVisible(resetButton);
    await tester.tap(resetButton);
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final categoryRow = await tester.runAsync(
      () async => (await db.query(
        'Category',
        where: 'id = ?',
        whereArgs: [categoryId],
      ))
          .single,
    );
    expect(categoryRow?['iconKey'], 'folder_outlined');
    expect(categoryRow?['iconColor'], isNull);
  });

  testWidgets('Note card grows by at most 5px when category hides the date',
      (tester) async {
    int catId = 0;
    await tester.runAsync(() async {
      catId = await db.insert('Category', {
        'name': 'Minimal',
        'showNoteDate': 0,
        'showLastModified': 0,
      });
      await db.insert('Note', {
        'id': 20,
        'title': 'Short Title',
        'text': '',
        'date': '2026-08-10',
        'lastModified': '2026-08-28 12:00:00.000',
        'categoryId': catId,
      });
    });

    final notesProvider = NotesProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<NotesProvider>.value(
        value: notesProvider,
        child: const MaterialApp(
          home: HomePage(),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      final category = (await CategoryRepository.getAll())
          .firstWhere((c) => c.name == 'Minimal');
      await notesProvider.setSelectedCategory(category);
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final noteTitle = find.text('Short Title');
    expect(noteTitle, findsOneWidget);

    final rowFinder = find
        .ancestor(of: noteTitle, matching: find.byType(ConstrainedBox))
        .first;
    final rowSize = tester.getSize(rowFinder);
    expect(rowSize.height, greaterThanOrEqualTo(77.0));
    expect(rowSize.height, lessThanOrEqualTo(77.0));
  });
}
