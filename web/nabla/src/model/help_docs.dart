import 'dart:convert';

/// Metadata for a single documentation category declared in `help/index.json`.
final class HelpCategoryMeta {
  const new({
    required this.id,
    required this.label,
    required this.file,
    required this.description,
  });

  factory fromJson(Map<String, Object?> json) => HelpCategoryMeta(
    id: json['id']! as String,
    label: json['label']! as String,
    file: json['file']! as String,
    description: json['description'] as String? ?? '',
  );

  final String id;
  final String label;
  final String file;
  final String description;
}

/// Top-level manifest loaded from `help/index.json`.
final class HelpIndex {
  const new({
    required this.categories,
    required this.guideFile,
    required this.textFile,
  });

  factory fromJson(Map<String, Object?> json) {
    final rawCats = json['categories']! as List<Object?>;
    return HelpIndex(
      categories: [
        for (final item in rawCats)
          HelpCategoryMeta.fromJson((item! as Map).cast<String, Object?>()),
      ],
      guideFile: json['guideFile']! as String,
      textFile: json['textFile']! as String,
    );
  }

  final List<HelpCategoryMeta> categories;
  final String guideFile;
  final String textFile;

  /// Decodes a JSON string into a [HelpIndex].
  static HelpIndex parseJson(String raw) =>
      HelpIndex.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
}

/// Parameter specification documented in an external help JSON entry.
final class HelpParamDoc {
  const new({
    required this.name,
    required this.kind,
    required this.required,
    required this.type,
    required this.description,
    this.defaultValue,
    this.enumValues = const [],
  });

  factory fromJson(Map<String, Object?> json) => HelpParamDoc(
    name: json['name']! as String,
    kind: json['kind'] as String? ?? 'positional',
    required: json['required'] as bool? ?? true,
    type: json['type'] as String? ?? 'expr',
    description: json['description']! as String,
    defaultValue: json['default']?.toString(),
    enumValues: [
      for (final v in (json['values'] as List<Object?>? ?? const []))
        v! as String,
    ],
  );

  final String name;
  final String kind;
  final bool required;
  final String type;
  final String? defaultValue;
  final List<String> enumValues;
  final String description;
}

/// Runnable code example with a concise human explanation.
final class HelpExampleDoc {
  const new({required this.code, required this.explanation});

  factory fromJson(Map<String, Object?> json) => HelpExampleDoc(
    code: json['code']! as String,
    explanation: json['explanation']! as String,
  );

  final String code;
  final String explanation;
}

/// Complete reference documentation entry for one notebook command or symbolic
/// math function.
final class HelpEntryDoc {
  const new({
    required this.name,
    required this.category,
    required this.summary,
    required this.description,
    required this.returns,
    required this.parameters,
    required this.examples,
    required this.related,
  });

  factory fromJson(Map<String, Object?> json, {required String category}) =>
      HelpEntryDoc(
        name: json['name']! as String,
        category: json['category'] as String? ?? category,
        summary: json['summary']! as String,
        description: json['description']! as String,
        returns: json['returns']! as String,
        parameters: [
          for (final p in (json['parameters'] as List<Object?>? ?? const []))
            HelpParamDoc.fromJson((p! as Map).cast<String, Object?>()),
        ],
        examples: [
          for (final ex in (json['examples'] as List<Object?>? ?? const []))
            HelpExampleDoc.fromJson((ex! as Map).cast<String, Object?>()),
        ],
        related: [
          for (final r in (json['related'] as List<Object?>? ?? const []))
            r! as String,
        ],
      );

  final String name;
  final String category;
  final String summary;
  final String description;
  final String returns;
  final List<HelpParamDoc> parameters;
  final List<HelpExampleDoc> examples;
  final List<String> related;

  /// Formats a human-readable signature matching `FunctionSignature.format`,
  /// keeping long enum lists concise for compact summary headers.
  String formatSignature() {
    const maxInlineEnums = 4;
    final parts = <String>[];
    final named = <HelpParamDoc>[];
    for (final p in parameters) {
      if (p.kind == 'named') {
        named.add(p);
      } else if (p.kind == 'variadic') {
        parts.add('...');
      } else {
        final label =
            p.enumValues.isNotEmpty && p.enumValues.length <= maxInlineEnums
            ? "${p.name}: ${p.enumValues.map((v) => "'$v'").join(' | ')}"
            : p.name;
        parts.add(p.required ? label : '[$label]');
      }
    }
    if (named.isNotEmpty) {
      final namedParts = [
        for (final n in named)
          if (n.enumValues.isNotEmpty && n.enumValues.length <= maxInlineEnums)
            "${n.name}: ${n.enumValues.map((v) => "'$v'").join(' | ')}"
          else if (n.defaultValue != null)
            '${n.name}: ${n.defaultValue}'
          else
            n.name,
      ];
      parts.add('{${namedParts.join(', ')}}');
    }
    return '$name(${parts.join(', ')})';
  }

  /// Parses a JSON array of [HelpEntryDoc] entries for [category].
  static List<HelpEntryDoc> parseListJson(
    String raw, {
    required String category,
  }) {
    final decoded = jsonDecode(raw) as List<Object?>;
    return [
      for (final item in decoded)
        HelpEntryDoc.fromJson(
          (item! as Map).cast<String, Object?>(),
          category: category,
        ),
    ];
  }
}

/// Starter snippet composed of one or more sequential math/markdown cells.
final class GuideStarterDoc {
  const new({
    required this.title,
    required this.description,
    required this.cells,
  });

  factory fromJson(Map<String, Object?> json) => GuideStarterDoc(
    title: json['title']! as String,
    description: json['description']! as String,
    cells: [
      for (final c in json['cells']! as List<Object?>)
        () {
          final m = (c! as Map).cast<String, Object?>();
          return (
            isMarkdown: m['type'] == 'markdown',
            source: m['source']! as String,
          );
        }(),
    ],
  );

  final String title;
  final String description;
  final List<({bool isMarkdown, String source})> cells;
}

/// Content for the `Guide` tab loaded from `help/guide.json`.
final class GuideDoc {
  const new({
    required this.intro,
    required this.syntax,
    required this.shortcutGroups,
    required this.capabilities,
    required this.starters,
  });

  factory fromJson(Map<String, Object?> json) => GuideDoc(
    intro: json['intro']! as String,
    syntax: [
      for (final item in json['syntax']! as List<Object?>)
        () {
          final m = (item! as Map).cast<String, Object?>();
          return (
            code: m['code']! as String,
            description: m['description']! as String,
          );
        }(),
    ],
    shortcutGroups: [
      for (final group in json['shortcutGroups']! as List<Object?>)
        () {
          final m = (group! as Map).cast<String, Object?>();
          return (
            title: m['title']! as String,
            items: [
              for (final s in m['items']! as List<Object?>)
                () {
                  final sm = (s! as Map).cast<String, Object?>();
                  return (
                    keys: [
                      for (final k in sm['keys']! as List<Object?>)
                        k! as String,
                    ],
                    description: sm['description']! as String,
                  );
                }(),
            ],
          );
        }(),
    ],
    capabilities: [
      for (final c in json['capabilities']! as List<Object?>)
        () {
          final m = (c! as Map).cast<String, Object?>();
          return (
            title: m['title']! as String,
            description: m['description']! as String,
          );
        }(),
    ],
    starters: [
      for (final st in json['starters']! as List<Object?>)
        GuideStarterDoc.fromJson((st! as Map).cast<String, Object?>()),
    ],
  );

  final String intro;
  final List<({String code, String description})> syntax;
  final List<
    ({String title, List<({List<String> keys, String description})> items})
  >
  shortcutGroups;
  final List<({String title, String description})> capabilities;
  final List<GuideStarterDoc> starters;

  /// Decodes a JSON string into a [GuideDoc].
  static GuideDoc parseJson(String raw) =>
      GuideDoc.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
}

/// Single item in the `Text` Markdown guide loaded from `help/text.json`.
final class TextGuideItemDoc {
  const new({
    required this.title,
    required this.syntax,
    required this.description,
    required this.snippet,
  });

  factory fromJson(Map<String, Object?> json) => TextGuideItemDoc(
    title: json['title']! as String,
    syntax: json['syntax']! as String,
    description: json['description']! as String,
    snippet: json['snippet']! as String,
  );

  final String title;
  final String syntax;
  final String description;
  final String snippet;
}

/// Section of the `Text` Markdown guide loaded from `help/text.json`.
final class TextGuideSectionDoc {
  const new({required this.title, required this.items});

  factory fromJson(Map<String, Object?> json) => TextGuideSectionDoc(
    title: json['title']! as String,
    items: [
      for (final item in json['items']! as List<Object?>)
        TextGuideItemDoc.fromJson((item! as Map).cast<String, Object?>()),
    ],
  );

  final String title;
  final List<TextGuideItemDoc> items;
}

/// Content for the `Text` tab loaded from `help/text.json`.
final class TextGuideDoc {
  const new({required this.sections});

  factory fromJson(Map<String, Object?> json) => TextGuideDoc(
    sections: [
      for (final s in json['sections']! as List<Object?>)
        TextGuideSectionDoc.fromJson((s! as Map).cast<String, Object?>()),
    ],
  );

  final List<TextGuideSectionDoc> sections;

  /// Decodes a JSON string into a [TextGuideDoc].
  static TextGuideDoc parseJson(String raw) =>
      TextGuideDoc.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
}

/// Loaded in-memory catalog of all external notebook reference documentation.
final class HelpCatalog {
  new({
    required this.categories,
    required List<HelpEntryDoc> entries,
    this.guide,
    this.textGuide,
  }) : _entries = List.unmodifiable(entries),
       _byName = {for (final e in entries) e.name: e},
       _byCategory = _groupByCategory(entries);

  final List<HelpCategoryMeta> categories;
  final GuideDoc? guide;
  final TextGuideDoc? textGuide;
  final List<HelpEntryDoc> _entries;
  final Map<String, HelpEntryDoc> _byName;
  final Map<String, List<HelpEntryDoc>> _byCategory;

  /// Unmodifiable list of all loaded documentation entries.
  List<HelpEntryDoc> get entries => _entries;

  /// Looks up a documentation entry by canonical command or function [name].
  HelpEntryDoc? lookup(String name) => _byName[name];

  /// Returns all documentation entries belonging to [categoryId].
  List<HelpEntryDoc> entriesInCategory(String categoryId) =>
      _byCategory[categoryId] ?? const [];

  /// Filters entries by optional [categoryId] and case-insensitive search
  /// [query] matching name, summary, description, parameter names, and related
  /// symbols.
  List<HelpEntryDoc> search(String query, {String? categoryId}) {
    final q = query.trim().toLowerCase();
    final source = categoryId == null || categoryId.isEmpty
        ? _entries
        : entriesInCategory(categoryId);
    if (q.isEmpty) return source;
    return [
      for (final entry in source)
        if (_matches(entry, q)) entry,
    ];
  }

  static bool _matches(HelpEntryDoc entry, String q) {
    if (entry.name.toLowerCase().contains(q)) return true;
    if (entry.summary.toLowerCase().contains(q)) return true;
    if (entry.description.toLowerCase().contains(q)) return true;
    if (entry.category.toLowerCase().contains(q)) return true;
    for (final p in entry.parameters) {
      if (p.name.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q)) {
        return true;
      }
    }
    for (final r in entry.related) {
      if (r.toLowerCase().contains(q)) return true;
    }
    return false;
  }

  static Map<String, List<HelpEntryDoc>> _groupByCategory(
    List<HelpEntryDoc> entries,
  ) {
    final map = <String, List<HelpEntryDoc>>{};
    for (final e in entries) {
      map.putIfAbsent(e.category, () => []).add(e);
    }
    return {
      for (final entry in map.entries)
        entry.key: List.unmodifiable(entry.value),
    };
  }
}
