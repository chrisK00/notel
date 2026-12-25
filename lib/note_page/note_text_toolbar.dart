import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:notel/infrastructure/editor_shortcut.dart';

import 'calculator_sheet.dart';
import 'image_embed.dart';
import 'notel_clipboard.dart';
import 'section_divider.dart';

class NoteTextToolbar extends StatelessWidget {
  const NoteTextToolbar({
    super.key,
    required QuillController controller,
    required this.noteId,
    this.shortcuts = const [],
  }) : _controller = controller;

  /// Shows a bottom sheet with common text formatting options.
  void _showFormatPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 4, bottom: 4),
                child: Text(
                  'Text formatting',
                  style: Theme.of(sheetContext).textTheme.labelSmall,
                ),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.format_bold),
                title: const Text('Bold'),
                onTap: () {
                  _controller.formatSelection(Attribute.bold);
                  Navigator.pop(sheetContext);
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.format_italic),
                title: const Text('Italic'),
                onTap: () {
                  _controller.formatSelection(Attribute.italic);
                  Navigator.pop(sheetContext);
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.format_underlined),
                title: const Text('Underline'),
                onTap: () {
                  _controller.formatSelection(Attribute.underline);
                  Navigator.pop(sheetContext);
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.strikethrough_s),
                title: const Text('Strikethrough'),
                onTap: () {
                  _controller.formatSelection(Attribute.strikeThrough);
                  Navigator.pop(sheetContext);
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.format_size),
                title: const Text('Inline code'),
                onTap: () {
                  _controller.formatSelection(Attribute.inlineCode);
                  Navigator.pop(sheetContext);
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.format_quote),
                title: const Text('Quote'),
                onTap: () {
                  _controller.formatSelection(Attribute.blockQuote);
                  Navigator.pop(sheetContext);
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.code),
                title: const Text('Code block'),
                onTap: () {
                  _controller.formatSelection(Attribute.codeBlock);
                  Navigator.pop(sheetContext);
                },
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 4, bottom: 4),
                child: Text(
                  'Clear formatting',
                  style: Theme.of(sheetContext).textTheme.labelSmall,
                ),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.format_clear),
                title: const Text('Clear all formatting'),
                onTap: () {
                  _controller
                      .formatSelection(Attribute.clone(Attribute.bold, null));
                  _controller
                      .formatSelection(Attribute.clone(Attribute.italic, null));
                  _controller.formatSelection(
                      Attribute.clone(Attribute.underline, null));
                  _controller.formatSelection(
                      Attribute.clone(Attribute.strikeThrough, null));
                  _controller.formatSelection(
                      Attribute.clone(Attribute.inlineCode, null));
                  _controller
                      .formatSelection(Attribute.clone(Attribute.script, null));
                  Navigator.pop(sheetContext);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  static bool _looksLikeUrl(String text) {
    final lower = text.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('www.')) {
      return true;
    }
    final uri = Uri.tryParse(text);
    return uri != null && uri.hasScheme && !text.contains(' ');
  }

  final QuillController _controller;
  final int noteId;
  final List<EditorShortcut> shortcuts;

  void _showCalculator(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CalculatorSheet(controller: _controller),
    );
  }

  /// Combined font size + heading picker (one "Aa" button).
  void _showStylePicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 4, bottom: 4),
                child: Text(
                  'Heading',
                  style: Theme.of(sheetContext).textTheme.labelSmall,
                ),
              ),
              for (final option in const [
                ('Normal text', null),
                ('Heading 1', 1),
                ('Heading 2', 2),
                ('Heading 3', 3),
              ])
                ListTile(
                  dense: true,
                  title: Text(
                    option.$1,
                    style: option.$2 == null
                        ? null
                        : TextStyle(
                            fontSize: switch (option.$2) {
                              1 => 22.0,
                              2 => 19.0,
                              _ => 17.0,
                            },
                            fontWeight: FontWeight.bold,
                          ),
                  ),
                  onTap: () {
                    _controller.formatSelection(
                      Attribute.fromKeyValue(Attribute.header.key, option.$2),
                    );
                    Navigator.of(sheetContext).pop();
                  },
                ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 4, bottom: 4),
                child: Text(
                  'Font size',
                  style: Theme.of(sheetContext).textTheme.labelSmall,
                ),
              ),
              for (final option in const [
                ('Small', 'small'),
                ('Normal', null),
                ('Large', 'large'),
                ('Huge', 'huge'),
              ])
                ListTile(
                  dense: true,
                  title: Text(
                    option.$1,
                    style: TextStyle(
                      fontSize: switch (option.$1) {
                        'Small' => 12.0,
                        'Large' => 20.0,
                        'Huge' => 26.0,
                        _ => 16.0,
                      },
                    ),
                  ),
                  onTap: () {
                    _controller.formatSelection(
                      Attribute.fromKeyValue(Attribute.size.key, option.$2),
                    );
                    Navigator.of(sheetContext).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ellipsis (⋯) overflow sheet — quick inserts + extra formatting.
  void _showMoreSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => Material(
        color: Theme.of(context).colorScheme.surface,
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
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
                ListTile(
                  key: const ValueKey('clear-formatting'),
                  leading: const Icon(Icons.format_clear),
                  title: const Text('Clear formatting'),
                  subtitle: const Text('Remove formatting from selected text'),
                  onTap: () {
                    final attributes = <Attribute>{};
                    for (final style in _controller.getAllSelectionStyles()) {
                      attributes.addAll(style.attributes.values);
                    }
                    for (final attribute in attributes) {
                      _controller.formatSelection(
                        Attribute.clone(attribute, null),
                      );
                    }
                    Navigator.pop(sheetContext);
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
                    showListCheck: true,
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
                        onPressed: () =>
                            NotelClipboard.cutSelection(_controller),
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

  /// Opens the link dialog with the URL prefilled (used by paste-as-link).
  Future<void> _showLinkDialogPrefilled(
    BuildContext context, {
    required String url,
  }) async {
    final selection = _controller.selection;
    if (!selection.isValid) return;

    final start = selection.start;
    final length = selection.end - selection.start;
    final selectedText =
        length > 0 ? _controller.document.getPlainText(start, length) : url;

    final result = await showDialog<_LinkDraft>(
      context: context,
      builder: (context) => _LinkDialog(
        initialText: selectedText,
        initialUrl: url,
      ),
    );
    if (result == null) return;

    _controller
      ..replaceText(start, length, result.text, null)
      ..formatText(start, result.text.length, LinkAttribute(result.url));
  }

  /// Paste as a clickable link: if the clipboard holds a URL, open the link
  /// dialog prefilled with it. Otherwise fall back to a normal paste.
  Future<void> _pasteAsLink(BuildContext context) async {
    final data = await Clipboard.getData('text/plain');
    final clipboardText = data?.text?.trim() ?? '';

    if (clipboardText.isEmpty || !_looksLikeUrl(clipboardText)) {
      await NotelClipboard.pasteClipboard(_controller);
      return;
    }

    if (!context.mounted) return;
    await _showLinkDialogPrefilled(context, url: clipboardText);
  }

  /// Bottom sheet offering list type options anchored reliably at the bottom.
  void _showListPickerBottomSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.only(left: 16, top: 8, bottom: 4),
              child: Text(
                'List type',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.format_list_numbered, size: 18),
              title: const Text('Numbered list'),
              onTap: () {
                _controller.formatSelection(Attribute.ol);
                Navigator.of(sheetContext).pop();
              },
            ),
            ListTile(
              leading: const Icon(Icons.format_list_bulleted, size: 18),
              title: const Text('Bullet list'),
              onTap: () {
                _controller.formatSelection(Attribute.ul);
                Navigator.of(sheetContext).pop();
              },
            ),
            ListTile(
              leading: const Icon(Icons.check_box_outline_blank, size: 18),
              title: const Text('Checklist'),
              onTap: () {
                _controller.formatSelection(Attribute.unchecked);
                Navigator.of(sheetContext).pop();
              },
            ),
          ],
        ),
      ),
    );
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
              bold: QuillToolbarToggleStyleButtonOptions(
                iconSize: 21,
                iconButtonFactor: 2,
                childBuilder: (options, extra) => Tooltip(
                  message: 'Bold (hold for formatting options)',
                  child: GestureDetector(
                    onLongPress: () => _showFormatPicker(extra.context),
                    child: IconButton(
                      icon: Icon(
                        Icons.format_bold,
                        size: options.iconSize ?? 18,
                        color: extra.isToggled
                            ? Theme.of(extra.context).colorScheme.primary
                            : null,
                      ),
                      onPressed: extra.onPressed,
                    ),
                  ),
                ),
              ),
              listBullets: QuillToolbarToggleStyleButtonOptions(
                childBuilder: (options, extra) => _HoldButton(
                  tooltip: 'Bullet list (hold for more)',
                  icon: Icons.format_list_bulleted,
                  size: options.iconSize ?? 18,
                  isActive: extra.isToggled,
                  onPress: extra.onPressed,
                  // Use a bottom sheet for reliable positioning instead of
                  // a popup menu anchored at an unreliable render object.
                  onHold: () => _showListPickerBottomSheet(context),
                ),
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
            showListCheck: false,
            showQuote: false,
            showLink: false,
            showClipboardCopy: false,
            showClipboardCut: false,
            showClipboardPaste: false,
            customButtons: [
              // Combined font size + heading picker (single "Aa" button).
              QuillToolbarCustomButtonOptions(
                icon: const Icon(Icons.text_fields, size: 18),
                tooltip: 'Font size & heading',
                onPressed: () => _showStylePicker(context),
              ),
              QuillToolbarCustomButtonOptions(
                icon: const Icon(Icons.horizontal_rule, size: 18),
                tooltip: 'Insert divider',
                onPressed: _insertSectionDivider,
              ),
              // Copy — hold to cut
              QuillToolbarCustomButtonOptions(
                childBuilder: (options, extra) => _HoldButton(
                  tooltip: 'Copy (hold to Cut)',
                  icon: Icons.copy,
                  size: 18,
                  onPress: () => NotelClipboard.copySelection(_controller),
                  onHold: () => NotelClipboard.cutSelection(_controller),
                ),
              ),
              // Paste — hold to paste as link
              QuillToolbarCustomButtonOptions(
                childBuilder: (options, extra) => _HoldButton(
                  tooltip: 'Paste (hold to Paste as link)',
                  icon: Icons.paste,
                  size: 18,
                  onPress: () => NotelClipboard.pasteClipboard(_controller),
                  onHold: () => _pasteAsLink(context),
                ),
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

/// Reusable toolbar icon button that supports both tap and long-press.
/// Used for buttons where holding reveals an alternate action.
class _HoldButton extends StatelessWidget {
  const _HoldButton({
    required this.tooltip,
    required this.icon,
    required this.onPress,
    required this.onHold,
    this.size = 18,
    this.isActive = false,
  });

  final String tooltip;
  final IconData icon;
  final double size;
  final bool isActive;
  final VoidCallback? onPress;
  final VoidCallback onHold;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onLongPress: onHold,
        child: IconButton(
          icon: Icon(
            icon,
            size: size,
            color: isActive ? Theme.of(context).colorScheme.primary : null,
          ),
          onPressed: onPress,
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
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
