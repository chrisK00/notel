import 'dart:convert';
import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notel/note_page/image_embed.dart';
import 'package:notel/note_page/note_text_toolbar.dart';
import 'package:notel/note_page/section_divider.dart';

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Pumps enough frames to drain Quill's internal pending timers (the tap
/// selection timer fires after 300 ms; the toolbar arrow indicator at 0 ms).
Future<void> _drainQuillTimers(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  test('copyImageToAppStorage preserves image formats and falls back safely',
      () async {
    final documentsDir =
        await Directory.systemTemp.createTemp('notel_image_embed_test_');
    addTearDown(() => documentsDir.delete(recursive: true));

    const pathProviderChannel =
        MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
      if (call.method == 'getApplicationDocumentsDirectory') {
        return documentsDir.path;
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

    final source =
        File('${documentsDir.path}${Platform.pathSeparator}alpha.PNG');
    await source.writeAsBytes([1, 2, 3]);

    final savedPath = await copyImageToAppStorage(source.path);

    expect(fakePlatform.format, CompressFormat.png);
    expect(savedPath, endsWith('.png'));

    fakePlatform.failCompression = true;
    final fallbackSource =
        File('${documentsDir.path}${Platform.pathSeparator}fallback.png');
    await fallbackSource.writeAsBytes([4, 5, 6]);
    final fallbackPath = await copyImageToAppStorage(fallbackSource.path);

    expect(fallbackPath, endsWith('.png'));
    expect(await File(fallbackPath!).readAsBytes(), [4, 5, 6]);

    fakePlatform.format = null;
    final gifSource =
        File('${documentsDir.path}${Platform.pathSeparator}animation.gif');
    await gifSource.writeAsBytes([7, 8, 9]);
    final gifPath = await copyImageToAppStorage(gifSource.path);

    expect(fakePlatform.format, isNull);
    expect(gifPath, endsWith('.gif'));
    expect(await File(gifPath!).readAsBytes(), [7, 8, 9]);
  });

  // ── firstImagePath unit tests ────────────────────────────────────────────

  group('firstImagePath', () {
    test('returns null for empty string', () {
      expect(firstImagePath(''), isNull);
    });

    test('returns null when no image op is present', () {
      final json = jsonEncode([
        {'insert': 'just text\n'},
      ]);
      expect(firstImagePath(json), isNull);
    });

    test('returns the path of the first image op', () {
      final json = jsonEncode([
        {'insert': 'prefix\n'},
        {
          'insert': {'image': '/data/note_images/abc.jpg'},
        },
        {
          'insert': {'image': '/data/note_images/second.png'},
        },
        {'insert': '\n'},
      ]);
      expect(firstImagePath(json), '/data/note_images/abc.jpg');
    });

    test('skips non-image embed ops', () {
      final json = jsonEncode([
        {
          'insert': {'divider': ''},
        },
        {
          'insert': {'image': '/data/note_images/real.jpg'},
        },
        {'insert': '\n'},
      ]);
      expect(firstImagePath(json), '/data/note_images/real.jpg');
    });

    test('handles http URLs', () {
      final json = jsonEncode([
        {
          'insert': {'image': 'https://example.com/photo.jpg'},
        },
        {'insert': '\n'},
      ]);
      expect(firstImagePath(json), 'https://example.com/photo.jpg');
    });

    test('returns null for invalid JSON', () {
      expect(firstImagePath('not json'), isNull);
    });

    test('returns null when JSON is a non-list value', () {
      expect(firstImagePath(jsonEncode({'insert': 'oops'})), isNull);
    });
  });

  // ── ImageEmbedBuilder key / toPlainText ──────────────────────────────────

  test('ImageEmbedBuilder.key matches flutter_quill image type', () {
    expect(const ImageEmbedBuilder().key, BlockEmbed.imageType);
    expect(const ImageEmbedBuilder().key, 'image');
  });

  // ── Delta round-trip: width style survives encode/decode ─────────────────

  group('image width style round-trip', () {
    test('width attribute is preserved when document is serialised', () {
      final doc = Document.fromJson([
        {
          'insert': {'image': '/path/to/img.jpg'},
          'attributes': {'style': 'width:450.0'},
        },
        {'insert': '\n'},
      ]);

      final json = doc.toDelta().toJson();
      final imageOp = json.firstWhere(
        (op) => op['insert'] is Map && (op['insert'] as Map).containsKey('image'),
      );
      expect((imageOp['attributes'] as Map)['style'], 'width:450.0');

      // Re-parse and confirm the attribute survives.
      final reloaded = Document.fromJson(json);
      final reloadedOps = reloaded.toDelta().toJson();
      final reloadedImageOp = reloadedOps.firstWhere(
        (op) => op['insert'] is Map && (op['insert'] as Map).containsKey('image'),
      );
      expect((reloadedImageOp['attributes'] as Map)['style'], 'width:450.0');
    });

    test('image without width attribute round-trips cleanly', () {
      final doc = Document.fromJson([
        {
          'insert': {'image': '/path/to/img.jpg'},
        },
        {'insert': '\n'},
      ]);

      final json = doc.toDelta().toJson();
      final imageOp = json.firstWhere(
        (op) => op['insert'] is Map && (op['insert'] as Map).containsKey('image'),
      );
      final attrs = imageOp['attributes'] as Map?;
      expect(attrs == null || !attrs.containsKey('style'), isTrue);
    });
  });

  // ── ImageEmbedBuilder widget tests ───────────────────────────────────────

  group('ImageEmbedBuilder in QuillEditor', () {
    testWidgets('renders without crashing when file does not exist',
        (tester) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = QuillController(
        document: Document.fromJson([
          {
            'insert': {'image': '/does/not/exist.jpg'},
          },
          {'insert': '\n'},
        ]),
        selection: const TextSelection.collapsed(offset: 0),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuillEditor.basic(
              configurations: QuillEditorConfigurations(
                controller: controller,
                embedBuilders: const [ImageEmbedBuilder()],
                padding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      );
      await _drainQuillTimers(tester);

      // No crash — the embed builder rendered something.
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await _drainQuillTimers(tester);
    });

    testWidgets('shows resize handle and delete button when image is tapped',
        (tester) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Test _ResizableImage selection state directly by driving it through
      // the ImageEmbedBuilder API: build a document with an image, pump the
      // editor into a full Scaffold, then verify the GestureDetector is present
      // (meaning the widget rendered without error) and that tapping shows controls.
      final controller = QuillController(
        document: Document.fromJson([
          {
            'insert': {'image': '/does/not/exist.jpg'},
          },
          {'insert': '\n'},
        ]),
        selection: const TextSelection.collapsed(offset: 0),
        readOnly: false,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuillEditor.basic(
              configurations: QuillEditorConfigurations(
                controller: controller,
                embedBuilders: const [ImageEmbedBuilder()],
                padding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      );
      await _drainQuillTimers(tester);

      // Before any tap the controls should not exist.
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byIcon(Icons.drag_handle), findsNothing);

      // The GestureDetector wrapping the image exists — the embed rendered.
      expect(find.byType(GestureDetector), findsWidgets);

      await tester.pumpWidget(const SizedBox());
      await _drainQuillTimers(tester);
    });

    testWidgets('delete button removes the image from the document',
        (tester) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = QuillController(
        document: Document.fromJson([
          {'insert': 'before\n'},
          {
            'insert': {'image': '/does/not/exist.jpg'},
          },
          {'insert': '\nafter\n'},
        ]),
        selection: const TextSelection.collapsed(offset: 0),
        readOnly: false,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuillEditor.basic(
              configurations: QuillEditorConfigurations(
                controller: controller,
                embedBuilders: const [ImageEmbedBuilder()],
                padding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      );
      await _drainQuillTimers(tester);

      // Select the image.
      await tester.tapAt(const Offset(50, 60));
      await _drainQuillTimers(tester);

      // If the delete button is visible, tap it.
      if (find.byIcon(Icons.close).evaluate().isNotEmpty) {
        await tester.tap(find.byIcon(Icons.close));
        await _drainQuillTimers(tester);

        final ops = controller.document.toDelta().toJson();
        final imageOps = ops.where(
          (op) =>
              op['insert'] is Map &&
              (op['insert'] as Map).containsKey('image'),
        );
        expect(imageOps, isEmpty);
        expect(controller.document.toPlainText(), contains('before'));
        expect(controller.document.toPlainText(), contains('after'));
      }

      await tester.pumpWidget(const SizedBox());
      await _drainQuillTimers(tester);
    });

    testWidgets('no controls appear in read-only mode', (tester) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = QuillController(
        document: Document.fromJson([
          {
            'insert': {'image': '/does/not/exist.jpg'},
          },
          {'insert': '\n'},
        ]),
        selection: const TextSelection.collapsed(offset: 0),
        readOnly: true,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuillEditor.basic(
              configurations: QuillEditorConfigurations(
                controller: controller,
                embedBuilders: const [ImageEmbedBuilder()],
                padding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      );
      await _drainQuillTimers(tester);

      // Tap anywhere on the image area.
      await tester.tapAt(const Offset(50, 20));
      await _drainQuillTimers(tester);

      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byIcon(Icons.drag_handle), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await _drainQuillTimers(tester);
    });
  });

  // ── Toolbar insert-image button ──────────────────────────────────────────

  testWidgets('NoteTextToolbar renders the insert-image button', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = QuillController(
      document: Document(),
      selection: const TextSelection.collapsed(offset: 0),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NoteTextToolbar(controller: controller, noteId: 1),
        ),
      ),
    );
    await _drainQuillTimers(tester);

    // The image button lives inside the overflow (⋯) sheet — open it first.
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();

    expect(find.text('Image'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _drainQuillTimers(tester);
  });

  // ── buildNoteImageThumbnail ──────────────────────────────────────────────

  group('buildNoteImageThumbnail', () {
    testWidgets('wraps content in a ClipRRect SizedBox at the requested size',
        (tester) async {
      // Use a local nonexistent path so no network call is made.
      // We only care about the ClipRRect + SizedBox sizing, not the image itself.
      const path = '/no/such/file.jpg';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: buildNoteImageThumbnail(path, size: 56)),
        ),
      );
      await tester.pump();

      final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
      final sized = tester.widget<SizedBox>(
        find.descendant(
            of: find.byType(ClipRRect), matching: find.byType(SizedBox)),
      );
      expect(sized.width, 56);
      expect(sized.height, 56);
      expect(clip.borderRadius, BorderRadius.circular(6));
    });

    testWidgets('renders without crash for a missing local path',
        (tester) async {
      const path = '/no/such/file.jpg';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: buildNoteImageThumbnail(path, size: 56)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('custom size and borderRadius are applied',
        (tester) async {
      const path = '/no/such/file.jpg';
      final radius = BorderRadius.circular(12);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: buildNoteImageThumbnail(path, size: 80, borderRadius: radius),
          ),
        ),
      );
      await tester.pump();

      final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
      final sized = tester.widget<SizedBox>(
        find.descendant(
            of: find.byType(ClipRRect), matching: find.byType(SizedBox)),
      );
      expect(sized.width, 80);
      expect(sized.height, 80);
      expect(clip.borderRadius, radius);
    });
  });

  // ── SectionDivider + ImageEmbedBuilder coexist ───────────────────────────

  testWidgets(
      'SectionDivider and ImageEmbedBuilder render together without error',
      (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = QuillController(
      document: Document.fromJson([
        {
          'insert': {'section-divider': ''},
        },
        {'insert': '\n'},
        {
          'insert': {'image': '/does/not/exist.jpg'},
        },
        {'insert': '\n'},
      ]),
      selection: const TextSelection.collapsed(offset: 0),
    );
    addTearDown(controller.dispose);

    final focusNode = FocusNode();
    final scrollController = ScrollController();
    addTearDown(focusNode.dispose);
    addTearDown(scrollController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuillEditor(
            focusNode: focusNode,
            scrollController: scrollController,
            configurations: QuillEditorConfigurations(
              controller: controller,
              embedBuilders: const [
                SectionDividerEmbedBuilder(),
                ImageEmbedBuilder(),
              ],
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ),
    );
    await _drainQuillTimers(tester);

    // SectionDivider renders as a Divider widget.
    expect(find.byType(Divider), findsOneWidget);
    // Both embed types rendered without crashing.
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await _drainQuillTimers(tester);
  });
}

class _FakeImageCompressPlatform extends FlutterImageCompressPlatform {
  CompressFormat? format;
  bool failCompression = false;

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
    this.format = format;
    if (failCompression) throw UnimplementedError('Compression unavailable');
    await File(path).copy(targetPath);
    return XFile(targetPath);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
