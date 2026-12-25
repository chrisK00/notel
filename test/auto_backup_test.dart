import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notel/infrastructure/auto_backup_service.dart';
import 'package:notel/infrastructure/category_repository.dart';
import 'package:notel/infrastructure/db.dart';
import 'package:notel/infrastructure/note.dart';
import 'package:notel/infrastructure/settings_repository.dart';
import 'package:notel/note_page/note_page_repository.dart';
import 'package:notel/settings_page/settings_page_repository.dart';
import 'package:notel/utils/simple_encryptor.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late Directory tempDir;
  late SettingsRepository settingsRepo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('notel_auto_backup_test_');
    db = await openDatabase(
      inMemoryDatabasePath,
      version: 5,
      onCreate: (db, version) async {
        await db.execute(
            'CREATE TABLE Note(id INTEGER PRIMARY KEY, text TEXT, date TEXT, title TEXT, lastModified TEXT, categoryId INTEGER, hidden INTEGER NOT NULL DEFAULT 0)');
        await db
            .execute('CREATE TABLE Settings(id TEXT PRIMARY KEY, value TEXT)');
        await db.execute(
            'CREATE TABLE Category(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL)');
      },
    );
    Db.instance = db;
    settingsRepo = SettingsRepository(db);
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('AutoBackupService should not run if disabled', () async {
    final shouldRun =
        await AutoBackupService.shouldPerformAutoBackup(settingsRepo);
    expect(shouldRun, isFalse);
  });

  test('AutoBackupService should run when enabled with folder and password',
      () async {
    await settingsRepo.insertOrUpdate(
      BoolSettings.autoBackupEnabledKey,
      BoolSettings(BoolSettings.autoBackupEnabledKey, true).toMap,
    );
    await settingsRepo.insertOrUpdate(
      StringSettings.autoBackupDirectoryKey,
      StringSettings(StringSettings.autoBackupDirectoryKey, tempDir.path).toMap,
    );
    await settingsRepo.insertOrUpdate(
      StringSettings.autoBackupPasswordKey,
      StringSettings(StringSettings.autoBackupPasswordKey, 'secret123').toMap,
    );

    expect(
      await AutoBackupService.shouldPerformAutoBackup(settingsRepo),
      isTrue,
    );

    final cat = await CategoryRepository.create('Health');
    await NotePageRepository.createNote(categoryId: cat.id);
    final backupFile =
        await AutoBackupService.performAutoBackup(repo: settingsRepo);
    expect(backupFile, isNotNull);
    expect(await backupFile!.exists(), isTrue);

    final latestFile =
        File('${tempDir.path}${Platform.pathSeparator}notel_backup_latest.enc');
    expect(await latestFile.exists(), isTrue);

    final encryptedContent = await backupFile.readAsBytes();
    final decrypted =
        await SimpleEncryptor.decodeBackupAsync(encryptedContent, 'secret123');
    final Map<String, dynamic> payload = jsonDecode(decrypted);

    expect(payload['version'], 3);
    expect((payload['categories'] as List).length, 1);
    expect((payload['notes'] as List).length, 1);
    expect(
      await AutoBackupService.shouldPerformAutoBackup(settingsRepo),
      isFalse,
    );
  });

  test('backup compresses JPEG and PNG copies without changing originals',
      () async {
    const pathProviderChannel =
        MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
      if (call.method == 'getApplicationDocumentsDirectory') {
        return tempDir.path;
      }
      throw MissingPluginException(
          'Unexpected path provider call: ${call.method}');
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null);
    });

    final previousPlatform = FlutterImageCompressPlatform.instance;
    final fakePlatform = _FakeImageCompressPlatform();
    FlutterImageCompressPlatform.instance = fakePlatform;
    addTearDown(() {
      FlutterImageCompressPlatform.instance = previousPlatform;
    });

    final jpg = File('${tempDir.path}${Platform.pathSeparator}photo.jpg');
    final png = File('${tempDir.path}${Platform.pathSeparator}diagram.png');
    final originalJpg = List<int>.filled(100, 5);
    final originalPng = List<int>.filled(100, 6);
    await jpg.writeAsBytes(originalJpg);
    await png.writeAsBytes(originalPng);

    await db.insert('Note', {
      'text': jsonEncode([
        {
          'insert': {'image': jpg.path}
        },
        {
          'insert': {'image': png.path}
        },
      ]),
      'date': '2026-12-25',
      'title': 'Images',
      'lastModified': DateTime.now().toIso8601String(),
      'categoryId': null,
      'hidden': 0,
    });

    final payload = await SettingsPageRepository.createBackupPayload();
    final images = Map<String, String>.from(payload['images'] as Map);

    expect(base64Decode(images[jpg.path]!), [1, 2]);
    expect(base64Decode(images[png.path]!), [1, 2]);
    expect(fakePlatform.formats, [CompressFormat.jpeg, CompressFormat.png]);
    expect(fakePlatform.qualities, [70, 70]);
    expect(fakePlatform.minWidths, [1600, 1600]);
    expect(fakePlatform.minHeights, [1600, 1600]);
    expect(await jpg.readAsBytes(), originalJpg);
    expect(await png.readAsBytes(), originalPng);

    await db.delete('Note');
    await SettingsPageRepository.restoreBackupPayload(payload);
    final restoredNote = (await db.query('Note')).single;
    final restoredOps = jsonDecode(restoredNote['text']! as String) as List;
    final restoredJpgPath =
        (restoredOps[0]['insert'] as Map)['image'] as String;
    final restoredPngPath =
        (restoredOps[1]['insert'] as Map)['image'] as String;
    expect(restoredJpgPath, isNot(jpg.path));
    expect(restoredPngPath, isNot(png.path));
    expect(await File(restoredJpgPath).readAsBytes(), [1, 2]);
    expect(await File(restoredPngPath).readAsBytes(), [1, 2]);
  });

  test('new backup reader still accepts legacy encrypted text backups',
      () async {
    final legacy = SimpleEncryptor.encode('legacy backup', 'password');

    expect(
      await SimpleEncryptor.decodeBackupAsync(
        Uint8List.fromList(utf8.encode(legacy)),
        'password',
      ),
      'legacy backup',
    );
  });

  test('binary compressed backups avoid Base64 image size expansion', () async {
    final random = Random(42);
    final imageBytes = List<int>.generate(
      32 * 1024,
      (_) => random.nextInt(256),
    );
    final payload = jsonEncode({
      'version': 3,
      'images': {'image.jpg': base64Encode(imageBytes)},
    });

    final legacySize =
        utf8.encode(SimpleEncryptor.encode(payload, 'password')).length;
    final compactBackup =
        await SimpleEncryptor.encodeBackupAsync(payload, 'password');

    expect(compactBackup.length, lessThan(legacySize * 0.8));
    expect(
      await SimpleEncryptor.decodeBackupAsync(compactBackup, 'password'),
      payload,
    );
  });

  test('duplicating a list preview preserves the complete note body', () async {
    const fullBody = '[{"insert":"The first line that appears in preview.\\n"},'
        '{"insert":"This full paragraph must survive duplication beyond the preview limit.\\n"},'
        '{"insert":"And the final line is still retained.\\n"}]';
    final noteId = await db.insert('Note', {
      'text': fullBody,
      'date': '2026-12-24',
      'title': 'Long note',
      'lastModified': DateTime.now().toIso8601String(),
      'categoryId': null,
      'hidden': 0,
    });
    final preview = Note(
      id: noteId,
      displayText: 'The first line that appears in preview.',
      title: 'Long note',
    );

    final copy = await NotePageRepository.duplicateNote(preview);

    expect(copy.displayText, fullBody);
    final row = await db.query('Note', where: 'id = ?', whereArgs: [copy.id]);
    expect(row.single['text'], fullBody);
    expect(copy.title, 'Long note (copy)');
  });

  test('AutoBackupService retains max 2 dated backups', () async {
    await settingsRepo.insertOrUpdate(
      BoolSettings.autoBackupEnabledKey,
      BoolSettings(BoolSettings.autoBackupEnabledKey, true).toMap,
    );
    await settingsRepo.insertOrUpdate(
      StringSettings.autoBackupDirectoryKey,
      StringSettings(StringSettings.autoBackupDirectoryKey, tempDir.path).toMap,
    );
    await settingsRepo.insertOrUpdate(
      StringSettings.autoBackupPasswordKey,
      StringSettings(StringSettings.autoBackupPasswordKey, 'pass').toMap,
    );

    final old1 = File(
        '${tempDir.path}${Platform.pathSeparator}notel_backup_20260101.enc');
    final old2 = File(
        '${tempDir.path}${Platform.pathSeparator}notel_backup_20260108.enc');
    final old3 = File(
        '${tempDir.path}${Platform.pathSeparator}notel_backup_20260115.enc');
    await old1.writeAsString('1');
    await old2.writeAsString('2');
    await old3.writeAsString('3');

    await AutoBackupService.performAutoBackup(repo: settingsRepo);

    final files = tempDir
        .listSync()
        .map((e) => e.path.split(Platform.pathSeparator).last)
        .toList();
    expect(files.contains('notel_backup_20260101.enc'), isFalse);
    expect(files.contains('notel_backup_20260108.enc'), isFalse);
    expect(files.contains('notel_backup_20260115.enc'), isTrue);
    expect(files.contains('notel_backup_latest.enc'), isTrue);
  });
}

class _FakeImageCompressPlatform extends FlutterImageCompressPlatform {
  final formats = <CompressFormat>[];
  final qualities = <int>[];
  final minWidths = <int>[];
  final minHeights = <int>[];

  @override
  Future<XFile?> compressAndGetFile(
    String path,
    String targetPath, {
    int minWidth = 1920,
    int minHeight = 1080,
    int inSampleSize = 1,
    int quality = 95,
    int rotate = 0,
    bool autoCorrectionAngle = true,
    CompressFormat format = CompressFormat.jpeg,
    bool keepExif = false,
    int numberOfRetries = 5,
  }) async {
    formats.add(format);
    qualities.add(quality);
    minWidths.add(minWidth);
    minHeights.add(minHeight);
    await File(targetPath).writeAsBytes([1, 2]);
    return XFile(targetPath);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
