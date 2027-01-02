import 'dart:convert';

/// Curated runnable notebook definition loaded from `notebooks/index.json`.
final class NotebookExample {
  const new({
    required this.id,
    required this.category,
    required this.title,
    required this.description,
    required this.file,
    this.presentation = false,
  });

  factory fromJson(Map<String, Object?> json) {
    final id = json['id'] as String? ?? '';
    return NotebookExample(
      id: id,
      category: json['category'] as String? ?? 'Notebook',
      title: json['title'] as String? ?? 'Untitled Notebook',
      description: json['description'] as String? ?? '',
      file: json['file'] as String? ?? 'notebooks/$id.md',
      presentation: json['presentation'] as bool? ?? false,
    );
  }

  final String id;
  final String category;
  final String title;
  final String description;
  final String file;
  final bool presentation;

  /// Relative Nabla URL that opens this example or presentation directly.
  String get openUrl =>
      '?open=${file.split('/').map(Uri.encodeComponent).join('/')}';

  /// Decodes a JSON array string into a list of [NotebookExample] entries.
  static List<NotebookExample> parseJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if (item is Map<String, Object?>) NotebookExample.fromJson(item),
    ];
  }
}
