import 'dart:convert';
import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:notel/console.dart';
import 'package:notel/infrastructure/date_only.dart';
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

  /// Exports diary notes (non-category) within [from]..[to] (inclusive) as plain text.
  static Future<String> exportNotesAsText(DateOnly from, DateOnly to) async {
    final notes = await getNotes();

    final matching = <({DateOnly date, int id, Map<String, Object?> row})>[];
    for (final row in notes) {
      if (row['categoryId'] != null) continue;
      final rawDate = row['date'] as String?;
      if (rawDate == null || rawDate.isEmpty) continue;
      final parsed = DateOnly.parse(rawDate);
      if (parsed.compareTo(from) < 0 || parsed.compareTo(to) > 0) continue;
      matching.add((date: parsed, id: (row['id'] as int?) ?? 0, row: row));
    }
    matching.sort((a, b) {
      final cmp = a.date.compareTo(b.date);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });

    final buf = StringBuffer()
      ..writeln('# Notel Export ($from to $to)')
      ..writeln();

    for (final item in matching) {
      final row = item.row;
      final title = (row['title'] as String?)?.trim();
      final headerParts = <String>[item.date.toString()];
      if (title != null && title.isNotEmpty) headerParts.add(title);

      buf.writeln('## ${headerParts.join(' — ')}');
      buf.writeln();
      final body = _deltaToPlainText(row['text'] as String? ?? '').trim();
      if (body.isNotEmpty) {
        buf.writeln(body);
        buf.writeln();
      }
      buf.writeln('---');
      buf.writeln();
    }

    return buf.toString();
  }

  static String _deltaToPlainText(String rawText) {
    if (rawText.isEmpty) return '';
    try {
      final decoded = jsonDecode(rawText);
      if (decoded is List) {
        final buf = StringBuffer();
        for (final op in decoded) {
          if (op is! Map) continue;
          final insert = op['insert'];
          if (insert is String) {
            buf.write(insert);
          } else if (insert is Map) {
            if (insert.containsKey('image')) {
              buf.write('[image]');
            } else if (insert.containsKey('divider')) {
              buf.write('---');
            }
          }
        }
        return buf.toString();
      }
    } catch (_) {}
    return rawText;
  }

  /// Collects all image paths referenced in note JSON blobs,
  /// stores a backup-sized copy as base64, and returns path → base64 data.
  /// Files that cannot be read are logged and omitted.
  static Future<Map<String, String>> _collectImages(
      List<Map<String, Object?>> notes) async {
    final result = <String, String>{};
    final tempDir = Directory.systemTemp;
    var imageIndex = 0;
    for (final note in notes) {
      // SQLite rows use the `text` column name; retain the alternate key for
      // compatibility with callers that already supply display_text maps.
      final text =
          note['text'] as String? ?? note['display_text'] as String? ?? '';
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
                final bytes = await _prepareImageForBackup(
                  clean,
                  tempDir,
                  imageIndex++,
                );
                result[path] = base64Encode(bytes);
              } on FileSystemException catch (error, stackTrace) {
                writeLine(
                    'Could not read image for backup: $path\n$error\n$stackTrace');
              }
            }
          }
        }
      } on FormatException catch (error, stackTrace) {
        writeLine(
            'Could not parse note image references for backup: ${note['id']}\n$error\n$stackTrace');
      }
    }
    return result;
  }

  static Future<List<int>> _prepareImageForBackup(
    String imagePath,
    Directory tempDir,
    int imageIndex,
  ) async {
    final sourceFile = File(imagePath);
    final originalBytes = await sourceFile.readAsBytes();
    final extension = p.extension(imagePath).toLowerCase();
    final format = switch (extension) {
      '.jpg' || '.jpeg' => CompressFormat.jpeg,
      '.png' => CompressFormat.png,
      _ => null,
    };
    if (format == null) return originalBytes;

    final outputExtension = format == CompressFormat.jpeg ? '.jpg' : '.png';
    final outputFile = File(p.join(
      tempDir.path,
      'notel_backup_${DateTime.now().microsecondsSinceEpoch}_$imageIndex$outputExtension',
    ));

    try {
      final compressedFile = await FlutterImageCompress.compressAndGetFile(
        imagePath,
        outputFile.path,
        quality: 70,
        minWidth: 1600,
        minHeight: 1600,
        format: format,
      );
      if (compressedFile == null) {
        writeLine('Backup image compression returned no file: $imagePath');
        return originalBytes;
      }

      final compressedBytes = await compressedFile.readAsBytes();
      return compressedBytes.length < originalBytes.length
          ? compressedBytes
          : originalBytes;
    } on UnimplementedError catch (error) {
      writeLine('Backup image compression unavailable; using original: $error');
      return originalBytes;
    } on Exception catch (error, stackTrace) {
      writeLine(
          'Backup image compression failed; using original: $error\n$stackTrace');
      return originalBytes;
    } finally {
      try {
        if (await outputFile.exists()) await outputFile.delete();
      } on FileSystemException catch (error, stackTrace) {
        writeLine(
            'Could not remove temporary backup image: $outputFile\n$error\n$stackTrace');
      }
    }
  }

  static Future<Map<String, Object?>> createBackupPayload() async {
    final notes = await getNotes();
    final categories = await getCategories();
    final images = await _collectImages(notes);
    return {
      'version': 3,
      'exportedAt': DateTime.now().toIso8601String(),
      'notes': notes,
      'categories': categories,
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
      Map<String, String> restoredImagePaths = {};
      if (decoded['images'] is Map) {
        restoredImagePaths = await _restoreImages(Map<String, String>.from(
            (decoded['images'] as Map)
                .map((k, v) => MapEntry(k.toString(), v.toString()))));
      }

      if (decoded['notes'] is List) {
        final notesJson = (decoded['notes'] as List)
            .map<Map<String, Object?>>((e) => Map<String, Object?>.from(e))
            .toList();
        _rewriteRestoredImagePaths(notesJson, restoredImagePaths);
        await insertNotes(notesJson);
      }
    }
  }

  /// Writes base64-encoded images back to app storage.
  /// Existing files at the same path are overwritten.
  static Future<Map<String, String>> _restoreImages(
      Map<String, String> images) async {
    if (images.isEmpty) return {};
    final docsDir = await getApplicationDocumentsDirectory();
    final imagesDir = Directory(p.join(docsDir.path, 'note_images'));
    await imagesDir.create(recursive: true);
    final restoredPaths = <String, String>{};

    var restoreIndex = 0;
    for (final entry in images.entries) {
      try {
        final originalPath = entry.key.replaceFirst('file://', '');
        // Distinct source paths may share a basename; keep restored files unique.
        final fileName = '${restoreIndex++}_${p.basename(originalPath)}';
        // Restore to the same relative location inside note_images/.
        final destPath = p.join(imagesDir.path, fileName);
        final bytes = base64Decode(entry.value);
        await File(destPath).writeAsBytes(bytes, flush: true);
        restoredPaths[entry.key] = destPath;
      } catch (_) {
        // Skip individual failures — don't abort the whole restore.
      }
    }
    return restoredPaths;
  }

  static void _rewriteRestoredImagePaths(
    List<Map<String, Object?>> notes,
    Map<String, String> restoredPaths,
  ) {
    if (restoredPaths.isEmpty) return;
    for (final note in notes) {
      final text = note['text'];
      if (text is! String || text.isEmpty) continue;
      try {
        final ops = jsonDecode(text);
        if (ops is! List) continue;
        for (final op in ops) {
          if (op is! Map || op['insert'] is! Map) continue;
          final insert = op['insert'] as Map;
          final path = insert['image'];
          if (path is String && restoredPaths.containsKey(path)) {
            insert['image'] = restoredPaths[path];
          }
        }
        note['text'] = jsonEncode(ops);
      } catch (_) {
        // Leave malformed or legacy note content untouched.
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
}
