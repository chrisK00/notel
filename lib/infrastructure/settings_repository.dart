import 'package:notel/infrastructure/db.dart';
import 'package:sqflite/sqflite.dart';

enum AppTheme {
  dark,
  black,
  light;

  static AppTheme fromString(String? value) {
    if (value == AppTheme.light.name) return AppTheme.light;
    if (value == AppTheme.black.name) return AppTheme.black;
    return AppTheme.dark;
  }
}

class BoolSettings {
  BoolSettings(this.id, this.value);
  String id;
  bool value;

  static const hideNoteTextKey = "hideNoteText";
  static const autoBackupEnabledKey = "autoBackupEnabled";
  static const showLastModifiedKey = "showLastModified";
  static const autoEditExistingNotesKey = "autoEditExistingNotes";
  static const shortMonthOnHomeKey = "shortMonthOnHome";
  static const restoreActiveNoteKey = "restoreActiveNote";

  factory BoolSettings.fromMap(Map<String, dynamic> map) => BoolSettings(
        map['id'],
        bool.parse(map['value']),
      );

  Map<String, Object?> toMap() => {'id': id, 'value': value.toString()};
}

class StringSettings {
  StringSettings(this.id, this.value);
  String id;
  String value;

  static const lastExportReminderKey = "lastExportReminder";
  static const autoBackupDirectoryKey = "autoBackupDirectory";
  static const autoBackupPasswordKey = "autoBackupPassword";
  static const autoBackupLastDateKey = "autoBackupLastDate";
  static const timeShortcutKey = "timeShortcutKey";
  static const editorShortcutsKey = "editorShortcutsKey";
  static const editorFontSizeKey = "editorFontSize";
  static const editorRowSpacingKey = "editorRowSpacing";
  static const previewFontSizeKey = "previewFontSize";
  static const previewTitleFontSizeKey = "previewTitleFontSize";
  static const lastEditedOpacityKey = "lastEditedOpacity";
  static const listItemSizeKey = "listItemSize";
  static const themeModeKey = "themeMode";
  static const activeNoteIdKey = "activeNoteId";
  static const recentNoteIdKey = "recentNoteId";
  static String categoryHiddenDefaultKey(int categoryId) =>
      'categoryHiddenDefault:$categoryId';

  factory StringSettings.fromMap(Map<String, dynamic> map) =>
      StringSettings(map['id'], map['value'] as String);

  Map<String, Object?> toMap() => {'id': id, 'value': value};
}

class SettingsRepository {
  SettingsRepository(this.db);
  Database db;

  Future<T> get<T>(
      String settingsId, T Function(Map<String, dynamic>) fromMap) async {
    final getSettingsResult = await db.query(Db.settingsTable,
        where: "id= ?", whereArgs: [settingsId], limit: 1);

    return fromMap(getSettingsResult.first);
  }

  /// Returns null if the settings key doesn't exist yet.
  Future<T?> getOrNull<T>(
      String settingsId, T Function(Map<String, dynamic>) fromMap) async {
    final result = await db.query(Db.settingsTable,
        where: "id= ?", whereArgs: [settingsId], limit: 1);
    if (result.isEmpty) return null;
    return fromMap(result.first);
  }

  Future<void> insertOrUpdate(
      String id, Map<String, Object?> Function() toMap) async {
    await db.insert(Db.settingsTable, toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
