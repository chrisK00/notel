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

Future<void> pickAndInsertImage(
    BuildContext context, QuillController controller) async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.image,
    allowMultiple: false,
  );
  if (result == null || result.files.isEmpty) return;

  final sourcePath = result.files.first.path;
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
  if (start > 0 && plainText[start - 1] != '\n') insertion.insert('\n');
  insertion.insert({'image': imagePath});
  if (end < plainText.length && plainText[end] != '\n') insertion.insert('\n');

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

  /// Sentinel: fill available width, uncapped height.
  static const double fullWidth = -1.0;

  /// Default pixel width for a newly inserted image.
  static const double defaultWidth = 200.0;

  /// Max height as a fraction of the stored width for non-full images.
  /// At 200 px wide this gives a 200 px tall cap — 200×200.
  static const double _heightRatio = 1.0;

  /// Parse width from a Quill style string like "width:300.0".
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
  String get key => BlockEmbed.imageType;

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
      onWidthChanged: (w) => controller.formatText(
        node.documentOffset,
        1,
        StyleAttribute('width:$w'),
      ),
      onDelete: readOnly
          ? null
          : () => controller.replaceText(
                node.documentOffset,
                1,
                '',
                TextSelection.collapsed(offset: node.documentOffset),
              ),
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
  void didUpdateWidget(_ResizableImage old) {
    super.didUpdateWidget(old);
    if (old.initialWidth != widget.initialWidth) _width = widget.initialWidth;
  }

  bool get _isFull => _width == ImageEmbedBuilder.fullWidth;

  /// Height cap for a fixed-width image.
  double get _maxHeight => _width * ImageEmbedBuilder._heightRatio;

  Widget _buildImage() {
    final path = widget.imagePath;

    if (_isFull) {
      // Full-width banner: uncapped height, image proportions respected.
      Widget img;
      if (path.startsWith('http://') || path.startsWith('https://')) {
        img = Image.network(path,
            width: double.infinity,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _buildBroken());
      } else if (!kIsWeb) {
        img = Image.file(File(path.replaceFirst('file://', '')),
            width: double.infinity,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _buildBroken());
      } else {
        img = _buildBroken();
      }
      return SizedBox(width: double.infinity, child: img);
    }

    // Fixed size: constrain to width × maxHeight, contain without cropping.
    Widget img;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      img = Image.network(path,
          fit: BoxFit.contain, errorBuilder: (_, __, ___) => _buildBroken());
    } else if (!kIsWeb) {
      img = Image.file(File(path.replaceFirst('file://', '')),
          fit: BoxFit.contain, errorBuilder: (_, __, ___) => _buildBroken());
    } else {
      img = _buildBroken();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _width,
          maxHeight: _maxHeight,
        ),
        child: img,
      ),
    );
  }

  Widget _buildBroken() {
    if (_isFull) {
      return Container(
        width: double.infinity,
        height: 80,
        color: Colors.grey.shade200,
        child: const Center(
          child:
              Icon(Icons.broken_image_outlined, size: 32, color: Colors.grey),
        ),
      );
    }
    return Container(
      width: _width,
      height: _maxHeight,
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Center(
        child: Icon(Icons.broken_image_outlined, size: 32, color: Colors.grey),
      ),
    );
  }

  Future<void> _showSizePicker(BuildContext context) async {
    final screenWidth = MediaQuery.of(context).size.width;
    final options = <(String, double)>[
      ('Tiny  (80 × 80)', 80),
      ('Small  (200 × 200)', ImageEmbedBuilder.defaultWidth),
      ('Medium  (¼ width)', (screenWidth * 0.25).roundToDouble()),
      ('Large  (½ width)', (screenWidth * 0.5).roundToDouble()),
      ('Extra large  (¾ width)', (screenWidth * 0.75).roundToDouble()),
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
                        (_isFull && opt.$2 == ImageEmbedBuilder.fullWidth))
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
    final imageWidget = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap:
          widget.readOnly ? null : () => setState(() => _selected = !_selected),
      onLongPress: widget.readOnly ? null : () => _showSizePicker(context),
      child: _buildImage(),
    );

    if (widget.readOnly) {
      return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6), child: imageWidget);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Stack(
        alignment: Alignment.centerRight,
        fit: StackFit.passthrough,
        children: [
          imageWidget,
          if (_selected) ...[
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: () => _showSizePicker(context),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.photo_size_select_large,
                          color: Colors.white, size: 14),
                      SizedBox(width: 4),
                      Text('resize',
                          style: TextStyle(color: Colors.white, fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ),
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
                    child:
                        const Icon(Icons.close, color: Colors.white, size: 14),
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

Widget buildNoteImageThumbnail(String imagePath,
    {double size = 56, BorderRadius? borderRadius}) {
  borderRadius ??= BorderRadius.circular(6);
  Widget img;

  if (imagePath.startsWith('http://') || imagePath.startsWith('https://')) {
    img = Image.network(imagePath,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.broken_image_outlined, size: 24));
  } else if (!kIsWeb) {
    img = Image.file(File(imagePath.replaceFirst('file://', '')),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.image_outlined, size: 24));
  } else {
    img = const Icon(Icons.image_outlined, size: 24);
  }

  return ClipRRect(
    borderRadius: borderRadius,
    child: SizedBox(width: size, height: size, child: img),
  );
}
