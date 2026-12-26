import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:notel/home_page/home_page_repository.dart';
import 'package:notel/infrastructure/auto_backup_service.dart';
import 'package:notel/infrastructure/date_only.dart';
import 'package:notel/infrastructure/db.dart';
import 'package:notel/infrastructure/editor_shortcut.dart';
import 'package:notel/infrastructure/settings_repository.dart';
import 'package:notel/notes_provider.dart';
import 'package:notel/utils/simple_encryptor.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import 'user_guide_page.dart';
import 'settings_page_repository.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    this.appTheme = AppTheme.dark,
    this.onAppThemeChanged,
    this.themeMode,
    this.onThemeModeChanged,
  });

  final AppTheme appTheme;
  final ValueChanged<AppTheme>? onAppThemeChanged;
  final ThemeMode? themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  AppTheme get currentTheme {
    if (themeMode != null) {
      return themeMode == ThemeMode.light ? AppTheme.light : AppTheme.dark;
    }
    return appTheme;
  }

  @override
  State<StatefulWidget> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  var _hideNoteSettings = BoolSettings(BoolSettings.hideNoteTextKey, false);
  var _showLastModifiedSettings =
      BoolSettings(BoolSettings.showLastModifiedKey, true);
  var _shortMonthOnHomeSettings =
      BoolSettings(BoolSettings.shortMonthOnHomeKey, false);
  var _autoEditExistingNotesSettings =
      BoolSettings(BoolSettings.autoEditExistingNotesKey, false);
  var _restoreActiveNoteSettings =
      BoolSettings(BoolSettings.restoreActiveNoteKey, true);
  double _previewFontSize = 14;
  double _previewTitleFontSize = 17;
  double _lastEditedOpacity = .85;
  double _editorFontSize = 16;
  double _editorRowSpacing = 1;
  double _listItemSize = 18;
  bool _autoBackupEnabled = false;
  String _autoBackupDirectory = "";
  String _autoBackupPassword = "";
  String? _autoBackupLastDate;
  String _timeShortcut = "..";
  List<EditorShortcut> _editorShortcuts = [];
  String _message = "";

  final SettingsRepository _settingsRepository =
      SettingsRepository(Db.instance);

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final hideSettings = await _settingsRepository.getOrNull(
      BoolSettings.hideNoteTextKey,
      BoolSettings.fromMap,
    );
    final autoEnabled = await _settingsRepository.getOrNull(
      BoolSettings.autoBackupEnabledKey,
      BoolSettings.fromMap,
    );
    final showModified = await _settingsRepository.getOrNull(
      BoolSettings.showLastModifiedKey,
      BoolSettings.fromMap,
    );
    final autoEdit = await _settingsRepository.getOrNull(
      BoolSettings.autoEditExistingNotesKey,
      BoolSettings.fromMap,
    );
    final restoreActiveNote = await _settingsRepository.getOrNull(
      BoolSettings.restoreActiveNoteKey,
      BoolSettings.fromMap,
    );
    final shortMonth = await _settingsRepository.getOrNull(
      BoolSettings.shortMonthOnHomeKey,
      BoolSettings.fromMap,
    );
    final previewSize = await _settingsRepository.getOrNull(
        StringSettings.previewFontSizeKey, StringSettings.fromMap);
    final titleSize = await _settingsRepository.getOrNull(
        StringSettings.previewTitleFontSizeKey, StringSettings.fromMap);
    final lastEditedOpacity = await _settingsRepository.getOrNull(
      StringSettings.lastEditedOpacityKey,
      StringSettings.fromMap,
    );
    final listItemSize = await _settingsRepository.getOrNull(
      StringSettings.listItemSizeKey,
      StringSettings.fromMap,
    );
    final autoDir = await _settingsRepository.getOrNull(
      StringSettings.autoBackupDirectoryKey,
      StringSettings.fromMap,
    );
    final autoPass = await _settingsRepository.getOrNull(
      StringSettings.autoBackupPasswordKey,
      StringSettings.fromMap,
    );
    final autoDate = await _settingsRepository.getOrNull(
      StringSettings.autoBackupLastDateKey,
      StringSettings.fromMap,
    );
    final timeShortcut = await _settingsRepository.getOrNull(
      StringSettings.timeShortcutKey,
      StringSettings.fromMap,
    );
    final editorShortcuts = await _settingsRepository.getOrNull(
      StringSettings.editorShortcutsKey,
      StringSettings.fromMap,
    );
    final editorFontSize = await _settingsRepository.getOrNull(
      StringSettings.editorFontSizeKey,
      StringSettings.fromMap,
    );
    final editorRowSpacing = await _settingsRepository.getOrNull(
      StringSettings.editorRowSpacingKey,
      StringSettings.fromMap,
    );

    if (!mounted) return;
    setState(() {
      if (hideSettings != null) _hideNoteSettings = hideSettings;
      if (showModified != null) _showLastModifiedSettings = showModified;
      if (shortMonth != null) _shortMonthOnHomeSettings = shortMonth;
      if (autoEdit != null) _autoEditExistingNotesSettings = autoEdit;
      if (restoreActiveNote != null) {
        _restoreActiveNoteSettings = restoreActiveNote;
      }
      _previewFontSize = double.tryParse(previewSize?.value ?? '') ?? 14;
      _previewTitleFontSize = double.tryParse(titleSize?.value ?? '') ?? 17;
      _lastEditedOpacity =
          (double.tryParse(lastEditedOpacity?.value ?? '') ?? .85)
              .clamp(0.0, 1.0)
              .toDouble();
      _listItemSize = double.tryParse(listItemSize?.value ?? '') ?? 18;
      _autoBackupEnabled = autoEnabled?.value ?? false;
      _autoBackupDirectory = autoDir?.value ?? "";
      _autoBackupPassword = autoPass?.value ?? "";
      _autoBackupLastDate = autoDate?.value;
      _timeShortcut = timeShortcut?.value ?? "..";
      _editorShortcuts =
          EditorShortcut.decodeList(editorShortcuts?.value ?? '');
      _editorFontSize =
          (double.tryParse(editorFontSize?.value ?? '') ?? 16).clamp(12, 30);
      _editorRowSpacing =
          (double.tryParse(editorRowSpacing?.value ?? '') ?? 1).clamp(0, 12);
    });
  }

  Widget _sectionLabel(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
      child: Text(title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final autoBackupSubtitle = _autoBackupEnabled
        ? (_autoBackupLastDate != null
            ? 'On · last ${_formatLastBackupDate(_autoBackupLastDate!)}'
            : 'On · every 7 days')
        : 'Off';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Help',
            icon: const Icon(Icons.help_outline),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const UserGuidePage(),
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          if (_message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _message,
                    style: TextStyle(
                        color:
                            Theme.of(context).colorScheme.onPrimaryContainer),
                  ),
                ),
              ),
            ),

          _sectionLabel('Home screen'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.visibility_off),
                  title: const Text('Hide Note Text Preview'),
                  subtitle: const Text('Only show titles and dates'),
                  value: _hideNoteSettings.value,
                  onChanged: toggleHideNoteText,
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.update),
                  title: const Text('Show Last Edited'),
                  subtitle: const Text('When each note was last changed'),
                  value: _showLastModifiedSettings.value,
                  onChanged: toggleShowLastModified,
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.calendar_view_month),
                  title: const Text('Short Month'),
                  subtitle: Text(_shortMonthOnHomeSettings.value
                      ? 'Nov instead of November'
                      : 'Full month name (e.g. November)'),
                  value: _shortMonthOnHomeSettings.value,
                  onChanged: toggleShortMonthOnHome,
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.history),
                  title: const Text('Auto-Open Last Note'),
                  subtitle:
                      const Text('Open the most recently opened note on launch'),
                  value: _restoreActiveNoteSettings.value,
                  onChanged: toggleRestoreActiveNote,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _sectionLabel('Editor'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.edit_note),
                  title: const Text('Auto-Edit Existing Notes'),
                  subtitle: const Text('Start editing as soon as a note opens'),
                  value: _autoEditExistingNotesSettings.value,
                  onChanged: toggleAutoEditExistingNotes,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.access_time),
                  title: const Text('Insert Current Time'),
                  subtitle: Text(_timeShortcut.isEmpty
                      ? 'Disabled (tap to configure)'
                      : 'Type "$_timeShortcut" to insert timestamp'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _timeShortcut.isEmpty ? 'Off' : _timeShortcut,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context)
                                .colorScheme
                                .onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.edit_outlined, size: 18),
                    ],
                  ),
                  onTap: _editTimeShortcut,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.short_text),
                  title: const Text('Custom Shortcuts'),
                  subtitle: Text(_editorShortcuts.isEmpty
                      ? 'Add text expansions such as .ss → start'
                      : '${_editorShortcuts.length} shortcut${_editorShortcuts.length == 1 ? '' : 's'} configured'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _editEditorShortcuts,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Backup stays collapsed so Home/Editor stay one glance away
          _sectionLabel('Backup'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ExpansionTile(
                  leading: const Icon(Icons.upload_file),
                  title: const Text('Export & Import'),
                  subtitle: const Text('Manual encrypted backup'),
                  childrenPadding: EdgeInsets.zero,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.upload_file),
                      title: const Text('Export Notes & Categories'),
                      subtitle: const Text('Save an encrypted .bin file'),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: exportNotes,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.text_snippet_outlined),
                      title: const Text('Export Notes as Text (Date Range)'),
                      subtitle: const Text('Share or copy plain text for AI'),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: exportNotesText,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.download),
                      title: const Text('Import Backup'),
                      subtitle: const Text('Restore from an encrypted backup'),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: importNotes,
                    ),
                  ],
                ),
                const Divider(height: 1),
                ExpansionTile(
                  leading: const Icon(Icons.backup),
                  title: const Text('Weekly Auto-Backup'),
                  subtitle: Text(autoBackupSubtitle),
                  childrenPadding: EdgeInsets.zero,
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.backup),
                      title: const Text('Enable Weekly Auto-Backup'),
                      subtitle: Text(_autoBackupEnabled
                          ? (_autoBackupLastDate != null
                              ? 'Last backup: ${_formatLastBackupDate(_autoBackupLastDate!)}'
                              : 'Ready — backs up automatically every 7 days')
                          : 'Disabled'),
                      value: _autoBackupEnabled,
                      onChanged: _toggleAutoBackup,
                    ),
                    if (_autoBackupEnabled) ...[
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.folder_open),
                        title: const Text('Backup Folder'),
                        subtitle: Text(
                          _autoBackupDirectory.isEmpty
                              ? 'No folder selected (required)'
                              : _autoBackupDirectory,
                          style: TextStyle(
                            color: _autoBackupDirectory.isEmpty
                                ? Colors.red
                                : null,
                          ),
                        ),
                        trailing: TextButton(
                          onPressed: _pickAutoBackupFolder,
                          child: Text(_autoBackupDirectory.isEmpty
                              ? 'Select'
                              : 'Change'),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.lock_outline),
                        title: const Text('Encryption Password'),
                        subtitle: Text(
                          _autoBackupPassword.isEmpty
                              ? 'No password set (required)'
                              : '•••••••• (${_autoBackupPassword.length} chars)',
                          style: TextStyle(
                            color:
                                _autoBackupPassword.isEmpty ? Colors.red : null,
                          ),
                        ),
                        trailing: TextButton(
                          onPressed: _changeAutoBackupPassword,
                          child: Text(
                              _autoBackupPassword.isEmpty ? 'Set' : 'Change'),
                        ),
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.play_arrow, size: 18),
                              label: const Text('Backup Now'),
                              onPressed: (_autoBackupDirectory.isEmpty ||
                                      _autoBackupPassword.isEmpty)
                                  ? null
                                  : _runManualAutoBackupNow,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const Divider(height: 1),
                const ExpansionTile(
                  leading: Icon(Icons.cloud_sync),
                  title: Text('Cloud sync guide'),
                  subtitle: Text('Google Drive / OneDrive / Nextcloud'),
                  childrenPadding: EdgeInsets.all(16),
                  children: [
                    Text(
                      '1. In Weekly Auto-Backup, set your password and select a folder on your device (e.g. Documents/NotelBackups).\n\n'
                      '2. To sync with Google Drive / OneDrive / Nextcloud:\n'
                      '   • On PC: Choose a folder inside your Google Drive or OneDrive sync directory.\n'
                      '   • On Android: Use the Google Drive app (or free sync apps like Autosync or Syncthing) to sync that folder.\n\n'
                      '3. Notel creates an encrypted backup (.enc) weekly. Your cloud service uploads it in the background.',
                      style: TextStyle(fontSize: 13, height: 1.4),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _sectionLabel('Text appearance'),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(
                      'Default editor text (${_editorFontSize.round()}px)'),
                  subtitle: Slider(
                    value: _editorFontSize,
                    min: 12,
                    max: 30,
                    divisions: 18,
                    onChanged: _setEditorFontSize,
                  ),
                ),
                ListTile(
                  title: Text(
                      'Space between rows (${_editorRowSpacing.round()}px)'),
                  subtitle: Slider(
                    value: _editorRowSpacing,
                    min: 0,
                    max: 12,
                    divisions: 12,
                    onChanged: _setEditorRowSpacing,
                  ),
                ),
                ListTile(
                  title: Text('Preview text (${_previewFontSize.round()}px)'),
                  subtitle: Slider(
                    value: _previewFontSize,
                    min: 12,
                    max: 22,
                    divisions: 10,
                    onChanged: _setPreviewFontSize,
                  ),
                ),
                ListTile(
                  title: Text(
                      'Preview title (${_previewTitleFontSize.round()}px)'),
                  subtitle: Slider(
                    value: _previewTitleFontSize,
                    min: 14,
                    max: 28,
                    divisions: 14,
                    onChanged: _setPreviewTitleFontSize,
                  ),
                ),
                ListTile(
                  title: Text(
                      'Last edited opacity (${(_lastEditedOpacity * 100).round()}%)'),
                  subtitle: Slider(
                    value: _lastEditedOpacity,
                    min: 0,
                    max: 1,
                    divisions: 20,
                    onChanged: _setLastEditedOpacity,
                  ),
                ),
                ListTile(
                  title: Text('List item size (${_listItemSize.round()}px)'),
                  subtitle: Slider(
                    value: _listItemSize,
                    min: 10,
                    max: 32,
                    divisions: 22,
                    onChanged: _setListItemSize,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _sectionLabel('Appearance'),
          Card(
            child: Column(
              children: [
                RadioListTile<AppTheme>(
                  secondary: const Icon(Icons.dark_mode_outlined),
                  title: const Text('Dark'),
                  subtitle: const Text('Charcoal dark appearance'),
                  value: AppTheme.dark,
                  groupValue: widget.currentTheme,
                  onChanged: _selectAppTheme,
                ),
                const Divider(height: 1),
                RadioListTile<AppTheme>(
                  secondary: const Icon(Icons.brightness_2),
                  title: const Text('Pure Black'),
                  subtitle: const Text('Pitch black for OLED screens'),
                  value: AppTheme.black,
                  groupValue: widget.currentTheme,
                  onChanged: _selectAppTheme,
                ),
                const Divider(height: 1),
                RadioListTile<AppTheme>(
                  secondary: const Icon(Icons.light_mode_outlined),
                  title: const Text('Light'),
                  subtitle: const Text('Bright appearance'),
                  value: AppTheme.light,
                  groupValue: widget.currentTheme,
                  onChanged: _selectAppTheme,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // User guide link at the bottom
          Card(
            child: ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Användarguide'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const UserGuidePage(),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Future<void> _editTimeShortcut() async {
    final textController = TextEditingController(text: _timeShortcut);
    final result = await showDialog<String?>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Insert Time Shortcut'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter the characters typed in the note editor to instantly insert the current timestamp (e.g. 14.30).\n\nLeave blank to disable.',
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: textController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Shortcut sequence',
                  hintText: 'e.g. .. or // or ::',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogCtx, textController.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result != null) {
      await _settingsRepository.insertOrUpdate(
        StringSettings.timeShortcutKey,
        () => StringSettings(StringSettings.timeShortcutKey, result).toMap(),
      );
      setState(() => _timeShortcut = result);
    }
  }

  Future<void> _editEditorShortcuts() async {
    final shortcuts = [..._editorShortcuts];

    Future<void> persistShortcuts(List<EditorShortcut> updated) async {
      await _settingsRepository.insertOrUpdate(
        StringSettings.editorShortcutsKey,
        () => StringSettings(
          StringSettings.editorShortcutsKey,
          EditorShortcut.encodeList(updated),
        ).toMap(),
      );
      if (mounted) setState(() => _editorShortcuts = [...updated]);
    }

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Custom Shortcuts'),
          content: SizedBox(
            width: 420,
            child: shortcuts.isEmpty
                ? const Text(
                    'Add shortcuts like .ss → start. You can make each expansion bold.')
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: shortcuts.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final shortcut = shortcuts[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                            '${shortcut.trigger}  →  ${shortcut.replacement}'),
                        subtitle: shortcut.bold ? const Text('Bold') : null,
                        trailing: IconButton(
                          tooltip: 'Delete shortcut',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            setDialogState(() => shortcuts.removeAt(index));
                            await persistShortcuts(shortcuts);
                          },
                        ),
                        onTap: () async {
                          final edited = await _editSingleEditorShortcut(
                            initial: shortcut,
                          );
                          if (edited != null) {
                            setDialogState(() => shortcuts[index] = edited);
                            await persistShortcuts(shortcuts);
                          }
                        },
                      );
                    },
                  ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                final shortcut = await _editSingleEditorShortcut();
                if (shortcut != null) {
                  setDialogState(() => shortcuts.add(shortcut));
                  await persistShortcuts(shortcuts);
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  Future<EditorShortcut?> _editSingleEditorShortcut({
    EditorShortcut? initial,
  }) async {
    final triggerController =
        TextEditingController(text: initial?.trigger ?? '');
    final replacementController =
        TextEditingController(text: initial?.replacement ?? '');
    var bold = initial?.bold ?? false;
    return showDialog<EditorShortcut>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(initial == null ? 'Add Shortcut' : 'Edit Shortcut'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'The replacement is inserted immediately after you type the shortcut.',
                  style: TextStyle(fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: triggerController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Shortcut',
                    hintText: 'e.g. .ss',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: replacementController,
                  decoration: const InputDecoration(
                    labelText: 'Replacement text',
                    hintText: 'e.g. start',
                    border: OutlineInputBorder(),
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bold replacement'),
                  value: bold,
                  onChanged: (value) =>
                      setDialogState(() => bold = value ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final trigger = triggerController.text.trim();
                final replacement = replacementController.text;
                if (trigger.isEmpty || replacement.isEmpty) return;
                Navigator.pop(
                  dialogCtx,
                  EditorShortcut(
                    trigger: trigger,
                    replacement: replacement,
                    bold: bold,
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatLastBackupDate(String isoString) {
    try {
      final date = DateTime.parse(isoString);
      return DateFormat('d MMM yyyy, HH:mm').format(date);
    } catch (_) {
      return isoString;
    }
  }

  Future<void> _toggleAutoBackup(bool enabled) async {
    setState(() => _autoBackupEnabled = enabled);
    await _settingsRepository.insertOrUpdate(
      BoolSettings.autoBackupEnabledKey,
      BoolSettings(BoolSettings.autoBackupEnabledKey, enabled).toMap,
    );

    if (enabled) {
      if (_autoBackupDirectory.isEmpty) {
        await _pickAutoBackupFolder();
      }
      if (_autoBackupPassword.isEmpty && mounted) {
        await _changeAutoBackupPassword();
      }
    }
  }

  Future<void> _pickAutoBackupFolder() async {
    final selectedDir = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select Auto-Backup Folder',
    );
    if (selectedDir != null && selectedDir.trim().isNotEmpty) {
      setState(() => _autoBackupDirectory = selectedDir.trim());
      await _settingsRepository.insertOrUpdate(
        StringSettings.autoBackupDirectoryKey,
        StringSettings(
                StringSettings.autoBackupDirectoryKey, selectedDir.trim())
            .toMap,
      );
      setState(() => _message = 'Backup folder set');
    }
  }

  Future<void> _changeAutoBackupPassword() async {
    final newPass = await _promptForEncryptionKey(
      title: 'Set Auto-Backup Password',
      hint: 'Password for encrypted backups',
    );
    if (newPass != null && newPass.isNotEmpty) {
      setState(() => _autoBackupPassword = newPass);
      await _settingsRepository.insertOrUpdate(
        StringSettings.autoBackupPasswordKey,
        StringSettings(StringSettings.autoBackupPasswordKey, newPass).toMap,
      );
      setState(() => _message = 'Auto-backup password saved');
    }
  }

  Future<void> _runManualAutoBackupNow() async {
    setState(() => _message = 'Running backup...');
    final file =
        await AutoBackupService.performAutoBackup(repo: _settingsRepository);
    if (!mounted) return;
    if (file != null) {
      final now = DateTime.now().toIso8601String();
      setState(() {
        _autoBackupLastDate = now;
        _message =
            'Backup created: ${file.path.split(Platform.pathSeparator).last}';
      });
    } else {
      setState(() =>
          _message = 'Failed to create backup. Check folder and password.');
    }
  }

  Future<String?> _promptForEncryptionKey({
    String title = "Backup password",
    String hint = "Enter password",
  }) async {
    final controller = TextEditingController();
    return await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text("Cancel"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  Future<void> toggleHideNoteText(bool newSettings) async {
    setState(() => _hideNoteSettings.value = newSettings);
    await _settingsRepository.insertOrUpdate(
        _hideNoteSettings.id, _hideNoteSettings.toMap);
  }

  void _selectAppTheme(AppTheme? theme) {
    if (theme != null) {
      widget.onAppThemeChanged?.call(theme);
      if (theme == AppTheme.light) {
        widget.onThemeModeChanged?.call(ThemeMode.light);
      } else {
        widget.onThemeModeChanged?.call(ThemeMode.dark);
      }
    }
  }

  Future<void> toggleShowLastModified(bool value) async {
    setState(() => _showLastModifiedSettings.value = value);
    await _settingsRepository.insertOrUpdate(
      _showLastModifiedSettings.id,
      _showLastModifiedSettings.toMap,
    );
  }

  Future<void> toggleShortMonthOnHome(bool value) async {
    setState(() => _shortMonthOnHomeSettings.value = value);
    await _settingsRepository.insertOrUpdate(
      _shortMonthOnHomeSettings.id,
      _shortMonthOnHomeSettings.toMap,
    );
  }

  Future<void> toggleAutoEditExistingNotes(bool value) async {
    setState(() => _autoEditExistingNotesSettings.value = value);
    await _settingsRepository.insertOrUpdate(
      _autoEditExistingNotesSettings.id,
      _autoEditExistingNotesSettings.toMap,
    );
  }

  Future<void> toggleRestoreActiveNote(bool value) async {
    setState(() => _restoreActiveNoteSettings.value = value);
    await _settingsRepository.insertOrUpdate(
      _restoreActiveNoteSettings.id,
      _restoreActiveNoteSettings.toMap,
    );
  }

  Future<void> _setPreviewFontSize(double value) async {
    setState(() => _previewFontSize = value);
    await _settingsRepository.insertOrUpdate(
        StringSettings.previewFontSizeKey,
        () =>
            StringSettings(StringSettings.previewFontSizeKey, value.toString())
                .toMap());
  }

  Future<void> _setEditorFontSize(double value) async {
    setState(() => _editorFontSize = value);
    await _settingsRepository.insertOrUpdate(
      StringSettings.editorFontSizeKey,
      () => StringSettings(
        StringSettings.editorFontSizeKey,
        value.toString(),
      ).toMap(),
    );
  }

  Future<void> _setEditorRowSpacing(double value) async {
    setState(() => _editorRowSpacing = value);
    await _settingsRepository.insertOrUpdate(
      StringSettings.editorRowSpacingKey,
      () => StringSettings(
        StringSettings.editorRowSpacingKey,
        value.toString(),
      ).toMap(),
    );
  }

  Future<void> _setPreviewTitleFontSize(double value) async {
    setState(() => _previewTitleFontSize = value);
    await _settingsRepository.insertOrUpdate(
        StringSettings.previewTitleFontSizeKey,
        () => StringSettings(
                StringSettings.previewTitleFontSizeKey, value.toString())
            .toMap());
  }

  Future<void> _setLastEditedOpacity(double value) async {
    setState(() => _lastEditedOpacity = value);
    await _settingsRepository.insertOrUpdate(
      StringSettings.lastEditedOpacityKey,
      () =>
          StringSettings(StringSettings.lastEditedOpacityKey, value.toString())
              .toMap(),
    );
  }

  Future<void> _setListItemSize(double value) async {
    setState(() => _listItemSize = value);
    await _settingsRepository.insertOrUpdate(
      StringSettings.listItemSizeKey,
      () => StringSettings(StringSettings.listItemSizeKey, value.toString())
          .toMap(),
    );
  }

  Future<void> exportNotesText() async {
    try {
      final now = DateTime.now();
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime(now.year, now.month, now.day),
        initialDateRange: DateTimeRange(
          start: now.subtract(const Duration(days: 7)),
          end: DateTime(now.year, now.month, now.day),
        ),
      );
      if (range == null || !mounted) return;

      final from = DateOnly.fromDateTime(range.start);
      final to = DateOnly.fromDateTime(range.end);
      final content = await SettingsPageRepository.exportNotesAsText(from, to);
      final fileName = 'notel_export_${from}_to_$to.txt';
      if (!mounted) return;

      final action = await showModalBottomSheet<String>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.share),
                title: const Text('Share .txt file'),
                subtitle: const Text('Best for Drive, Gemini & long exports'),
                onTap: () => Navigator.pop(sheetContext, 'share_file'),
              ),
              ListTile(
                leading: const Icon(Icons.download),
                title: const Text('Save .txt file'),
                subtitle: const Text('Save directly to device storage'),
                onTap: () => Navigator.pop(sheetContext, 'save_file'),
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Copy text'),
                subtitle: const Text('Copy all exported text to clipboard'),
                onTap: () => Navigator.pop(sheetContext, 'copy'),
              ),
            ],
          ),
        ),
      );
      if (action == null || !mounted) return;

      if (action == 'share_file') {
        final targetDir = await getTemporaryDirectory();
        await for (final entity in targetDir.list()) {
          if (entity is File &&
              entity.path.split(Platform.pathSeparator).last.startsWith('notel_export_')) {
            await entity.delete();
          }
        }
        final file = File('${targetDir.path}/$fileName');
        await file.writeAsString(content);
        final result = await Share.shareXFiles(
          [XFile(file.path, mimeType: 'text/plain')],
          subject: fileName,
        );
        if (mounted && result.status == ShareResultStatus.success) {
          setState(() => _message = 'Text export complete');
        }
      } else if (action == 'save_file') {
        final savedPath = await FilePicker.platform.saveFile(
          dialogTitle: 'Save export',
          fileName: fileName,
          bytes: utf8.encode(content),
        );
        if (mounted && savedPath != null) {
          setState(() => _message = 'Saved $fileName');
        }
      } else if (action == 'copy') {
        await Clipboard.setData(ClipboardData(text: content));
        if (mounted) {
          setState(() => _message = 'Copied export to clipboard');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'Error: ${e.toString()}');
      }
    }
  }

  Future<void> exportNotes() async {
    try {
      final encryptionKey = await _promptForEncryptionKey();
      if (encryptionKey == null || encryptionKey.isEmpty) return;

      final backupPayload = await SettingsPageRepository.createBackupPayload();
      final encrypted = await SimpleEncryptor.encodeBackupAsync(
          jsonEncode(backupPayload), encryptionKey);

      final targetDir = await getTemporaryDirectory();
      final fileName =
          'notel_backup_${DateFormat('yyyyMMdd').format(DateTime.now())}.bin';
      final filePath = '${targetDir.path}/$fileName';

      final file = File(filePath);
      await file.writeAsBytes(encrypted);

      final result = await Share.shareXFiles(
        [XFile(file.path)],
        subject: fileName,
      );

      if (result.status == ShareResultStatus.success) {
        setState(() => _message = 'Export complete');
        await _settingsRepository.insertOrUpdate(
          StringSettings.lastExportReminderKey,
          StringSettings(StringSettings.lastExportReminderKey,
                  DateTime.now().toString())
              .toMap,
        );
      } else {
        setState(() => _message = '${result.status}: ${result.raw}');
      }

      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      setState(() => _message = 'Error: ${e.toString()}');
    }
  }

  Future<void> importNotes() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles();
      if (result == null || result.files.single.path == null) return;

      final encryptionKey = await _promptForEncryptionKey();
      if (encryptionKey == null || encryptionKey.isEmpty) return;

      final file = File(result.files.single.path!);
      final fileContent = await file.readAsBytes();

      final decryptedJson =
          await SimpleEncryptor.decodeBackupAsync(fileContent, encryptionKey);
      final dynamic decoded = jsonDecode(decryptedJson);

      await SettingsPageRepository.restoreBackupPayload(decoded);

      if (mounted) {
        final provider = Provider.of<NotesProvider>(context, listen: false);
        await provider.loadCategories();
        final loadedNotes = await HomePageRepository.loadNotes(
            categoryId: provider.selectedCategory?.id);
        provider.init(loadedNotes);
      }

      setState(() => _message = 'Import complete');
    } catch (e) {
      if (e.toString().contains('integrity') ||
          e.toString().contains('padding')) {
        setState(() => _message = 'Wrong encryption key!');
      } else {
        setState(() => _message = 'Error: ${e.toString()}');
      }
    }
  }
}
