import 'package:flutter/material.dart';
import 'package:notel/home_page/category_icon_picker.dart';
import 'package:notel/infrastructure/category_icons.dart';
import 'package:notel/infrastructure/db.dart';
import 'package:notel/infrastructure/note.dart';
import 'package:notel/infrastructure/note_preview.dart';
import 'package:notel/infrastructure/settings_repository.dart';
import 'package:notel/note_page/edit_page.dart';
import 'package:notel/note_page/note_page_repository.dart';
import 'package:notel/notes_provider.dart';
import 'package:provider/provider.dart';

class CategoryDrawer extends StatelessWidget {
  const CategoryDrawer({super.key});

  void _showCreateCategoryDialog(BuildContext context, NotesProvider provider) {
    final textController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var selectedIconKey = 'folder_outlined';
    int? selectedIconColor;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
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
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Category name is required';
                    }
                    return null;
                  },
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
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (formKey.currentState?.validate() ?? false) {
                  final name = textController.text.trim();
                  final category = await provider.createCategory(name,
                      iconKey: selectedIconKey, iconColor: selectedIconColor);
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                  if (context.mounted && category != null) {
                    await provider.setSelectedCategory(category);
                    if (context.mounted) {
                      Navigator.pop(context); // close drawer
                    }
                  }
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<NotesProvider>(
      builder: (context, provider, child) {
        return Drawer(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Categories',
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add),
                        tooltip: 'New category',
                        onPressed: () =>
                            _showCreateCategoryDialog(context, provider),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  minTileHeight: 64,
                  leading: const Icon(Icons.notes, size: 26),
                  title: const Text('All notes'),
                  selected: provider.selectedCategory == null,
                  onTap: () async {
                    if (context.mounted) Navigator.pop(context);
                    await provider.clearSelectedCategory();
                  },
                ),
                FutureBuilder<Note?>(
                  future: _loadRecentNote(),
                  builder: (context, snapshot) {
                    final recent = snapshot.data;
                    if (recent == null) return const SizedBox.shrink();
                    return ListTile(
                      minTileHeight: 68,
                      leading: const Icon(Icons.history, size: 26),
                      title: const Text('Recently opened'),
                      subtitle: Text(
                        recent.title?.trim().isNotEmpty == true
                            ? recent.title!.trim()
                            : extractNotePreviewText(recent.displayText)
                                .trim()
                                .split('\n')
                                .first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () async {
                        Navigator.pop(context);
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => EditPage(
                              noteId: recent.id,
                              initialNote: recent,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
                Expanded(
                  child: provider.categories.isEmpty
                      ? const Center(
                          child: Text(
                            'No categories yet',
                            style: TextStyle(color: Colors.grey),
                          ),
                        )
                      : ReorderableListView.builder(
                          itemCount: provider.categories.length,
                          buildDefaultDragHandles: false,
                          onReorder: provider.reorderCategories,
                          itemBuilder: (context, index) {
                            final category = provider.categories[index];
                            final isSelected =
                                provider.selectedCategory?.id == category.id;
                            return ReorderableDelayedDragStartListener(
                              key: ValueKey(category.id),
                              index: index,
                              child: ListTile(
                                minTileHeight: 68,
                                contentPadding:
                                    const EdgeInsets.symmetric(horizontal: 20),
                                leading: Icon(
                                  CategoryIcons.forKey(category.iconKey),
                                  color: CategoryIcons.colorFor(
                                      category.iconColor),
                                  size: 26,
                                ),
                                title: Text(category.name),
                                selected: isSelected,
                                onTap: () async {
                                  if (context.mounted) Navigator.pop(context);
                                  await provider.setSelectedCategory(category);
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<Note?> _loadRecentNote() async {
    final setting = await SettingsRepository(Db.instance).getOrNull(
      StringSettings.recentNoteIdKey,
      StringSettings.fromMap,
    );
    final id = int.tryParse(setting?.value ?? '');
    if (id == null) return null;
    try {
      return await NotePageRepository.getNoteById(id);
    } catch (_) {
      return null;
    }
  }
}
