# Notel — Feature Reference

A quick guide to what was built, where to find it, and how the pieces connect.

---

## Image embeds in note body

**Files:** `lib/note_page/image_embed.dart`, `lib/note_page/note_text_toolbar.dart`, `lib/note_page/note_base_page.dart`

### How to use it

Open any note → tap the **🖼️** button in the toolbar → pick an image from your device.

The image is inserted at the cursor. Tap the image to select it. While selected:

- **Blue handle** on the right edge — drag left/right to resize.
- **Red ✕** in the top-right corner — removes the image from the note.

### How it is built

```
Toolbar button (note_text_toolbar.dart)
  └─ pickAndInsertImage(context, controller)        ← image_embed.dart
       ├─ FilePicker.platform.pickFiles(type: image)
       ├─ copyImageToAppStorage(sourcePath)
       │    └─ copies file → <app_docs>/note_images/<timestamp>.<ext>
       │       so it persists across restarts
       └─ _insertImageEmbed(controller, destPath)
            └─ controller.replaceText({"image": destPath})
```

The `{"image": "/path"}` delta format is flutter_quill's standard image op — fully forward-compatible.

```
QuillEditor (note_base_page.dart)
  └─ embedBuilders: [
       SectionDividerEmbedBuilder(),
       ImageEmbedBuilder(),          ← registered here
     ]

ImageEmbedBuilder.build()
  └─ reads style attribute "width:NNN" for saved width (defaults to 300 px)
  └─ renders _ResizableImage (private StatefulWidget)
       ├─ tap           → _selected = true → shows handle + delete button
       ├─ drag handle   → setState(_width) then onWidthChanged callback
       │                   → controller.formatText(StyleAttribute('width:NNN'))
       └─ delete button → controller.replaceText(offset, 1, '')
```

**Width survives save/reload** because it is stored as a `style` attribute on the image op:

```json
{
  "insert": { "image": "/data/user/.../note_images/1234567890.jpg" },
  "attributes": { "style": "width:420.0" }
}
```

**Broken/missing images** — `Image.file`/`Image.network` with an `errorBuilder` that shows `Icons.broken_image_outlined`. No synchronous file-existence checks (those block the UI thread).

**Max width** — clamped to `MediaQuery.of(context).size.width` so images can never exceed the screen width.

---

## Home-page image thumbnail

**Files:** `lib/note_page/image_embed.dart` (helpers), `lib/home_page/home_page_repository.dart`, `lib/infrastructure/note.dart`, `lib/home_page/home_page.dart`

### How to use it

Go to a category → open the category menu (⋯) → turn off **Show note date**. Notes that contain images now show a 56 × 56 px thumbnail in the left column instead of the empty date slot.

### How it is built

The first image path is extracted **in SQL** at load time — no Dart-side JSON parsing during scroll.

```sql
-- Added to every SELECT in HomePageRepository
(
  SELECT json_extract(je.value, '$.insert.image')
  FROM json_each(CASE WHEN json_valid(Note.text) = 1 THEN Note.text ELSE '[]' END) AS je
  WHERE json_extract(je.value, '$.insert.image') IS NOT NULL
  LIMIT 1
) firstImagePath
```

This value is mapped into `Note.firstImagePath` (a nullable `String?` field added to the model). During scroll, `noteRow()` reads it directly:

```dart
final imagePath = categoryWithoutNoteDate ? n.firstImagePath : null;
// ...
if (imagePath != null)
  buildNoteImageThumbnail(imagePath, size: 56)
```

`buildNoteImageThumbnail` (in `image_embed.dart`) returns a `ClipRRect → SizedBox → Image` widget at the given size.

---

## Edit-page cover image button

**File:** `lib/note_page/note_base_page.dart`

### How to use it

Open a note that is inside a category with **Show note date** turned off. In the action bar (between the back arrow and save button), you will see either:

- A **36 px thumbnail** of the first image — tap to add another image.
- An **📷+** icon button if the note has no images yet — tap to pick one.

### How it is built

`_showDateAboveTitle()` returns `false` when the note's category has `showNoteDate = false`. When that is false, the center slot in the action bar renders `_coverImageButton()` instead of the date button.

```dart
// In actions() / Row
if (showDateAboveTitle)
  TextButton(/* date button */)
else
  _coverImageButton()
```

`_coverImageButton()` reads from a **cached field** `_cachedFirstImagePath` to avoid re-encoding the full Quill document on every keystroke:

```dart
Widget _coverImageButton() {
  final firstPath = _cachedFirstImagePath;  // cheap read, updated by onTextChanged
  if (firstPath != null) {
    return GestureDetector(
      onTap: () => pickAndInsertImage(context, controller),
      child: buildNoteImageThumbnail(firstPath, size: 36),
    );
  }
  return IconButton(
    icon: const Icon(Icons.add_photo_alternate_outlined),
    onPressed: () => pickAndInsertImage(context, controller),
  );
}
```

The cache is refreshed in two places:

| When | How |
|---|---|
| After the note finishes loading | `_initAll()` calls `_refreshFirstImageCache()` |
| On every document change | `onTextChanged()` calls `_refreshFirstImageCache()` |

`_refreshFirstImageCache()` scans the live Quill delta operations directly — no JSON encode, O(n) on the number of ops, runs only on actual edits (not on every frame).

---

## Unsaved note recovery

When an edited note becomes inactive, hidden, or paused, the editor stores its title and body as a separate recovery draft in `Settings`; the saved note is not changed. On the next launch, the active note opens with a **Restore edits** or **Discard draft** prompt. Restored edits remain unsaved until the user explicitly saves them. **Ignore** in the back confirmation discards the draft; **Save** updates the note and removes the draft in one database transaction.

Lifecycle callbacks are best-effort: edits made after the last background save can still be lost if the operating system kills the app before another callback runs.

---

## File layout summary

| File | Responsibility |
|---|---|
| `lib/note_page/image_embed.dart` | Storage helper, insertion helper, `ImageEmbedBuilder`, `_ResizableImage`, `firstImagePath`, `buildNoteImageThumbnail` |
| `lib/note_page/note_text_toolbar.dart` | Toolbar button that calls `pickAndInsertImage` |
| `lib/note_page/note_base_page.dart` | Registers `ImageEmbedBuilder`; `_coverImageButton`; `_cachedFirstImagePath`, `_refreshFirstImageCache`, and lifecycle recovery-draft saves |
| `lib/home_page/home_page_repository.dart` | SQL `firstImagePath` column in every note query |
| `lib/infrastructure/note.dart` | `Note.firstImagePath` nullable field |
| `lib/note_page/note_page_repository.dart` | Transactional note saves and recovery-draft persistence |
| `lib/main.dart` | Active-note restoration and the recovery prompt |
| `lib/home_page/home_page.dart` | `noteRow()` reads `n.firstImagePath` and renders thumbnail |
| `test/image_embed_test.dart` | Tests for `firstImagePath`, delta round-trip, embed builder, thumbnail widget, toolbar button |

---

## Backup image handling

Backups include image files referenced by notes. JPEGs are saved in the backup at quality 70 and at most 1600 × 1600; PNGs retain transparency and are resized to the same maximum dimensions. Other formats are included unchanged. Compression failures fall back to the original image bytes, and the images stored with notes are never modified.

The JSON payload is gzip-compressed and encrypted as binary data, avoiding the previous Base64 expansion. New backups use this compact format; existing encrypted text backups remain importable.

---

## Other features (quick reference)

| Feature | Entry point |
|---|---|
| Advanced search (`contains:`, `date:`, `title:`, `\|\|`, `&&`, `-exclude`) | `lib/search/search_query_parser.dart` |
| Activity calendar | `lib/activity_log/activity_calendar_page.dart` |
| Section divider embed | `lib/note_page/section_divider.dart` |
| Encrypted export/import | `lib/settings_page/settings_page.dart` + `lib/utils/simple_encryptor.dart` |
| Auto-backup | `lib/infrastructure/auto_backup_service.dart` |
| Category icons & colours | `lib/infrastructure/category_icons.dart` |
| Time shortcut (`..` → bold timestamp) | `NoteBasePage._insertTimeShortcut` in `note_base_page.dart` |
| Editor shortcuts | `lib/infrastructure/editor_shortcut.dart` + `NoteBasePage._insertEditorShortcut` |
| AI integration | `lib/settings_page/settings_page.dart` (AI section) |
