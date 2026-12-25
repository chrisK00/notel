import 'dart:convert';

import 'package:notel/infrastructure/db.dart';
import 'package:notel/infrastructure/date_only.dart';
import 'package:sqflite/sqflite.dart';

import '../infrastructure/note.dart';
import '../infrastructure/settings_repository.dart';

class NoteRecoveryDraft {
  const NoteRecoveryDraft({required this.bodyJson, required this.title});

  final String bodyJson;
  final String? title;

  factory NoteRecoveryDraft.fromStoredValue(String value) {
    final decoded = jsonDecode(value);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid note recovery draft.');
    }
    final bodyJson = decoded['body'];
    final title = decoded['title'];
    if (bodyJson is! String ||
        jsonDecode(bodyJson) is! List<dynamic> ||
        (title != null && title is! String)) {
      throw const FormatException('Invalid note recovery draft.');
    }
    return NoteRecoveryDraft(bodyJson: bodyJson, title: title as String?);
  }

  String toStoredValue() => jsonEncode({'body': bodyJson, 'title': title});
}

class NotePageRepository {
  static String _recoveryDraftKey(int noteId) => 'noteRecoveryDraft:$noteId';

  static Future<Note> getNoteById(int noteId) async {
    final getNoteResult = await Db.instance
        .query(Db.noteTable, where: "id= ?", whereArgs: [noteId], limit: 1);
    return Note.fromMap(getNoteResult.first);
  }

  static Future<void> deleteNote(int noteId) async {
    await Db.instance.transaction((txn) async {
      await txn.delete(Db.noteTable, where: 'id = ?', whereArgs: [noteId]);
      await txn.delete(
        Db.settingsTable,
        where: 'id = ?',
        whereArgs: [_recoveryDraftKey(noteId)],
      );
    });
  }

  static Future<Note> createNote({int? categoryId}) async {
    final now = DateTime.now();
    final today = DateOnly.today();
    var hidden = 0;
    if (categoryId != null) {
      final setting = await SettingsRepository(Db.instance).getOrNull(
          StringSettings.categoryHiddenDefaultKey(categoryId),
          StringSettings.fromMap);
      hidden = setting?.value == 'true' ? 1 : 0;
    }
    final noteId = await Db.instance.insert(Db.noteTable, {
      'text': '',
      'date': today.toString(),
      'lastModified': now.toString(),
      'categoryId': categoryId,
      'hidden': hidden,
    });
    final newNote = Note(
        id: noteId,
        date: today,
        lastModified: now,
        displayText: '',
        categoryId: categoryId,
        hidden: hidden == 1);
    return newNote;
  }

  static Future<int> updateNoteCategory(int noteId, int? categoryId) async {
    final now = DateTime.now();
    return await Db.instance.update(
        Db.noteTable,
        {
          'categoryId': categoryId,
          'lastModified': now.toString(),
          if (categoryId == null) 'hidden': 0
        },
        where: 'id = ?',
        whereArgs: [noteId]);
  }

  static Future<int> setHiddenFromHome(int noteId, bool hidden) =>
      Db.instance.update(Db.noteTable, {'hidden': hidden ? 1 : 0},
          where: 'id = ?', whereArgs: [noteId]);

  static Future<int> setCategoryNotesHidden(int categoryId, bool hidden) =>
      Db.instance.update(Db.noteTable, {'hidden': hidden ? 1 : 0},
          where: 'categoryId = ?', whereArgs: [categoryId]);

  static Future<int> updateNoteText(int noteId, String jsonText) async {
    final now = DateTime.now();
    return await Db.instance.update(
        Db.noteTable, {'TEXT': jsonText, 'lastModified': now.toString()},
        where: 'id = ?', whereArgs: [noteId]);
  }

  static Future<int> updateNoteTitle(int noteId, String? title) async {
    final now = DateTime.now();
    return await Db.instance.update(
        Db.noteTable, {'title': title, 'lastModified': now.toString()},
        where: 'id = ?', whereArgs: [noteId]);
  }

  /// Saves the editor content and removes its recovery draft atomically.
  static Future<void> saveNoteContent(
      int noteId, String jsonText, String? title) async {
    final now = DateTime.now();
    await Db.instance.transaction((txn) async {
      await txn.update(
        Db.noteTable,
        {'text': jsonText, 'title': title, 'lastModified': now.toString()},
        where: 'id = ?',
        whereArgs: [noteId],
      );
      await txn.delete(
        Db.settingsTable,
        where: 'id = ?',
        whereArgs: [_recoveryDraftKey(noteId)],
      );
    });
  }

  static Future<void> saveRecoveryDraft(
      int noteId, String bodyJson, String? title) async {
    final draft =
        NoteRecoveryDraft(bodyJson: bodyJson, title: title).toStoredValue();
    await Db.instance.transaction((txn) async {
      await txn.insert(
        Db.settingsTable,
        {'id': _recoveryDraftKey(noteId), 'value': draft},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  static Future<NoteRecoveryDraft?> getRecoveryDraft(int noteId) async {
    final setting = await SettingsRepository(Db.instance).getOrNull(
      _recoveryDraftKey(noteId),
      StringSettings.fromMap,
    );
    if (setting == null) return null;
    return NoteRecoveryDraft.fromStoredValue(setting.value);
  }

  static Future<void> discardRecoveryDraft(int noteId) async {
    await Db.instance.transaction((txn) async {
      await txn.delete(
        Db.settingsTable,
        where: 'id = ?',
        whereArgs: [_recoveryDraftKey(noteId)],
      );
    });
  }

  /// [date] comes from Flutter's date picker which returns a [DateTime].
  /// We strip the time component and store as DateOnly.
  static Future<int> updateNoteDate(int noteId, DateTime date) async {
    final now = DateTime.now();
    final dateOnly = DateOnly.fromDateTime(date);
    return await Db.instance.update(Db.noteTable,
        {'date': dateOnly.toString(), 'lastModified': now.toString()},
        where: 'id = ?', whereArgs: [noteId]);
  }

  /// Creates a new note that is a copy of [source].
  /// The copy gets today's date and a fresh [lastModified] timestamp.
  static Future<Note> duplicateNote(Note source) async {
    // Home-list notes contain a short display preview. Always copy the
    // canonical database row so duplication never truncates the note body.
    final fullSource = await getNoteById(source.id);
    final now = DateTime.now();
    final today = DateOnly.today();
    var hidden = 0;
    if (fullSource.categoryId != null) {
      final setting = await SettingsRepository(Db.instance).getOrNull(
          StringSettings.categoryHiddenDefaultKey(fullSource.categoryId!),
          StringSettings.fromMap);
      hidden = setting?.value == 'true' ? 1 : 0;
    }
    final title = fullSource.title?.trim().isNotEmpty == true
        ? '${fullSource.title!.trim()} (copy)'
        : fullSource.title;
    final noteId = await Db.instance.insert(Db.noteTable, {
      'text': fullSource.displayText,
      'date': today.toString(),
      'lastModified': now.toString(),
      'title': title,
      'categoryId': fullSource.categoryId,
      'hidden': hidden,
    });
    return Note(
      id: noteId,
      displayText: fullSource.displayText,
      date: today,
      lastModified: now,
      title: title,
      categoryId: fullSource.categoryId,
      hidden: hidden == 1,
    );
  }
}
