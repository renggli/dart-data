import 'dart:convert';

/// Curated runnable example notebook definition loaded from `examples.json`.
final class NotebookExample {
  const new({
    required this.id,
    required this.category,
    required this.title,
    required this.description,
    required this.file,
  });

  factory fromJson(Map<String, Object?> json) {
    final id = json['id'] as String? ?? '';
    return NotebookExample(
      id: id,
      category: json['category'] as String? ?? 'Notebook',
      title: json['title'] as String? ?? 'Untitled Example',
      description: json['description'] as String? ?? '',
      file: json['file'] as String? ?? 'examples/$id.md',
    );
  }

  final String id;
  final String category;
  final String title;
  final String description;
  final String file;

  /// Decodes a JSON array string into a list of [NotebookExample] entries.
  static List<NotebookExample> parseJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if (item is Map<String, Object?>)
          NotebookExample.fromJson(item)
        else if (item is Map)
          NotebookExample.fromJson(item.cast<String, Object?>()),
    ];
  }
}
