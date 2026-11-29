import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

// ---------------------------------------------------------------------------
// Storage helper
// ---------------------------------------------------------------------------

/// Copies an image file into the app's documents/note_images directory and
/// returns the persistent absolute path.  Returns null if the copy fails.
Future<String?> copyImageToAppStorage(String sourcePath) async {
  try {
    final docsDir = await getApplicationDocumentsDirectory();
    final imagesDir = Directory(p.join(docsDir.path, 'note_images'));
    await imagesDir.create(recursive: true);

    final ext = p.extension(sourcePath);
    final fileName = '${DateTime.now().millisecondsSinceEpoch}$ext';
    final dest = p.join(imagesDir.path, fileName);
    await File(sourcePath).copy(dest);
    return dest;
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------------------
// Insertion helper
// ---------------------------------------------------------------------------

/// Opens the image picker, copies the selected image to app storage, and
/// inserts it into [controller] at the current selection position.
Future<void> pickAndInsertImage(
    BuildContext context, QuillController controller) async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.image,
    allowMultiple: false,
  );
  if (result == null || result.files.isEmpty) return;

  final file = result.files.first;
  final sourcePath = file.path;
  if (sourcePath == null) return;

  final destPath = await copyImageToAppStorage(sourcePath);
  if (destPath == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save image. Try again.')),
      );
    }
    return;
  }

  _insertImageEmbed(controller, destPath);
}

void _insertImageEmbed(QuillController controller, String imagePath) {
  final selection = controller.selection;
  if (!selection.isValid) return;

  final plainText = controller.document.toPlainText();
  final start = selection.start;
  final end = selection.end;

  final insertion = Delta();
  if (start > 0 && plainText[start - 1] != '\n') {
    insertion.insert('\n');
  }
  insertion.insert({'image': imagePath});
  if (end < plainText.length && plainText[end] != '\n') {
    insertion.insert('\n');
  }

  controller.replaceText(
    start,
    end - start,
    insertion,
    TextSelection.collapsed(offset: start + insertion.length.toInt()),
  );
}

// ---------------------------------------------------------------------------
// Embed builder
// ---------------------------------------------------------------------------

class ImageEmbedBuilder extends EmbedBuilder {
  const ImageEmbedBuilder();

  /// Sentinel value meaning "fill available width".
  static const double fullWidth = -1.0;
  /// Default width for newly inserted images — small so it doesn't dominate.
  static const double defaultWidth = 80.0;

  /// Parse a numeric width from a quill style string like "width:300.0".
  /// Returns [defaultWidth] if no width is stored.
  static double _parseWidth(String? style) {
    if (style == null || style.isEmpty) return defaultWidth;
    for (final part in style.split(';')) {
      final kv = part.split(':');
      if (kv.length == 2 && kv[0].trim() == 'width') {
        return double.tryParse(kv[1].trim()) ?? defaultWidth;
      }
    }
    return defaultWidth;
  }

  @override
  String get key => BlockEmbed.imageType; // 'image'

  @override
  String toPlainText(Embed node) => '[image]';

  @override
  Widget build(
    BuildContext context,
    QuillController controller,
    Embed node,
    bool readOnly,
    bool inline,
    TextStyle textStyle,
  ) {
    final imagePath = node.value.data as String;
    final styleAttr = node.style.attributes[Attribute.style.key];
    final width = _parseWidth(styleAttr?.value as String?);

    return _ResizableImage(
      imagePath: imagePath,
      initialWidth: width,
      readOnly: readOnly,
      onWidthChanged: (newWidth) {
        controller.formatText(
          node.documentOffset,
          1,
          StyleAttribute('width:$newWidth'),
        );
      },
      onDelete: readOnly
          ? null
          : () {
              controller.replaceText(
                node.documentOffset,
                1,
                '',
                TextSelection.collapsed(offset: node.documentOffset),
              );
            },
    );
  }
}

// ---------------------------------------------------------------------------
// Resizable image widget
// ---------------------------------------------------------------------------

class _ResizableImage extends StatefulWidget {
  const _ResizableImage({
    required this.imagePath,
    required this.initialWidth,
    required this.readOnly,
    required this.onWidthChanged,
    required this.onDelete,
  });

  final String imagePath;
  /// Pixel width, or [ImageEmbedBuilder.fullWidth] to fill available space.
  final double initialWidth;
  final bool readOnly;
  final ValueChanged<double> onWidthChanged;
  final VoidCallback? onDelete;

  @override
  State<_ResizableImage> createState() => _ResizableImageState();
}

class _ResizableImageState extends State<_ResizableImage> {
  late double _width;
  bool _selected = false;

  @override
  void initState() {
    super.initState();
    _width = widget.initialWidth;
  }

  @override
  void didUpdateWidget(_ResizableImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialWidth != widget.initialWidth) {
      _width = widget.initialWidth;
    }
  }

  bool get _isFull => _width == ImageEmbedBuilder.fullWidth;

  Widget _buildImage() {
    final path = widget.imagePath;
    final double? explicitWidth = _isFull ? null : _width;
    Widget img;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      img = Image.network(
        path,
        width: explicitWidth,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _buildBroken(),
      );
    } else if (!kIsWeb) {
      final cleanPath = path.replaceFirst('file://', '');
      img = Image.file(
        File(cleanPath),
        width: explicitWidth,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _buildBroken(),
      );
    } else {
      img = _buildBroken();
    }
    if (_isFull) {
      return SizedBox(width: double.infinity, child: img);
    }
    return img;
  }

  Widget _buildBroken() {
    final w = _isFull ? double.infinity : _width;
    return Container(
      width: w,
      height: 100,
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Center(
        child: Icon(Icons.broken_image_outlined, size: 48, color: Colors.grey),
      ),
    );
  }

  /// Shows a size picker bottom sheet and applies the selection.
  Future<void> _showSizePicker(BuildContext context) async {
    final maxWidth = MediaQuery.of(context).size.width;
    final options = <(String, double)>[
      ('Small (80px)', ImageEmbedBuilder.defaultWidth),
      ('¼ width', (maxWidth * 0.25).roundToDouble()),
      ('½ width', (maxWidth * 0.5).roundToDouble()),
      ('¾ width', (maxWidth * 0.75).roundToDouble()),
      ('Full width', ImageEmbedBuilder.fullWidth),
    ];
    final chosen = await showModalBottomSheet<double>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('Image size',
                  style: Theme.of(ctx).textTheme.titleMedium),
            ),
            for (final opt in options)
              ListTile(
                title: Text(opt.$1),
                trailing: (_width == opt.$2 ||
                        (_isFull &&
                            opt.$2 == ImageEmbedBuilder.fullWidth))
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(ctx, opt.$2),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (chosen != null) {
      setState(() => _width = chosen);
      widget.onWidthChanged(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Long-press toggles the action overlay; tap is consumed so Quill editor
    // does not steal focus and pop the keyboard.
    final imageWidget = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.readOnly ? null : () => setState(() => _selected = !_selected),
      onLongPress: widget.readOnly ? null : () => _showSizePicker(context),
      child: _buildImage(),
    );

    if (widget.readOnly) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: imageWidget,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Stack(
        alignment: Alignment.centerRight,
        fit: StackFit.passthrough,
        children: [
          imageWidget,
          if (_selected) ...[
            // Size picker button (top-right)
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: () => _showSizePicker(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.photo_size_select_large, color: Colors.white, size: 14),
                      SizedBox(width: 4),
                      Text('resize', style: TextStyle(color: Colors.white, fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ),
            // Delete button
            if (widget.onDelete != null)
              Positioned(
                top: 4,
                right: 90,
                child: GestureDetector(
                  onTap: widget.onDelete,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.red.shade600,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close, color: Colors.white, size: 14),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Home-page thumbnail helper
// ---------------------------------------------------------------------------

/// Returns the path/URL of the first image embedded in a quill JSON string,
/// or null if there is none.
String? firstImagePath(String quillJson) {
  if (quillJson.isEmpty) return null;
  try {
    final dynamic decoded = jsonDecode(quillJson);
    if (decoded is! List) return null;
    for (final op in decoded) {
      if (op is Map) {
        final insert = op['insert'];
        if (insert is Map && insert['image'] is String) {
          return insert['image'] as String;
        }
      }
    }
  } catch (_) {}
  return null;
}

/// Builds a compact image thumbnail widget suitable for the home-page list.
Widget buildNoteImageThumbnail(String imagePath,
    {double size = 56, BorderRadius? borderRadius}) {
  borderRadius ??= BorderRadius.circular(6);
  Widget img;

  if (imagePath.startsWith('http://') || imagePath.startsWith('https://')) {
    img = Image.network(
      imagePath,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) =>
          const Icon(Icons.broken_image_outlined, size: 24),
    );
  } else if (!kIsWeb) {
    final cleanPath = imagePath.replaceFirst('file://', '');
    img = Image.file(
      File(cleanPath),
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) =>
          const Icon(Icons.image_outlined, size: 24),
    );
  } else {
    img = const Icon(Icons.image_outlined, size: 24);
  }

  return ClipRRect(
    borderRadius: borderRadius,
    child: SizedBox(width: size, height: size, child: img),
  );
}
