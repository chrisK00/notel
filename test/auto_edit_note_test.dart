import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notel/infrastructure/date_only.dart';
import 'package:notel/infrastructure/db.dart';
import 'package:notel/infrastructure/note.dart';
import 'package:notel/infrastructure/settings_repository.dart';
import 'package:notel/note_page/edit_page.dart';
import 'package:notel/note_page/new_note_page.dart';
import 'package:notel/note_page/note_base_page.dart';
import 'package:notel/note_page/note_page_repository.dart';
import 'package:notel/notes_provider.dart';
import 'package:notel/main.dart' as notel_app;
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
            id INTEGER PRIMARY KEY AUTOINCREMENT,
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
            name TEXT NOT NULL
          )
        ''');
      },
    );
    Db.instance = db;

    await db.insert('Note', {
      'id': 1,
      'title': 'Existing Note',
      'text': r'[{"insert":"Line 1\nLine 2\n"}]',
      'date': DateOnly.today().toString(),
      'lastModified': '2026-10-27 12:00:00.000',
      'categoryId': null,
    });
    await db.insert('Note', {
      'id': 2,
      'title': 'Empty Note',
      'text': '',
      'date': DateOnly.today().toString(),
      'lastModified': '2026-10-27 12:00:00.000',
      'categoryId': null,
    });
  });

  tearDown(() async {
    await db.close();
  });

  test('sanitizeDelta removes red text colors and preserves other formatting',
      () {
    final sanitized = NoteBasePage.sanitizeDelta([
      {
        'insert': 'Material red',
        'attributes': {'color': '#FFF44336', 'bold': true},
      },
      {
        'insert': 'Pure red',
        'attributes': {'color': '#FFFF0000'},
      },
      {
        'insert': 'Green',
        'attributes': {'color': '#FF00FF00'},
      },
      {'insert': '\n'},
    ]);

    expect(sanitized[0], {
      'insert': 'Material red',
      'attributes': {'bold': true},
    });
    expect(sanitized[1], {'insert': 'Pure red'});
    expect(sanitized[2], {
      'insert': 'Green',
      'attributes': {'color': '#FF00FF00'},
    });
  });

  test('BoolSettings autoEditExistingNotes roundtrip', () {
    final setting = BoolSettings(BoolSettings.autoEditExistingNotesKey, true);
    final map = setting.toMap();
    final restored = BoolSettings.fromMap(map);
    expect(restored.id, BoolSettings.autoEditExistingNotesKey);
    expect(restored.value, isTrue);
  });

  test('discarding a recovery draft leaves the saved note unchanged', () async {
    await NotePageRepository.saveRecoveryDraft(
      1,
      r'[{"insert":"Unsaved body\n"}]',
      'Unsaved title',
    );

    await NotePageRepository.discardRecoveryDraft(1);

    expect(await NotePageRepository.getRecoveryDraft(1), isNull);
    final savedNote = await NotePageRepository.getNoteById(1);
    expect(savedNote.title, 'Existing Note');
    expect(savedNote.displayText, r'[{"insert":"Line 1\nLine 2\n"}]');
  });

  testWidgets('NewNotePage defaults to autofocus enabled', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotesProvider(),
        child: const MaterialApp(
          home: NewNotePage(),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump(const Duration(milliseconds: 50));

    final quillFinder = find.byType(QuillEditor);
    expect(quillFinder, findsOneWidget);
    final quillWidget = tester.widget<QuillEditor>(quillFinder);
    expect(quillWidget.configurations.autoFocus, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('EditPage defaults to autofocus disabled for existing notes',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotesProvider(),
        child: const MaterialApp(
          home: EditPage(noteId: 1),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump(const Duration(milliseconds: 50));

    final quillFinder = find.byType(QuillEditor);
    expect(quillFinder, findsOneWidget);
    final quillWidget = tester.widget<QuillEditor>(quillFinder);
    expect(
      quillWidget.configurations.padding,
      const EdgeInsets.fromLTRB(16, 16, 16, 16),
    );
    final titlePadding = tester.widget<Padding>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('note-title')),
            matching: find.byType(Padding),
          )
          .first,
    );
    expect(titlePadding.padding, const EdgeInsets.fromLTRB(16, 4, 16, 0));
    expect(quillWidget.configurations.autoFocus, isFalse);
    expect(quillWidget.focusNode.hasFocus, isFalse);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('editor text uses theme typography, not inherited styling',
      (tester) async {
    final theme = ThemeData.dark(useMaterial3: true);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotesProvider(),
        child: MaterialApp(
          theme: theme,
          home: DefaultTextStyle(
            style: const TextStyle(
              color: Colors.red,
              fontFamily: 'monospace',
            ),
            child: const EditPage(noteId: 1),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump(const Duration(milliseconds: 50));

    final quillWidget = tester.widget<QuillEditor>(find.byType(QuillEditor));
    final paragraphStyle =
        quillWidget.configurations.customStyles!.paragraph!.style;
    expect(paragraphStyle.color, theme.colorScheme.onSurface);
    expect(paragraphStyle.fontFamily, theme.textTheme.bodyMedium?.fontFamily);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Tapping on text in EditPage focuses editor and places cursor',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotesProvider(),
        child: const MaterialApp(
          home: EditPage(noteId: 1),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump(const Duration(milliseconds: 50));

    final quillFinder = find.byType(QuillEditor);
    final quillWidget = tester.widget<QuillEditor>(quillFinder);
    expect(quillWidget.focusNode.hasFocus, isFalse);

    // Tap on the first line text ("Line 1")
    final topLeft = tester.getTopLeft(quillFinder);
    await tester.tapAt(topLeft + const Offset(30, 25));
    await tester.pump(const Duration(milliseconds: 50));

    expect(quillWidget.focusNode.hasFocus, isTrue);
    expect(quillWidget.focusNode.canRequestFocus, isTrue);
    expect(quillWidget.configurations.controller.selection.isValid, isTrue);
    expect(quillWidget.configurations.controller.selection.isCollapsed, isTrue);
    expect(quillWidget.configurations.controller.selection.baseOffset,
        lessThan(7));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('EditPage with empty existing note enables autofocus',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotesProvider(),
        child: const MaterialApp(
          home: EditPage(noteId: 2),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump(const Duration(milliseconds: 50));

    final quillFinder = find.byType(QuillEditor);
    expect(quillFinder, findsOneWidget);
    final quillWidget = tester.widget<QuillEditor>(quillFinder);
    expect(quillWidget.configurations.autoFocus, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets(
      'EditPage enables autofocus when autoEditExistingNotes setting is true',
      (tester) async {
    await tester.runAsync(() async {
      await SettingsRepository(db).insertOrUpdate(
        BoolSettings.autoEditExistingNotesKey,
        BoolSettings(BoolSettings.autoEditExistingNotesKey, true).toMap,
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotesProvider(),
        child: const MaterialApp(
          home: EditPage(noteId: 1),
        ),
      ),
    );

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump(const Duration(milliseconds: 50));

    final quillFinder = find.byType(QuillEditor);
    expect(quillFinder, findsOneWidget);
    final quillWidget = tester.widget<QuillEditor>(quillFinder);
    expect(quillWidget.configurations.autoFocus, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets(
      'Tapping bottom empty area adds a blank line without marking note changed',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotesProvider(),
        child: const MaterialApp(
          home: EditPage(noteId: 1),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump(const Duration(milliseconds: 50));

    // Tap bottom empty area below QuillEditor
    final bottomAreaFinder = find.byWidgetPredicate(
      (widget) =>
          widget is GestureDetector &&
          widget.child is Container &&
          (widget.child as Container).constraints?.minHeight == 120,
    );
    expect(bottomAreaFinder, findsOneWidget);

    await tester.tap(bottomAreaFinder);
    await tester.pump(const Duration(milliseconds: 50));

    final quillFinder = find.byType(QuillEditor);
    final quillWidget = tester.widget<QuillEditor>(quillFinder);
    expect(quillWidget.configurations.controller.document.toPlainText(),
        'Line 1\nLine 2\n\n');
    expect(
      quillWidget.configurations.controller.selection.baseOffset,
      quillWidget.configurations.controller.document.length - 1,
    );
    expect(quillWidget.focusNode.hasFocus, isTrue);
    final saveButtonIcon = tester.widget<Icon>(
      find.byIcon(Icons.save),
    );
    // No unsaved changes — icon should be dim (not primary colour).
    expect(
      saveButtonIcon.color,
      isNot(Theme.of(tester.element(find.byIcon(Icons.save)))
          .colorScheme
          .primary),
    );

    final controller = quillWidget.configurations.controller;
    final insertPos = controller.selection.baseOffset;
    controller.replaceText(
      insertPos,
      0,
      'New text',
      TextSelection.collapsed(offset: insertPos + 'New text'.length),
    );
    await tester.pump();

    final changedSaveButtonIcon = tester.widget<Icon>(
      find.byIcon(Icons.save),
    );
    // Has unsaved changes — icon should be primary colour.
    expect(
      changedSaveButtonIcon.color,
      Theme.of(tester.element(find.byIcon(Icons.save))).colorScheme.primary,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets(
      'EditPage with initialNote displays title and content immediately on first pump',
      (tester) async {
    final testNote = Note(
      id: 1,
      title: 'Existing Note',
      displayText: r'[{"insert":"Line 1\nLine 2\n"}]',
      date: DateOnly.today(),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotesProvider(),
        child: MaterialApp(
          home: EditPage(noteId: 1, initialNote: testNote),
        ),
      ),
    );

    // On the very first frame, title and editor content are already visible without awaiting db
    expect(find.text('Existing Note'), findsOneWidget);
    final quillFinder = find.byType(QuillEditor);
    expect(quillFinder, findsOneWidget);
    final quillWidget = tester.widget<QuillEditor>(quillFinder);
    expect(quillWidget.configurations.controller.document.toPlainText(),
        contains('Line 1'));

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump(const Duration(milliseconds: 50));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('backgrounding drafts edits; explicit Save commits them',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotesProvider(),
        child: const MaterialApp(
          home: EditPage(noteId: 1),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump(const Duration(milliseconds: 50));

    await tester.enterText(find.byKey(const ValueKey('note-title')), 'Unsaved');
    final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
    final controller = editor.configurations.controller;
    controller.replaceText(
      0,
      controller.document.length - 1,
      'Unsaved body\n',
      const TextSelection.collapsed(offset: 13),
    );
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();

    final savedNote = await tester.runAsync(
      () => db.query('Note', where: 'id = ?', whereArgs: [1]),
    );
    expect(savedNote!.single['title'], 'Existing Note');
    expect(savedNote.single['text'], r'[{"insert":"Line 1\nLine 2\n"}]');
    final recoveryDraft = await tester.runAsync(
      () => NotePageRepository.getRecoveryDraft(1),
    );
    expect(recoveryDraft?.title, 'Unsaved');
    expect(recoveryDraft?.bodyJson, contains('Unsaved body'));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.save));
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();

    final explicitlySavedNote = await tester.runAsync(
      () => db.query('Note', where: 'id = ?', whereArgs: [1]),
    );
    expect(explicitlySavedNote!.single['title'], 'Unsaved');
    expect(explicitlySavedNote.single['text'], contains('Unsaved body'));
    expect(
      await tester.runAsync(() => NotePageRepository.getRecoveryDraft(1)),
      isNull,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('EditPage opens recovered content as unsaved edits',
      (tester) async {
    final savedNote = await tester.runAsync(
      () => NotePageRepository.getNoteById(1),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => NotesProvider(),
        child: MaterialApp(
          home: EditPage(
            noteId: 1,
            initialNote: savedNote,
            recoveryDraft: const NoteRecoveryDraft(
              bodyJson: r'[{"insert":"Recovered body\n"}]',
              title: 'Recovered title',
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump(const Duration(milliseconds: 50));

    final titleField =
        tester.widget<TextField>(find.byKey(const ValueKey('note-title')));
    expect(titleField.controller!.text, 'Recovered title');
    final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
    expect(editor.configurations.controller.document.toPlainText(),
        'Recovered body\n');
    final persistedNote = await tester.runAsync(
      () => db.query('Note', where: 'id = ?', whereArgs: [1]),
    );
    expect(persistedNote!.single['title'], 'Existing Note');
    expect(persistedNote.single['text'], r'[{"insert":"Line 1\nLine 2\n"}]');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('recovery prompt returns restore and discard choices',
      (tester) async {
    bool? choice;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              choice = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => const notel_app.RecoveryDraftDialog(),
              );
            },
            child: const Text('Open recovery prompt'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open recovery prompt'));
    await tester.pump();
    expect(find.text('Recover unsaved edits?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('discard-recovery-draft')));
    await tester.pump();
    expect(choice, isFalse);

    await tester.tap(find.text('Open recovery prompt'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('restore-recovery-draft')));
    await tester.pump();
    expect(choice, isTrue);
  });
}
