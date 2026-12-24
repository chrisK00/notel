import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:notel/infrastructure/editor_shortcut.dart';

import 'calculator_sheet.dart';
import 'exercise_embed.dart';
import 'image_embed.dart';
import 'comment_threads_sheet.dart';
import 'notel_clipboard.dart';
import 'section_divider.dart';

class NoteTextToolbar extends StatelessWidget {
  const NoteTextToolbar({
    super.key,
    required QuillController controller,
    required this.noteId,
    this.shortcuts = const [],
    this.onCommentsClosed,
  }) : _controller = controller;

  final QuillController _controller;
  final int noteId;
  final List<EditorShortcut> shortcuts;

  /// Called after the comments sheet closes so the editor can refresh highlights.
  final VoidCallback? onCommentsClosed;

  Future<void> _showComments(BuildContext context) {
    final selection = _controller.selection;
    final validSelection = selection.isValid && !selection.isCollapsed;
    final startOffset = validSelection ? selection.start : 0;
    final endOffset = validSelection ? selection.end : 0;
    final quotedText = validSelection
        ? _controller.document
            .getPlainText(startOffset, endOffset - startOffset)
        : '';
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: MediaQuery.viewInsetsOf(context),
        child: CommentThreadsSheet(
          noteId: noteId,
          quotedText: quotedText,
          startOffset: startOffset,
          endOffset: endOffset,
        ),
      ),
    ).then((_) => onCommentsClosed?.call());
  }

  void _showCalculator(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CalculatorSheet(controller: _controller),
    );
  }

  void _showHeaderPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      barrierColor: Colors.transparent,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in const [
              ('Normal', null),
              ('Heading 1', 1),
              ('Heading 2', 2),
              ('Heading 3', 3),
            ])
              ListTile(
                title: Text(option.$1),
                onTap: () {
                  _controller.formatSelection(
                    Attribute.fromKeyValue(Attribute.header.key, option.$2),
                  );
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showFontSizePicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      barrierColor: Colors.transparent,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in const [
              ('Small', 'small'),
              ('Large', 'large'),
              ('Huge', 'huge'),
              ('Normal', null),
            ])
              ListTile(
                title: Text(option.$1),
                onTap: () {
                  _controller.formatSelection(
                    Attribute.fromKeyValue(Attribute.size.key, option.$2),
                  );
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Ellipsis (⋯) overflow sheet — image, exercise, calculator + extra formatting.
  void _showMoreSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      barrierColor: Colors.transparent,
      builder: (sheetContext) => Material(
        color: Theme.of(context).colorScheme.surface,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Quick-insert row: image / exercise / calculator
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _EllipsisButton(
                    icon: Icons.image_outlined,
                    label: 'Image',
                    onTap: () {
                      Navigator.pop(sheetContext);
                      pickAndInsertImage(context, _controller);
                    },
                  ),
                  _EllipsisButton(
                    icon: Icons.fitness_center,
                    label: 'Exercise',
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      await _insertExercise(context);
                    },
                  ),
                  _EllipsisButton(
                    icon: Icons.calculate_outlined,
                    label: 'Calculator',
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _showCalculator(context);
                    },
                  ),
                ],
              ),
              ListTile(
                leading: const Icon(Icons.keyboard_command_key_outlined),
                title: const Text('Custom shortcuts'),
                subtitle: Text(shortcuts.isEmpty
                    ? 'No shortcuts configured'
                    : '${shortcuts.length} configured'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showShortcuts(context);
                },
              ),
              const Divider(height: 1),
              QuillToolbar.simple(
                configurations: QuillSimpleToolbarConfigurations(
                  controller: _controller,
                  multiRowsDisplay: true,
                  showFontSize: false,
                  showSubscript: true,
                  showSuperscript: true,
                  showClearFormat: true,
                  showAlignmentButtons: true,
                  showIndent: false,
                  showFontFamily: false,
                  showBoldButton: false,
                  showItalicButton: true,
                  showUnderLineButton: true,
                  showStrikeThrough: true,
                  showColorButton: false,
                  showBackgroundColorButton: false,
                  showHeaderStyle: false,
                  showListNumbers: true,
                  showListBullets: false,
                  showListCheck: false,
                  showCodeBlock: true,
                  showQuote: true,
                  showLink: false,
                  showUndo: false,
                  showRedo: false,
                  showSearchButton: false,
                  showInlineCode: true,
                  showLineHeightButton: false,
                  showDirection: true,
                  showClipboardCut: false,
                  showClipboardCopy: false,
                  showClipboardPaste: false,
                  customButtons: [
                    QuillToolbarCustomButtonOptions(
                      icon: const Icon(Icons.copy_all, size: 18),
                      tooltip: 'Copy current line',
                      onPressed: () => NotelClipboard.copyLine(_controller),
                    ),
                    QuillToolbarCustomButtonOptions(
                      icon: const Icon(Icons.cut, size: 18),
                      tooltip: 'Cut formatted text',
                      onPressed: () => NotelClipboard.cutSelection(_controller),
                    ),
                    QuillToolbarCustomButtonOptions(
                      tooltip: 'Font color',
                      childBuilder: (options, extraOptions) =>
                          QuillToolbarColorButton(
                        controller: extraOptions.controller,
                        isBackground: false,
                      ),
                    ),
                    QuillToolbarCustomButtonOptions(
                      tooltip: 'Background color',
                      childBuilder: (options, extraOptions) =>
                          QuillToolbarColorButton(
                        controller: extraOptions.controller,
                        isBackground: true,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showShortcuts(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: shortcuts.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Add custom shortcuts in Settings.'),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final shortcut in shortcuts)
                    ListTile(
                      title: Text(shortcut.trigger),
                      subtitle: Text(shortcut.replacement),
                      trailing:
                          shortcut.bold ? const Icon(Icons.format_bold) : null,
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _showLinkDialog(BuildContext context) async {
    final selection = _controller.selection;
    if (!selection.isValid) return;

    final start = selection.start;
    final length = selection.end - selection.start;
    final result = await showDialog<_LinkDraft>(
      context: context,
      builder: (context) => _LinkDialog(
        initialText:
            length > 0 ? _controller.document.getPlainText(start, length) : '',
        initialUrl: '',
      ),
    );
    if (result == null) return;

    _controller
      ..replaceText(start, length, result.text, null)
      ..formatText(start, result.text.length, LinkAttribute(result.url));
  }

  void _insertSectionDivider() {
    final selection = _controller.selection;
    if (!selection.isValid) return;

    final plainText = _controller.document.toPlainText();
    final start = selection.start;
    final end = selection.end;
    final insertion = Delta();

    if (start > 0 && plainText[start - 1] != '\n') {
      insertion.insert('\n');
    }
    insertion.insert({SectionDividerEmbedBuilder.type: ''});
    if (end < plainText.length && plainText[end] != '\n') {
      insertion.insert('\n');
    }

    _controller.replaceText(
      start,
      selection.end - selection.start,
      insertion,
      TextSelection.collapsed(offset: start + insertion.length.toInt()),
    );
  }

  Future<void> _insertExercise(BuildContext context) async {
    final exercise = await showExerciseDialog(context);
    if (exercise == null) return;

    final selection = _controller.selection;
    if (!selection.isValid) return;
    final plainText = _controller.document.toPlainText();
    final start = selection.start;
    final end = selection.end;
    final insertion = Delta();

    if (start > 0 && plainText[start - 1] != '\n') {
      insertion.insert('\n');
    }
    insertion.insert({
      ExerciseEmbedBuilder.type: jsonEncode(exercise.toJson()),
    });
    if (end < plainText.length && plainText[end] != '\n') {
      insertion.insert('\n');
    }

    _controller.replaceText(
      start,
      selection.end - selection.start,
      insertion,
      TextSelection.collapsed(offset: start + insertion.length.toInt()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: QuillToolbar.simple(
          configurations: QuillSimpleToolbarConfigurations(
            showFontFamily: false,
            showFontSize: false,
            showHeaderStyle: false,
            showDividers: false,
            showCodeBlock: false,
            showInlineCode: false,
            showStrikeThrough: false,
            showItalicButton: false,
            showUndo: true,
            showRedo: true,
            showSearchButton: true,
            buttonOptions: QuillSimpleToolbarButtonOptions(
              bold: const QuillToolbarToggleStyleButtonOptions(
                iconSize: 21,
                iconButtonFactor: 2,
              ),
              undoHistory: QuillToolbarHistoryButtonOptions(
                childBuilder: (options, extra) => IconButton(
                  tooltip: 'Undo',
                  icon: const Icon(Icons.undo, size: 18),
                  onPressed: extra.onPressed,
                ),
              ),
              redoHistory: QuillToolbarHistoryButtonOptions(
                childBuilder: (options, extra) => IconButton(
                  tooltip: 'Redo',
                  icon: const Icon(Icons.redo, size: 18),
                  onPressed: extra.onPressed,
                ),
              ),
            ),
            showColorButton: false,
            showBackgroundColorButton: false,
            showUnderLineButton: false,
            showSubscript: false,
            showSuperscript: false,
            showClearFormat: false,
            showIndent: true,
            showListNumbers: false,
            showListBullets: true,
            showListCheck: true,
            showQuote: false,
            showLink: false,
            showClipboardCopy: false,
            showClipboardCut: false,
            showClipboardPaste: false,
            customButtons: [
              QuillToolbarCustomButtonOptions(
                icon: const Icon(Icons.format_size, size: 18),
                tooltip: 'Font size',
                onPressed: () => _showFontSizePicker(context),
              ),
              QuillToolbarCustomButtonOptions(
                icon: const Icon(Icons.title, size: 18),
                tooltip: 'Text style',
                onPressed: () => _showHeaderPicker(context),
              ),
              QuillToolbarCustomButtonOptions(
                icon: const Icon(Icons.horizontal_rule, size: 18),
                tooltip: 'Insert divider',
                onPressed: _insertSectionDivider,
              ),
              QuillToolbarCustomButtonOptions(
                icon: const Icon(Icons.mode_comment_outlined, size: 18),
                tooltip: 'Comments',
                onPressed: () => _showComments(context),
              ),
              QuillToolbarCustomButtonOptions(
                icon: const Icon(Icons.copy, size: 18),
                tooltip: 'Copy formatted text',
                onPressed: () => NotelClipboard.copySelection(_controller),
              ),
              QuillToolbarCustomButtonOptions(
                icon: const Icon(Icons.paste, size: 18),
                tooltip: 'Paste formatted text',
                onPressed: () => NotelClipboard.pasteClipboard(_controller),
              ),
              QuillToolbarCustomButtonOptions(
                icon: const Icon(Icons.link, size: 18),
                tooltip: 'Insert URL',
                onPressed: () => _showLinkDialog(context),
              ),
              QuillToolbarCustomButtonOptions(
                icon: const Icon(Icons.more_horiz, size: 18),
                tooltip: 'More options',
                onPressed: () => _showMoreSheet(context),
              ),
            ],
            multiRowsDisplay: false,
            controller: _controller,
          ),
        ),
      ),
    );
  }
}

/// A compact icon+label button used in the ellipsis overflow sheet.
class _EllipsisButton extends StatelessWidget {
  const _EllipsisButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _LinkDraft {
  const _LinkDraft(this.text, this.url);

  final String text;
  final String url;
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog({
    required this.initialText,
    required this.initialUrl,
  });

  final String initialText;
  final String initialUrl;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final TextEditingController _textController;
  late final TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialText);
    _urlController = TextEditingController(text: widget.initialUrl);
  }

  @override
  void dispose() {
    _textController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  bool get _canApply =>
      _textController.text.trim().isNotEmpty &&
      _urlController.text.trim().isNotEmpty;

  void _apply() {
    if (!_canApply) return;
    Navigator.of(context).pop(
      _LinkDraft(
        _textController.text.trim(),
        _urlController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Insert URL'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('link-text'),
            controller: _textController,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Text'),
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.next,
          ),
          TextField(
            key: const ValueKey('link-url'),
            controller: _urlController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'URL'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _apply(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _canApply ? _apply : null,
          child: const Text('OK'),
        ),
      ],
    );
  }
}
