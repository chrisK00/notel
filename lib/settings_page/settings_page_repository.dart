import 'dart:convert';
import 'dart:io';

import 'package:notel/infrastructure/db.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class SettingsPageRepository {
  static Future<List<Map<String, Object?>>> getNotes() async {
    return await Db.instance.query(Db.noteTable);
  }

  static Future<List<Map<String, Object?>>> getCategories() async {
    return await Db.instance.query(Db.categoryTable);
  }

  /// Collects all image paths referenced in note JSON blobs,
  /// base64-encodes their files, and returns a map of path → base64 string.
  /// Files that cannot be read are silently skipped.
  static Future<Map<String, String>> _collectImages(
      List<Map<String, Object?>> notes) async {
    final result = <String, String>{};
    for (final note in notes) {
      final text = note['display_text'] as String? ?? '';
      if (text.isEmpty) continue;
      try {
        final ops = jsonDecode(text);
        if (ops is! List) continue;
        for (final op in ops) {
          if (op is Map) {
            final insert = op['insert'];
            if (insert is Map && insert['image'] is String) {
              final path = insert['image'] as String;
              if (result.containsKey(path)) continue;
              if (path.startsWith('http://') || path.startsWith('https://')) {
                continue; // remote images are referenced by URL — no need to embed
              }
              final clean = path.replaceFirst('file://', '');
              try {
                final bytes = await File(clean).readAsBytes();
                result[path] = base64Encode(bytes);
              } catch (_) {
                // file missing / unreadable — skip
              }
            }
          }
        }
      } catch (_) {}
    }
    return result;
  }

  static Future<Map<String, Object?>> createBackupPayload() async {
    final notes = await getNotes();
    final categories = await getCategories();
    final comments = await Db.instance.query(Db.commentTable);
    final images = await _collectImages(notes);
    return {
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'notes': notes,
      'categories': categories,
      'comments': comments,
      if (images.isNotEmpty) 'images': images,
    };
  }

  static Future<void> restoreBackupPayload(dynamic decoded) async {
    if (decoded is List) {
      final notesJson = decoded
          .map<Map<String, Object?>>((e) => Map<String, Object?>.from(e))
          .toList();
      await insertNotes(notesJson);
    } else if (decoded is Map) {
      if (decoded['categories'] is List) {
        final categoriesJson = (decoded['categories'] as List)
            .map<Map<String, Object?>>((e) => Map<String, Object?>.from(e))
            .toList();
        await insertCategories(categoriesJson);
      }

      // Restore images before notes so the paths exist when notes are written.
      if (decoded['images'] is Map) {
        await _restoreImages(Map<String, String>.from(
            (decoded['images'] as Map).map(
                (k, v) => MapEntry(k.toString(), v.toString()))));
      }

      if (decoded['notes'] is List) {
        final notesJson = (decoded['notes'] as List)
            .map<Map<String, Object?>>((e) => Map<String, Object?>.from(e))
            .toList();
        await insertNotes(notesJson);
      }
      if (decoded['comments'] is List) {
        final commentsJson = (decoded['comments'] as List)
            .map<Map<String, Object?>>((e) => Map<String, Object?>.from(e))
            .toList();
        await insertComments(commentsJson);
      }
    }
  }

  /// Writes base64-encoded images back to app storage.
  /// Existing files at the same path are overwritten.
  static Future<void> _restoreImages(Map<String, String> images) async {
    if (images.isEmpty) return;
    final docsDir = await getApplicationDocumentsDirectory();
    final imagesDir = Directory(p.join(docsDir.path, 'note_images'));
    await imagesDir.create(recursive: true);

    for (final entry in images.entries) {
      try {
        final originalPath = entry.key.replaceFirst('file://', '');
        final fileName = p.basename(originalPath);
        // Restore to the same relative location inside note_images/.
        final destPath = p.join(imagesDir.path, fileName);
        final bytes = base64Decode(entry.value);
        await File(destPath).writeAsBytes(bytes, flush: true);
      } catch (_) {
        // Skip individual failures — don't abort the whole restore.
      }
    }
  }

  static Future<void> insertCategories(
      List<Map<String, Object?>> categories) async {
    final batch = Db.instance.batch();
    for (var cat in categories) {
      batch.insert(
        Db.categoryTable,
        cat,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  static Future<void> insertNotes(List<Map<String, Object?>> notes) async {
    final batch = Db.instance.batch();
    for (var note in notes) {
      batch.insert(
        Db.noteTable,
        note,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  static Future<void> insertComments(
      List<Map<String, Object?>> comments) async {
    final batch = Db.instance.batch();
    for (final comment in comments) {
      batch.insert(
        Db.commentTable,
        comment,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }
}
