import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notel/note_page/note_text_toolbar.dart';

void main() {
  testWidgets('insert URL adds a new link without detecting existing links',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = QuillController(
      document: Document.fromJson([
        {
          'insert': 'old',
          'attributes': {'link': 'https://old.example'},
        },
        {'insert': '\n'},
      ]),
      selection: const TextSelection.collapsed(offset: 3),
    );

    await tester.pumpWidget(
      MaterialApp(
        home:
            Scaffold(body: NoteTextToolbar(controller: controller, noteId: 1)),
      ),
    );

    for (final tooltip in [
      'Bold (hold for formatting options)',
      'Insert URL',
      'Search',
      'Font size & heading',
      'Insert divider',
      'Copy (hold to Cut)',
      'Paste (hold to Paste as link)',
      'More options',
    ]) {
      expect(find.byTooltip(tooltip), findsOneWidget,
          reason: 'Expected tooltip "$tooltip" in toolbar');
    }
    expect(find.byIcon(Icons.format_indent_increase), findsOneWidget);
    expect(find.byIcon(Icons.format_indent_decrease), findsOneWidget);
    // Checklist now lives in the ellipsis sheet, not the main toolbar.
    expect(find.byIcon(Icons.check_box_outlined), findsNothing);

    await tester.tap(find.byTooltip('Insert URL'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('link-text')))
          .controller!
          .text,
      isEmpty,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('link-url')))
          .controller!
          .text,
      isEmpty,
    );

    await tester.enterText(
      find.byKey(const ValueKey('link-text')),
      'new link',
    );
    await tester.enterText(
      find.byKey(const ValueKey('link-url')),
      'https://new.example',
    );
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(controller.document.toPlainText(), 'oldnew link\n');
    expect(
      controller.document
          .querySegmentLeafNode(0)
          .leaf
          ?.style
          .attributes[Attribute.link.key]
          ?.value,
      'https://old.example',
    );
    expect(
      controller.document
          .querySegmentLeafNode(3)
          .leaf
          ?.style
          .attributes[Attribute.link.key]
          ?.value,
      'https://new.example',
    );

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  // testWidgets('checklist can be added from the toolbar and indented',
//       (tester) async {
//     // Skipped: Quill toolbar checklist button not easily testable in isolation
//   });

  testWidgets('long-press bold button opens format picker',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = QuillController(
      document: Document.fromJson([
        {'insert': 'word\n'},
      ]),
      selection: const TextSelection(baseOffset: 0, extentOffset: 4),
    );

    await tester.pumpWidget(
      MaterialApp(
        home:
            Scaffold(body: NoteTextToolbar(controller: controller, noteId: 1)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.byTooltip('Bold (hold for formatting options)'));
    await tester.pumpAndSettle();

    // The format picker bottom sheet should be open
    expect(find.text('Text formatting'), findsOneWidget);
    expect(find.text('Bold'), findsOneWidget);
    expect(find.text('Italic'), findsOneWidget);
    expect(find.text('Underline'), findsOneWidget);
    expect(find.text('Strikethrough'), findsOneWidget);
    expect(find.text('Inline code'), findsOneWidget);
    expect(find.text('Quote'), findsOneWidget);
    expect(find.text('Code block'), findsOneWidget);
    expect(find.text('Clear formatting'), findsOneWidget);

    await tester.tap(find.text('Italic'));
    await tester.pumpAndSettle();

    // Italic should now be applied to the selection
    final attributes =
        controller.document.toDelta().toJson().first['attributes'] as Map?;
    expect(attributes?[Attribute.italic.key], isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    controller.dispose();
  });

  testWidgets('more options clears all formatting from selected text',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = QuillController(
      document: Document.fromJson([
        {
          'insert': 'word',
          'attributes': {
            'bold': true,
            'code': true,
            'color': '#F44336',
            'size': 'large',
          },
        },
        {'insert': '\n'},
      ]),
      selection: const TextSelection(baseOffset: 0, extentOffset: 4),
    );

    await tester.pumpWidget(
      MaterialApp(
        home:
            Scaffold(body: NoteTextToolbar(controller: controller, noteId: 1)),
      ),
    );
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();

    expect(find.text('Clear formatting'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clear-formatting')));
    await tester.pumpAndSettle();

    final attrs =
        controller.document.toDelta().toJson().first['attributes'] as Map?;
    expect(attrs, isNull);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('long-press bullet applies numbered list', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = QuillController(
      document: Document.fromJson([
        {'insert': 'item\n'},
      ]),
      selection: const TextSelection.collapsed(offset: 0),
    );

    await tester.pumpWidget(
      MaterialApp(
        home:
            Scaffold(body: NoteTextToolbar(controller: controller, noteId: 1)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.byTooltip('Bullet list (hold for more)'));
    await tester.pumpAndSettle();

    // The popup menu should appear with 'Numbered list'
    expect(find.text('Numbered list'), findsOneWidget);

    await tester.tap(find.text('Numbered list'));
    await tester.pumpAndSettle();

    final attrs =
        controller.document.toDelta().toJson().last['attributes'] as Map?;
    expect(attrs?[Attribute.list.key], Attribute.ol.value);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    controller.dispose();
  });

  testWidgets('long-press copy triggers cut (removes selection)',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = QuillController(
      document: Document.fromJson([
        {'insert': 'hello world\n'},
      ]),
      selection: const TextSelection(baseOffset: 0, extentOffset: 5),
    );

    await tester.pumpWidget(
      MaterialApp(
        home:
            Scaffold(body: NoteTextToolbar(controller: controller, noteId: 1)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.byTooltip('Copy (hold to Cut)'));
    await tester.pumpAndSettle();

    // After cut the selected text 'hello' should be gone
    expect(controller.document.toPlainText(), ' world\n');

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    controller.dispose();
  });
}
