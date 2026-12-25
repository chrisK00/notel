import 'dart:convert';

String extractNotePreviewText(String content) {
  try {
    final decoded = jsonDecode(content);
    if (decoded is List) {
      final strings = <String>[];
      for (final operation in decoded) {
        if (operation is Map && operation['insert'] is String) {
          strings.add(operation['insert'] as String);
        }
      }
      return strings.join();
    }
  } on FormatException {
    return content.replaceAll(RegExp(r'\{"[^"]+":"[^"]*"\}'), '');
  }
  return content;
}
