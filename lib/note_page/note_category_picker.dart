import 'package:flutter/material.dart';
import 'package:notel/home_page/category_icon_picker.dart';
import 'package:notel/infrastructure/category.dart';
import 'package:notel/infrastructure/category_icons.dart';
import 'package:notel/note_page/note_page_repository.dart';
import 'package:notel/notes_provider.dart';

/// Shows the category picker dialog for a note.
/// Calls [onCategoryChanged] with the new categoryId (may be null) when the
/// user picks a category or clears it.
Future<void> showNoteCategoryPicker({
  required BuildContext context,
  required int noteId,
  required int? currentCategoryId,
  required NotesProvider notesProvider,
  required void Function(int? categoryId) onCategoryChanged,
}) async {
  await notesProvider.loadCategories();
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Category'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.close),
                    title: const Text('None'),
                    trailing: currentCategoryId == null
                        ? const Icon(Icons.check, color: Colors.green)
                        : null,
                    onTap: () async {
                      await NotePageRepository.updateNoteCategory(noteId, null);
                      onCategoryChanged(null);
                      await notesProvider.update(noteId);
                      if (dialogContext.mounted) Navigator.pop(dialogContext);
                    },
                  ),
                  const Divider(),
                  if (notesProvider.categories.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(8.0),
                      child: Text('No categories created yet',
                          style: TextStyle(color: Colors.grey)),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 250),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: notesProvider.categories.length,
                        itemBuilder: (context, index) {
                          final category = notesProvider.categories[index];
                          final isSelected = currentCategoryId == category.id;
                          return ListTile(
                            minTileHeight: 60,
                            leading: Icon(
                              CategoryIcons.forKey(category.iconKey),
                              color: CategoryIcons.colorFor(category.iconColor),
                              size: 24,
                            ),
                            title: Text(category.name),
                            trailing: isSelected
                                ? const Icon(Icons.check, color: Colors.green)
                                : null,
                            onTap: () async {
                              await NotePageRepository.updateNoteCategory(
                                  noteId, category.id);
                              onCategoryChanged(category.id);
                              await notesProvider.update(noteId);
                              if (dialogContext.mounted) {
                                Navigator.pop(dialogContext);
                              }
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('New Category'),
                onPressed: () async {
                  final newCategory = await _showNewCategoryDialog(
                    context,
                    notesProvider: notesProvider,
                  );
                  if (newCategory != null) {
                    await NotePageRepository.updateNoteCategory(
                        noteId, newCategory.id);
                    onCategoryChanged(newCategory.id);
                    await notesProvider.update(noteId);
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                  }
                },
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
            ],
          );
        },
      );
    },
  );
}

Future<Category?> _showNewCategoryDialog(
  BuildContext context, {
  required NotesProvider notesProvider,
}) {
  final textController = TextEditingController();
  final formKey = GlobalKey<FormState>();
  var selectedIconKey = 'folder_outlined';
  int? selectedIconColor;

  return showDialog<Category?>(
    context: context,
    builder: (newCatCtx) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        scrollable: true,
        title: const Text('New Category'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: textController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Category name',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Icon'),
                  const SizedBox(width: 8),
                  Icon(
                    CategoryIcons.forKey(selectedIconKey),
                    color: CategoryIcons.colorFor(selectedIconColor),
                  ),
                ],
              ),
              CategoryIconPicker(
                selectedKey: selectedIconKey,
                onSelected: (key) =>
                    setDialogState(() => selectedIconKey = key),
              ),
              CategoryColorPicker(
                selectedColor: selectedIconColor,
                onSelected: (color) =>
                    setDialogState(() => selectedIconColor = color),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(newCatCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (formKey.currentState?.validate() ?? false) {
                final created = await notesProvider.createCategory(
                  textController.text.trim(),
                  iconKey: selectedIconKey,
                  iconColor: selectedIconColor,
                );
                if (newCatCtx.mounted) Navigator.pop(newCatCtx, created);
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    ),
  );
}
