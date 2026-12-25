import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:intl/intl.dart';
import 'package:notel/console.dart';
import 'package:notel/dialogs/yes_or_no_dialog.dart';
import 'package:notel/infrastructure/auto_backup_service.dart';
import 'package:notel/infrastructure/date_only.dart';
import 'package:notel/infrastructure/db.dart';
import 'package:notel/infrastructure/editor_shortcut.dart';
import 'package:notel/infrastructure/note.dart';
import 'package:notel/infrastructure/settings_repository.dart';
import 'package:notel/main.dart';
import 'package:notel/note_page/note_page_repository.dart';
import 'package:notel/note_page/section_divider.dart';
import 'package:notel/note_page/exercise_embed.dart';
import 'package:notel/note_page/note_attachments_sheet.dart';
import 'package:notel/note_page/image_embed.dart';
import 'package:notel/note_page/note_text_toolbar.dart';
import 'package:notel/note_page/note_category_picker.dart';
import 'package:notel/note_page/timer_sheet.dart';
import 'package:notel/note_page/timer_service.dart';
import 'package:notel/notes_provider.dart';
import 'package:notel/search/search_query.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class _FastCaretScrollController extends ScrollController {
  @override
  Future<void> animateTo(
    double offset, {
    required Duration duration,
    required Curve curve,
  }) {
    return super.animateTo(
      offset,
      duration: const Duration(milliseconds: 80),
      curve: Curves.easeOut,
    );
  }
}

abstract class NoteBasePage<T extends StatefulWidget> extends State<T> {
  final controller = QuillController(
    document: Document(),
    selection: const TextSelection.collapsed(offset: 0),
    keepStyleOnNewLine: false,
  );
  final FocusNode _focusNode = FocusNode();
  // Shared with Quill (scrollable: false) so its caret-follow scrolls this view
  // only when the caret would otherwise be off-screen.
  final ScrollController _scrollController = _FastCaretScrollController();
  Note note = Note(id: 0);
  var hasUnsavedChanges = false;
  String timeShortcut = "..";
  List<EditorShortcut> editorShortcuts = [];
  bool get isNewNote => false;
  bool _autoEditExistingNotes = false;
  double _editorFontSize = 16;
  double _editorRowSpacing = 6;
  bool _isDocEmpty = false;
  bool get shouldAutoFocus =>
      isNewNote || _isDocEmpty || _autoEditExistingNotes;
  final TextEditingController textEditingController = TextEditingController();
  StreamSubscription<DocChange>? _docChangeSub;
  bool _isExpandingShortcut = false;
  int _editRevision = 0;
  Future<void>? _pendingRecoveryDraftSave;
  bool _isFinalizingEdits = false;
  double _lastEditedOpacity = 0.85;
  double _listItemSize = 18.0;

  List<({int offset, int length})> searchMatches = [];
  int searchMatchIndex = 0;
  bool showSearchNavigator = false;
  String searchTermsSummary = '';
  bool _keepScreenOn = false;
  bool get hasInitialRecoveryDraft => false;

  void attachDocListener() {
    _docChangeSub?.cancel();
    _docChangeSub = controller.document.changes.listen(onTextChanged);
  }

  void detachDocListener() {
    _docChangeSub?.cancel();
    _docChangeSub = null;
  }

  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _focusNode.canRequestFocus = isNewNote;
    _lifecycleListener = AppLifecycleListener(
      onInactive: _saveRecoveryDraftOnAppBackground,
      onPause: _saveRecoveryDraftOnAppBackground,
      onHide: _saveRecoveryDraftOnAppBackground,
    );
    _initAll();
  }

  Future<void> _initAll() async {
    await Future.wait([
      _loadSettings(),
      initNote(),
    ]);
    if (mounted) {
      _isDocEmpty = controller.document.toPlainText().trim().isEmpty;
      if (shouldAutoFocus) {
        _focusNode.canRequestFocus = true;
        if (searchMatches.isEmpty) {
          setCaretToEnd();
        }
        _focusNode.requestFocus();
      } else {
        _focusNode.canRequestFocus = false;
        _focusNode.unfocus();
        FocusManager.instance.primaryFocus?.unfocus();
      }
      attachDocListener();
      setState(() => hasUnsavedChanges = hasInitialRecoveryDraft);
      await SettingsRepository(Db.instance).insertOrUpdate(
        StringSettings.activeNoteIdKey,
        () => StringSettings(
          StringSettings.activeNoteIdKey,
          note.id.toString(),
        ).toMap(),
      );
      await SettingsRepository(Db.instance).insertOrUpdate(
        StringSettings.recentNoteIdKey,
        () => StringSettings(
          StringSettings.recentNoteIdKey,
          note.id.toString(),
        ).toMap(),
      );
    }
  }

  Future<void> _saveRecoveryDraftOnAppBackground() async {
    if (!mounted || !hasUnsavedChanges || note.id <= 0 || _isFinalizingEdits) {
      return;
    }

    final pendingSave = _pendingRecoveryDraftSave;
    if (pendingSave != null) {
      try {
        await pendingSave;
      } catch (error, stackTrace) {
        _reportRecoveryDraftSaveFailure(error, stackTrace);
      }
      return;
    }

    late final Future<void> save;
    save = _writeRecoveryDraftUntilCurrent().whenComplete(() {
      if (identical(_pendingRecoveryDraftSave, save)) {
        _pendingRecoveryDraftSave = null;
      }
    });
    _pendingRecoveryDraftSave = save;
    try {
      await save;
    } catch (error, stackTrace) {
      _reportRecoveryDraftSaveFailure(error, stackTrace);
    }
  }

  Future<void> _writeRecoveryDraftUntilCurrent() async {
    var savedRevision = -1;
    while (mounted && hasUnsavedChanges && savedRevision != _editRevision) {
      final revision = _editRevision;
      clearSearchHighlights();
      final bodyJson = jsonEncode(controller.document.toDelta().toJson());
      await NotePageRepository.saveRecoveryDraft(
        note.id,
        bodyJson,
        textEditingController.text,
      );
      savedRevision = revision;
    }
  }

  void _reportRecoveryDraftSaveFailure(Object error, StackTrace stackTrace) {
    writeLine('Recovery draft save failed: $error\n$stackTrace');
    AppErrors.showError(
      'Could not save a recovery draft. Use Save before closing the note.',
    );
  }

  Future<void> _loadSettings() async {
    try {
      final repository = SettingsRepository(Db.instance);
      final rows = await repository.db.query(
        Db.settingsTable,
        where: 'id IN (?, ?, ?, ?, ?, ?, ?)',
        whereArgs: [
          StringSettings.timeShortcutKey,
          StringSettings.editorShortcutsKey,
          BoolSettings.autoEditExistingNotesKey,
          StringSettings.editorFontSizeKey,
          StringSettings.editorRowSpacingKey,
          StringSettings.lastEditedOpacityKey,
          StringSettings.listItemSizeKey,
        ],
      );
      if (!mounted) return;
      for (final row in rows) {
        final id = row['id'] as String?;
        final value = row['value'] as String?;
        if (id == StringSettings.timeShortcutKey && value != null) {
          timeShortcut = value;
        } else if (id == StringSettings.editorShortcutsKey && value != null) {
          editorShortcuts = EditorShortcut.decodeList(value);
        } else if (id == BoolSettings.autoEditExistingNotesKey &&
            value != null) {
          _autoEditExistingNotes = bool.tryParse(value) ?? false;
        } else if (id == StringSettings.editorFontSizeKey && value != null) {
          _editorFontSize =
              (double.tryParse(value) ?? 16).clamp(12, 30).toDouble();
        } else if (id == StringSettings.editorRowSpacingKey && value != null) {
          _editorRowSpacing =
              (double.tryParse(value) ?? 6).clamp(0, 20).toDouble();
        } else if (id == StringSettings.lastEditedOpacityKey && value != null) {
          _lastEditedOpacity =
              (double.tryParse(value) ?? 0.85).clamp(0.0, 1.0).toDouble();
        } else if (id == StringSettings.listItemSizeKey && value != null) {
          _listItemSize =
              (double.tryParse(value) ?? 18.0).clamp(10.0, 32.0).toDouble();
        }
      }
    } catch (_) {}
  }

  void handleBottomTap() {
    _focusNode.canRequestFocus = true;
    final plainText = controller.document.toPlainText();
    if (plainText.trim().isEmpty) {
      controller.updateSelection(
        const TextSelection.collapsed(offset: 0),
        ChangeSource.local,
      );
    } else if (plainText.endsWith('\n\n')) {
      controller.updateSelection(
        TextSelection.collapsed(offset: controller.document.length - 1),
        ChangeSource.local,
      );
    } else {
      final insertPos = controller.document.length - 1;
      detachDocListener();
      try {
        controller.replaceText(
          insertPos,
          0,
          '\n',
          TextSelection.collapsed(offset: insertPos + 1),
        );
      } finally {
        attachDocListener();
      }
    }
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    detachDocListener();
    controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    // Always release the wakelock when leaving the note.
    if (_keepScreenOn) {
      WakelockPlus.disable();
    }
    super.dispose();
  }

  /// Strips search highlights and red font colors from loaded note deltas.
  static const _transientColors = {
    '#6750A4', // search background (purple)
    '#FFFFFF', // search foreground (white)
  };

  static bool _isRedTextColor(Object? value) {
    if (value is! String) return false;
    final color = value.trim().toLowerCase();
    if (color == 'red' || color == 'redaccent') return true;

    final hex = color.startsWith('#') ? color.substring(1) : color;
    if (hex.length != 6 && hex.length != 8) return false;
    final rgb =
        int.tryParse(hex.length == 8 ? hex.substring(2) : hex, radix: 16);
    if (rgb == null) return false;

    final hsv = HSVColor.fromColor(Color(0xFF000000 | rgb));
    return hsv.saturation >= 0.5 && (hsv.hue <= 20 || hsv.hue >= 340);
  }

  static List<dynamic> sanitizeDelta(List<dynamic> ops) {
    return ops.map((op) {
      if (op is! Map) return op;
      final attrs = op['attributes'];
      if (attrs is! Map) return op;
      final cleaned = Map<String, dynamic>.from(attrs);
      if (_transientColors.contains(cleaned['color']) ||
          _isRedTextColor(cleaned['color'])) {
        cleaned.remove('color');
      }
      if (_transientColors.contains(cleaned['background'])) {
        cleaned.remove('background');
      }
      if (cleaned.isEmpty) {
        final copy = Map<String, dynamic>.from(op)..remove('attributes');
        return copy;
      }
      return {...op, 'attributes': cleaned};
    }).toList();
  }

  Future initNote();
  Future navigateToPreviousPage(BuildContext context, NotesProvider provider);

  void highlightSearchTerms(SearchQuery? query) {
    if (query == null || query.isEmpty) return;

    final terms = <String>{};
    for (final group in query.textOrGroups) {
      terms.addAll(group.map((t) => t.trim()).where((t) => t.isNotEmpty));
    }
    terms.addAll(
        query.titleTerms.map((t) => t.trim()).where((t) => t.isNotEmpty));
    terms.addAll(
        query.startsWithTerms.map((t) => t.trim()).where((t) => t.isNotEmpty));

    if (terms.isEmpty) return;

    final plainText = controller.document.toPlainText();
    if (plainText.isEmpty) return;

    final matches = <({int offset, int length})>[];
    for (final term in terms) {
      final regex = RegExp(RegExp.escape(term), caseSensitive: false);
      for (final match in regex.allMatches(plainText)) {
        matches.add((offset: match.start, length: match.end - match.start));
      }
    }

    if (matches.isEmpty) return;

    matches.sort((a, b) => a.offset.compareTo(b.offset));

    final wasUnsaved = hasUnsavedChanges;
    detachDocListener();
    const bgAttr = BackgroundAttribute('#6750A4');
    const colorAttr = ColorAttribute('#FFFFFF');
    for (final m in matches) {
      controller.formatText(m.offset, m.length, bgAttr);
      controller.formatText(m.offset, m.length, colorAttr);
    }
    attachDocListener();

    setState(() {
      hasUnsavedChanges = wasUnsaved;
      searchMatches = matches;
      searchMatchIndex = 0;
      showSearchNavigator = true;
      searchTermsSummary = terms.join(', ');
    });

    _jumpToSearchMatch(0);
  }

  void _jumpToSearchMatch(int index) {
    if (index < 0 || index >= searchMatches.length) return;
    final match = searchMatches[index];
    controller.updateSelection(
      TextSelection(
          baseOffset: match.offset, extentOffset: match.offset + match.length),
      ChangeSource.local,
    );
  }

  void nextSearchMatch() {
    if (searchMatches.isEmpty) return;
    setState(() {
      searchMatchIndex = (searchMatchIndex + 1) % searchMatches.length;
    });
    _jumpToSearchMatch(searchMatchIndex);
  }

  void previousSearchMatch() {
    if (searchMatches.isEmpty) return;
    setState(() {
      searchMatchIndex =
          (searchMatchIndex - 1 + searchMatches.length) % searchMatches.length;
    });
    _jumpToSearchMatch(searchMatchIndex);
  }

  void clearSearchHighlights() {
    if (searchMatches.isNotEmpty) {
      final wasUnsaved = hasUnsavedChanges;
      detachDocListener();
      final clearBg = Attribute.clone(Attribute.background, null);
      final clearColor = Attribute.clone(Attribute.color, null);
      for (final m in searchMatches) {
        controller.formatText(m.offset, m.length, clearBg);
        controller.formatText(m.offset, m.length, clearColor);
      }
      attachDocListener();
      setState(() {
        hasUnsavedChanges = wasUnsaved;
        searchMatches = [];
        showSearchNavigator = false;
      });
    } else {
      setState(() {
        showSearchNavigator = false;
      });
    }
  }

  Future<bool> _onSave(NotesProvider notesProvider) async {
    _isFinalizingEdits = true;
    try {
      final pendingSave = _pendingRecoveryDraftSave;
      if (pendingSave != null) await pendingSave;

      while (true) {
        final revision = _editRevision;
        clearSearchHighlights();
        final json = jsonEncode(controller.document.toDelta().toJson());
        final title = textEditingController.text;
        await NotePageRepository.saveNoteContent(note.id, json, title);

        note
          ..displayText = json
          ..title = title
          ..lastModified = DateTime.now();
        await notesProvider.update(note.id);
        if (revision == _editRevision) {
          if (mounted) setState(() => hasUnsavedChanges = false);
          break;
        }
      }
      AutoBackupService.checkAndRun();
      return true;
    } catch (e) {
      if (mounted) {
        setState(() => hasUnsavedChanges = true);
        AppErrors.showError('Failed to save note. Please try again.');
      }
      writeLine('Update failed, error: $e');
      return false;
    } finally {
      _isFinalizingEdits = false;
    }
  }

  void _insertTimeShortcut(DocChange event) {
    if (timeShortcut.isEmpty) return;

    final operations = event.change.operations;
    if (operations.isEmpty || !operations.last.isInsert) return;

    final data = operations.last.data;
    if (data is! String) return;

    final baseOffset = controller.selection.baseOffset;
    if (baseOffset < timeShortcut.length) return;

    final plainText = controller.document.toPlainText();
    final start = baseOffset - timeShortcut.length;
    if (start < 0 || start + timeShortcut.length > plainText.length) return;

    final typedSegment =
        plainText.substring(start, start + timeShortcut.length);
    if (typedSegment != timeShortcut) return;

    final hour = DateTime.now().hour.toString().padLeft(2, '0');
    final minute = DateTime.now().minute.toString().padLeft(2, '0');
    final replacementText = "$hour.$minute ";

    controller.replaceText(
      start,
      timeShortcut.length,
      replacementText,
      TextSelection.collapsed(offset: start + replacementText.length),
    );

    controller.formatText(
      start,
      replacementText.length,
      Attribute.bold,
    );

    controller.formatSelection(Attribute.clone(Attribute.bold, null));
  }

  void _insertEditorShortcut(DocChange event) {
    final operations = event.change.operations;
    if (operations.isEmpty || !operations.last.isInsert) return;
    if (operations.last.data is! String) return;

    final baseOffset = controller.selection.baseOffset;
    final plainText = controller.document.toPlainText();
    // Prefer the longest trigger when one shortcut is the suffix of another.
    final shortcuts = [...editorShortcuts]
      ..sort((a, b) => b.trigger.length.compareTo(a.trigger.length));
    for (final shortcut in shortcuts) {
      if (baseOffset < shortcut.trigger.length) continue;
      final start = baseOffset - shortcut.trigger.length;
      if (start + shortcut.trigger.length > plainText.length ||
          plainText.substring(start, start + shortcut.trigger.length) !=
              shortcut.trigger) {
        continue;
      }

      _isExpandingShortcut = true;
      try {
        controller.replaceText(
          start,
          shortcut.trigger.length,
          shortcut.replacement,
          TextSelection.collapsed(offset: start + shortcut.replacement.length),
        );
        if (shortcut.bold) {
          controller.formatText(
              start, shortcut.replacement.length, Attribute.bold);
          controller.formatSelection(Attribute.clone(Attribute.bold, null));
        }
      } finally {
        _isExpandingShortcut = false;
      }
      return;
    }
  }

  void onTextChanged(DocChange event) {
    writeLine('Text changed: $event');
    setState(() {
      _editRevision++;
      hasUnsavedChanges = true;
    });

    if (!_isExpandingShortcut) {
      _insertTimeShortcut(event);
      _insertEditorShortcut(event);
    }
  }

// TODO move this to edit page?
  void setCaretToEnd() {
    final pos =
        controller.document.length > 0 ? controller.document.length - 1 : 0;
    controller.updateSelection(
      TextSelection.collapsed(offset: pos),
      ChangeSource.local,
    );
  }

  Future<bool> _showSaveDialog(NotesProvider notesProvider) async {
    if (!hasUnsavedChanges) return true;

    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (context) => const YesOrNoDialog(
        title: "Save changes?",
        dangerBtnText: "ignore",
        successBtnText: "Save",
      ),
    );
    if (shouldSave == true) return _onSave(notesProvider);
    if (shouldSave != false) return false;

    _isFinalizingEdits = true;
    try {
      final pendingSave = _pendingRecoveryDraftSave;
      if (pendingSave != null) await pendingSave;
      await NotePageRepository.discardRecoveryDraft(note.id);
      note = await NotePageRepository.getNoteById(note.id);
      return true;
    } catch (e) {
      AppErrors.showError('Could not discard the recovery draft.');
      writeLine('Recovery draft discard failed: $e');
      return false;
    } finally {
      _isFinalizingEdits = false;
    }
  }

  Future<void> _handleBackNavigation(NotesProvider notesProvider) async {
    if (!await _showSaveDialog(notesProvider) || !mounted) return;
    await navigateToPreviousPage(context, notesProvider);
    await SettingsRepository(Db.instance).insertOrUpdate(
      StringSettings.activeNoteIdKey,
      () => StringSettings(StringSettings.activeNoteIdKey, '').toMap(),
    );
    if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _shareNote() async {
    final plainText = controller.document.toPlainText().trim();
    final title = textEditingController.text.trim();
    final shareTitle = title.isEmpty ? 'Notel note' : title;
    final body = StringBuffer()
      ..writeln(shareTitle)
      ..writeln(DateFormat('d MMMM yyyy').format(note.date.toDateTime()));

    if (plainText.isNotEmpty) {
      body.writeln();
      body.writeln(plainText);
    }

    await Share.share(
      body.toString().trim(),
      subject: shareTitle,
    );
  }

  Future<void> _showAttachments() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => NoteAttachmentsSheet(document: controller.document),
    );
  }

  void _showTimer(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const TimerSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<NotesProvider>(builder: (context, provider, child) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          await _handleBackNavigation(provider);
        },
        child: Scaffold(
            body: Column(
          children: [
            actions(context, provider),
            if (showSearchNavigator && searchMatches.isNotEmpty)
              searchNavigatorBanner(),
            Expanded(
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  // Title scrolls away with the note body and follows the action row.
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Opacity(
                        opacity: 0.9,
                        child: TextField(
                          key: const ValueKey('note-title'),
                          controller: textEditingController,
                          onChanged: (_) => setState(() {
                            _editRevision++;
                            hasUnsavedChanges = true;
                          }),
                          maxLines: 1,
                          minLines: 1,
                          textAlign: TextAlign.center,
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) {
                            _focusNode.canRequestFocus = true;
                            _focusNode.requestFocus();
                          },
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.fromLTRB(0, 0, 0, 8),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Note body; CustomScrollView owns all scrolling
                  SliverToBoxAdapter(
                    child: QuillEditor(
                      focusNode: _focusNode,
                      scrollController: _scrollController,
                      configurations: QuillEditorConfigurations(
                        autoFocus: shouldAutoFocus,
                        controller: controller,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                        customStyles: _editorStyles(context),
                        expands: false,
                        scrollable: false,
                        elementOptions: QuillEditorElementOptions(
                          unorderedList: QuillEditorUnOrderedListElementOptions(
                            customWidget: SizedBox(
                              width: _listItemSize * 1.2,
                              height: _listItemSize * 1.2,
                              child: Center(
                                child: Text(
                                  '•',
                                  style: TextStyle(
                                    fontSize: _listItemSize,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        embedBuilders: const [
                          SectionDividerEmbedBuilder(),
                          ExerciseEmbedBuilder(),
                          ImageEmbedBuilder(),
                        ],
                        contextMenuBuilder: (context, rawEditorState) {
                          final selection = controller.selection;
                          final hasSelection =
                              selection.isValid && !selection.isCollapsed;
                          final items = <ContextMenuButtonItem>[
                            ...rawEditorState.contextMenuButtonItems,
                          ];
                          if (hasSelection) {}
                          return AdaptiveTextSelectionToolbar.buttonItems(
                            buttonItems: items,
                            anchors: rawEditorState.contextMenuAnchors,
                          );
                        },
                        onTapDown: (details, getPositionForOffset) {
                          _focusNode.canRequestFocus = true;
                          return false;
                        },
                        onTapUp: (details, getPositionForOffset) {
                          _focusNode.canRequestFocus = true;
                          return false;
                        },
                      ),
                    ),
                  ),
                  // Bottom tap area to create newline / focus like Google Keep
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: handleBottomTap,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 120),
                        color: Colors.transparent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: NoteTextToolbar(
                controller: controller,
                noteId: note.id,
                shortcuts: editorShortcuts,
              ),
            ),
          ],
        )),
      );
    });
  }

  DefaultStyles _editorStyles(BuildContext context) {
    final defaults = DefaultStyles.getInstance(context);
    final paragraph = defaults.paragraph!;
    final lists = defaults.lists!;
    final theme = Theme.of(context);
    final paragraphStyle =
        (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontSize: _editorFontSize,
      height: paragraph.style.height,
      decoration: paragraph.style.decoration,
      color: theme.colorScheme.onSurface,
    );
    return defaults.merge(
      DefaultStyles(
        paragraph: DefaultTextBlockStyle(
          paragraphStyle,
          VerticalSpacing(_editorRowSpacing, _editorRowSpacing),
          paragraph.lineSpacing,
          paragraph.decoration,
        ),
        lists: DefaultListBlockStyle(
          paragraphStyle,
          VerticalSpacing(_editorRowSpacing, _editorRowSpacing),
          lists.lineSpacing,
          lists.decoration,
          lists.checkboxUIBuilder,
        ),
      ),
    );
  }

  // Spacing before the button row moves the buttons and title below together.
  static const double _backSaveDownShift = 18;

  static final _backSaveIconStyle = IconButton.styleFrom(
    tapTargetSize: MaterialTapTargetSize.padded,
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    minimumSize: const Size(56, 48),
  );

  /// Date above title when the note is visible on home with dates enabled;
  /// otherwise it lives in the ⋮ details menu (less distracting).
  bool _showDateAboveTitle(NotesProvider notesProvider) {
    if (note.hidden) return false;
    final category = note.categoryId == null
        ? null
        : notesProvider.categories
            .where((c) => c.id == note.categoryId)
            .firstOrNull;
    return category?.showNoteDate ?? true;
  }

  Widget actions(BuildContext context, NotesProvider notesProvider) {
    final showDateAboveTitle = _showDateAboveTitle(notesProvider);
    return SafeArea(
      bottom: false,
      top: true,
      child: Padding(
        padding: const EdgeInsets.only(right: 5, left: 5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ⋮ stays tight at the top.
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              ListenableBuilder(
                listenable: TimerService.instance,
                builder: (context, _) {
                  final timer = TimerService.instance;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (timer.running || timer.finished)
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: Text(
                            timer.formattedTime,
                            style: TextStyle(
                              fontSize: 14,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                              color: timer.finished
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip: 'Timer',
                        style: IconButton.styleFrom(
                          tapTargetSize: MaterialTapTargetSize.padded,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(8),
                          minimumSize: const Size(48, 40),
                        ),
                        icon: Icon(
                          Icons.timer_outlined,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant
                              .withValues(alpha: 0.8),
                          size: 22,
                        ),
                        onPressed: () => _showTimer(context),
                      ),
                    ],
                  );
                },
              ),
              IconButton(
                tooltip: 'Attachments',
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.padded,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(48, 40),
                ),
                icon: Icon(
                  Icons.link,
                  size: 22,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant
                      .withValues(alpha: 0.8),
                ),
                onPressed: _showAttachments,
              ),
              PopupMenuButton<int>(
                  offset: Offset.fromDirection(3, 10),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.padded,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(8),
                    minimumSize: const Size(48, 40),
                  ),
                  icon: const Icon(Icons.more_horiz),
                  onSelected: (selected) async {
                    switch (selected) {
                      case 1:
                        await _shareNote();
                        break;
                      case 2:
                        await _selectCategory(notesProvider);
                        break;
                      case 3:
                        final shouldCancel = await showDialog<bool>(
                            context: context,
                            builder: (context) => const YesOrNoDialog(
                                title: "Delete Note?",
                                dangerBtnText: "Delete",
                                successBtnText: "Cancel"));

                        if (shouldCancel == null || shouldCancel) {
                          return;
                        }

                        await notesProvider.remove(note.id);
                        note.displayText = "";
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        break;
                      case 4:
                        if (note.categoryId == null) break;
                        await NotePageRepository.setHiddenFromHome(
                            note.id, !note.hidden);
                        setState(() => note.hidden = !note.hidden);
                        break;
                      case 5:
                        await updateDate(notesProvider);
                        break;
                      case 6:
                        final next = !_keepScreenOn;
                        setState(() => _keepScreenOn = next);
                        if (next) {
                          await WakelockPlus.enable();
                        } else {
                          await WakelockPlus.disable();
                        }
                        break;
                      default:
                    }
                  },
                  iconColor:
                      Theme.of(context).colorScheme.secondary.withOpacity(0.7),
                  itemBuilder: (context) => [
                        if (note.lastModified != null)
                          PopupMenuItem<int>(
                            enabled: false,
                            height: 28,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              'Edited ${DateFormat('d MMM, HH:mm').format(note.lastModified!)}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.color
                                        ?.withOpacity(_lastEditedOpacity),
                                  ),
                            ),
                          ),
                        if (!showDateAboveTitle)
                          PopupMenuItem<int>(
                            value: 5,
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              'Created ${DateFormat('d MMMM yyyy').format(note.date.toDateTime())}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        const PopupMenuItem<int>(
                          value: 1,
                          child: Row(
                            children: [
                              Icon(Icons.share),
                              SizedBox(width: 12),
                              Text("share")
                            ],
                          ),
                        ),
                        const PopupMenuItem<int>(
                          value: 2,
                          child: Row(
                            children: [
                              Icon(Icons.folder_outlined),
                              SizedBox(width: 12),
                              Text("category")
                            ],
                          ),
                        ),
                        if (note.categoryId != null)
                          PopupMenuItem<int>(
                            value: 4,
                            child: Row(
                              children: [
                                Icon(note.hidden
                                    ? Icons.visibility
                                    : Icons.visibility_off),
                                const SizedBox(width: 12),
                                Text(note.hidden
                                    ? 'unhide from home'
                                    : 'hide from home'),
                              ],
                            ),
                          ),
                        const PopupMenuItem<int>(
                          value: 3,
                          child: Row(
                            children: [
                              Icon(Icons.delete),
                              SizedBox(width: 12),
                              Text("delete")
                            ],
                          ),
                        ),
                        PopupMenuItem<int>(
                          value: 6,
                          child: Row(
                            children: [
                              Icon(_keepScreenOn
                                  ? Icons.screen_lock_portrait
                                  : Icons.stay_current_portrait),
                              const SizedBox(width: 12),
                              Text(_keepScreenOn
                                  ? 'allow sleep'
                                  : 'keep screen on'),
                            ],
                          ),
                        ),
                      ])
            ]),
            // Moves the buttons and title below together.
            const SizedBox(height: _backSaveDownShift),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                    iconSize: 30,
                    style: _backSaveIconStyle,
                    onPressed: () async => _handleBackNavigation(notesProvider),
                    icon: const Icon(Icons.arrow_back)),
                if (showDateAboveTitle)
                  TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                      ),
                      onPressed: () async => await updateDate(notesProvider),
                      child: Text(
                        DateFormat('d MMMM yyyy')
                            .format(note.date.toDateTime()),
                      ))
                else
                  const SizedBox(width: 48),
                saveButton(notesProvider),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future updateDate(NotesProvider notesProvider) async {
    final today = DateTime.now();
    final newDate = await showDatePicker(
        initialDate: note.date.toDateTime(),
        currentDate: note.date.toDateTime(),
        context: context,
        firstDate: DateTime(today.year - 1, 1, 1),
        lastDate: today);
    if (newDate != null) {
      await NotePageRepository.updateNoteDate(note.id, newDate);
      setState(() {
        note.date = DateOnly.fromDateTime(newDate);
      });
      notesProvider.update(note.id);
    }
  }

  Future<void> _selectCategory(NotesProvider notesProvider) async {
    if (!mounted) return;
    await showNoteCategoryPicker(
      context: context,
      noteId: note.id,
      currentCategoryId: note.categoryId,
      notesProvider: notesProvider,
      onCategoryChanged: (id) => setState(() => note.categoryId = id),
    );
  }

  Widget saveButton(notesProvider) {
    return IconButton(
        iconSize: 30,
        style: _backSaveIconStyle,
        onPressed: () async => _onSave(notesProvider),
        icon: Icon(
          Icons.save,
          color: hasUnsavedChanges
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context)
                  .colorScheme
                  .onSurfaceVariant
                  .withValues(alpha: 0.4),
        ));
  }

  Widget searchNavigatorBanner() {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Icon(Icons.search,
              size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${searchMatchIndex + 1}/${searchMatches.length} for "$searchTermsSummary"',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_up, size: 20),
            tooltip: 'Previous match',
            visualDensity: VisualDensity.compact,
            onPressed: previousSearchMatch,
          ),
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_down, size: 20),
            tooltip: 'Next match',
            visualDensity: VisualDensity.compact,
            onPressed: nextSearchMatch,
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            tooltip: 'Close search highlights',
            visualDensity: VisualDensity.compact,
            onPressed: clearSearchHighlights,
          ),
        ],
      ),
    );
  }
}
