import 'package:data/symbolic.dart';

import '../language/markdown.dart';
import 'environment.dart';
import 'serialization.dart';
import 'value.dart';

/// Presentation mode of a [NotebookDocument].
enum NotebookMode { notebook, app }

/// Content column width of a [NotebookDocument].
enum NotebookWidth { editorial, wide }

/// Preferred initial left-sidebar state declared in notebook frontmatter.
enum NotebookSidebarMode { files, structure, catalog, settings, closed }

/// Document-level presentation metadata parsed from YAML frontmatter.
final class NotebookFrontmatter {
  const new({
    this.title,
    this.mode = NotebookMode.notebook,
    this.width = NotebookWidth.editorial,
    this.sidebar,
  });

  factory fromJson(Map<String, Object?> json) => NotebookFrontmatter(
    title: json['title'] as String?,
    mode: NotebookMode.values.firstWhere(
      (m) => m.name == json['mode'],
      orElse: () => NotebookMode.notebook,
    ),
    width: NotebookWidth.values.firstWhere(
      (w) => w.name == json['width'],
      orElse: () => NotebookWidth.editorial,
    ),
    sidebar: json['sidebar'] == null
        ? null
        : NotebookSidebarMode.values.cast<NotebookSidebarMode?>().firstWhere(
            (s) => s?.name == json['sidebar'],
            orElse: () => null,
          ),
  );

  final String? title;
  final NotebookMode mode;
  final NotebookWidth width;
  final NotebookSidebarMode? sidebar;

  bool get isDefault =>
      title == null &&
      mode == NotebookMode.notebook &&
      width == NotebookWidth.editorial &&
      sidebar == null;

  Map<String, Object?> toJson() => {
    if (title != null) 'title': title,
    if (mode != NotebookMode.notebook) 'mode': mode.name,
    if (width != NotebookWidth.editorial) 'width': width.name,
    if (sidebar != null) 'sidebar': sidebar!.name,
  };

  @override
  bool operator ==(Object other) =>
      other is NotebookFrontmatter &&
      title == other.title &&
      mode == other.mode &&
      width == other.width &&
      sidebar == other.sidebar;

  @override
  int get hashCode => Object.hash(title, mode, width, sidebar);
}

/// Structural layout container wrapping one or more consecutive cells via
/// portable Markdown directives (`:::grid`, `:::card`, `:::tabs`, `:::tab`,
/// `:::details`).
final class LayoutContainer {
  const new({required this.id, required this.kind, this.arg = ''});

  factory fromJson(Map<String, Object?> json) => LayoutContainer(
    id: json['id']! as String,
    kind: json['kind']! as String,
    arg: json['arg'] as String? ?? '',
  );

  final String id;
  final String kind;
  final String arg;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind,
    if (arg.isNotEmpty) 'arg': arg,
  };

  @override
  bool operator ==(Object other) =>
      other is LayoutContainer &&
      id == other.id &&
      kind == other.kind &&
      arg == other.arg;

  @override
  int get hashCode => Object.hash(id, kind, arg);
}

/// Base class for ordered cells in a [NotebookDocument].
sealed class NotebookCell {
  new({
    required this.uid,
    required this.source,
    List<LayoutContainer>? layoutPath,
  }) : layoutPath = layoutPath == null ? [] : List.of(layoutPath);

  final String uid;
  String source;
  List<LayoutContainer> layoutPath;

  Map<String, Object?> toJson();
}

/// Prose Markdown cell with live `$...$` MathML and `{{...}}` interpolations.
final class MarkdownCell extends NotebookCell {
  new({
    required super.uid,
    required super.source,
    super.layoutPath,
    this.referencedResults = const {},
    this.referencedSymbols = const {},
    Map<String, CalcValue>? interpolatedValues,
    this.stale = false,
  }) : interpolatedValues = interpolatedValues ?? {};

  factory fromJson(Map<String, Object?> json) {
    final rawInterp =
        json['interpolatedValues'] as Map<String, Object?>? ?? const {};
    final rawLayout = json['layoutPath'] as List<Object?>? ?? const [];
    return MarkdownCell(
      uid: json['uid']! as String,
      source: json['source']! as String,
      layoutPath: [
        for (final item in rawLayout)
          LayoutContainer.fromJson((item! as Map).cast<String, Object?>()),
      ],
      referencedResults: {
        for (final r in json['referencedResults'] as List<Object?>? ?? const [])
          (r! as num).toInt(),
      },
      referencedSymbols: {
        for (final s in json['referencedSymbols'] as List<Object?>? ?? const [])
          s! as String,
      },
      interpolatedValues: {
        for (final entry in rawInterp.entries)
          entry.key: valueFromJson(entry.value! as Map<String, Object?>),
      },
      stale: json['stale'] as bool? ?? false,
    );
  }

  Set<int> referencedResults;
  Set<String> referencedSymbols;
  Map<String, CalcValue> interpolatedValues;
  bool stale;

  void refreshReferences() {
    final refs = MarkdownParser.extractReferences(source);
    referencedResults = refs.results;
    referencedSymbols = refs.symbols;
  }

  @override
  Map<String, Object?> toJson() => {
    'kind': 'markdown',
    'uid': uid,
    'source': source,
    if (layoutPath.isNotEmpty)
      'layoutPath': [for (final c in layoutPath) c.toJson()],
    'referencedResults': referencedResults.toList(),
    'referencedSymbols': referencedSymbols.toList(),
    if (interpolatedValues.isNotEmpty)
      'interpolatedValues': {
        for (final entry in interpolatedValues.entries)
          entry.key: valueToJson(entry.value),
      },
    'stale': stale,
  };
}

/// Executable symbolic math cell with monotonic `r[id]` result binding.
final class MathCell extends NotebookCell {
  new({
    required super.uid,
    required super.source,
    required this.id,
    super.layoutPath,
    this.value,
    Set<String>? assignedSymbols,
    String? assignedSymbol,
    Set<String>? definedFunctions,
    String? definedFunction,
    Map<String, VariableAssumption>? assumedVariables,
    List<Relational>? assumedRelations,
    this.referencedResults = const {},
    this.referencedSymbols = const {},
    Map<String, Object?>? controlValues,
    this.stale = false,
    this.preserveForm = false,
    this.hideInput = false,
    this.silent = false,
    this.pinned = false,
  }) : assignedSymbols = assignedSymbols ?? {?assignedSymbol},
       definedFunctions = definedFunctions ?? {?definedFunction},
       assumedVariables = assumedVariables ?? {},
       assumedRelations = assumedRelations ?? [],
       controlValues = controlValues ?? {};

  factory fromJson(Map<String, Object?> json) {
    final rawVal = json['value'] as Map<String, Object?>?;
    final rawAssigned = json['assignedSymbols'] as List<Object?>?;
    final singleAssigned = json['assignedSymbol'] as String?;
    final rawDefined = json['definedFunctions'] as List<Object?>?;
    final singleDefined = json['definedFunction'] as String?;
    final rawAssumed =
        json['assumedVariables'] as Map<String, Object?>? ?? const {};
    final rawRelations = json['assumedRelations'] as List<Object?>? ?? const [];
    final relations = <Relational>[];
    for (final raw in rawRelations) {
      if (raw is String) {
        final parsed = Expr.tryParse(raw);
        if (parsed is Relational) relations.add(parsed);
      }
    }
    final rawControls =
        json['controlValues'] as Map<String, Object?>? ?? const {};
    final rawLayout = json['layoutPath'] as List<Object?>? ?? const [];
    return MathCell(
      uid: json['uid']! as String,
      source: json['source']! as String,
      id: (json['id']! as num).toInt(),
      layoutPath: [
        for (final item in rawLayout)
          LayoutContainer.fromJson((item! as Map).cast<String, Object?>()),
      ],
      value: rawVal == null ? null : valueFromJson(rawVal),
      assignedSymbols: rawAssigned != null
          ? {for (final s in rawAssigned) s! as String}
          : {?singleAssigned},
      definedFunctions: rawDefined != null
          ? {for (final f in rawDefined) f! as String}
          : {?singleDefined},
      assumedVariables: {
        for (final entry in rawAssumed.entries)
          entry.key: VariableAssumption.values.firstWhere(
            (a) => a.name == entry.value,
            orElse: () => VariableAssumption.unknown,
          ),
      },
      assumedRelations: relations,
      referencedResults: {
        for (final r in json['referencedResults'] as List<Object?>? ?? const [])
          (r! as num).toInt(),
      },
      referencedSymbols: {
        for (final s in json['referencedSymbols'] as List<Object?>? ?? const [])
          s! as String,
      },
      controlValues: Map<String, Object?>.of(rawControls),
      stale: json['stale'] as bool? ?? false,
      preserveForm: json['preserveForm'] as bool? ?? false,
      hideInput: json['hideInput'] as bool? ?? false,
      silent: json['silent'] as bool? ?? false,
      pinned: json['pinned'] as bool? ?? false,
    );
  }

  final int id;
  CalcValue? value;
  Set<String> assignedSymbols;
  Set<String> definedFunctions;
  Map<String, VariableAssumption> assumedVariables;
  List<Relational> assumedRelations;
  Set<int> referencedResults;
  Set<String> referencedSymbols;
  Map<String, Object?> controlValues;
  bool stale;
  bool preserveForm;
  bool hideInput;
  bool silent;
  bool pinned;

  String? get assignedSymbol => assignedSymbols.firstOrNull;
  set assignedSymbol(String? name) => assignedSymbols = {?name};

  String? get definedFunction => definedFunctions.firstOrNull;
  set definedFunction(String? name) => definedFunctions = {?name};

  @override
  Map<String, Object?> toJson() => {
    'kind': 'math',
    'uid': uid,
    'id': id,
    'source': source,
    if (layoutPath.isNotEmpty)
      'layoutPath': [for (final c in layoutPath) c.toJson()],
    if (value != null) 'value': valueToJson(value!),
    if (assignedSymbols.isNotEmpty) 'assignedSymbols': assignedSymbols.toList(),
    if (definedFunctions.isNotEmpty)
      'definedFunctions': definedFunctions.toList(),
    if (assumedVariables.isNotEmpty)
      'assumedVariables': {
        for (final entry in assumedVariables.entries)
          entry.key: entry.value.name,
      },
    if (assumedRelations.isNotEmpty)
      'assumedRelations': [for (final r in assumedRelations) r.toString()],
    'referencedResults': referencedResults.toList(),
    'referencedSymbols': referencedSymbols.toList(),
    if (controlValues.isNotEmpty) 'controlValues': controlValues,
    'stale': stale,
    'preserveForm': preserveForm,
    if (hideInput) 'hideInput': true,
    if (silent) 'silent': true,
    if (pinned) 'pinned': true,
  };
}

/// Preset catalog item displayed in the left sidebar `Catalog` tab.
final class NotebookCatalogItem {
  const new({
    required this.title,
    this.group = 'Presets',
    this.formula,
    this.description,
    this.controls = const {},
  });

  factory fromJson(Map<String, Object?> json) => NotebookCatalogItem(
    title: json['title']! as String,
    group: json['group'] as String? ?? 'Presets',
    formula: json['formula'] as String?,
    description: json['description'] as String?,
    controls: Map<String, Object?>.of(
      json['controls'] as Map<String, Object?>? ?? const {},
    ),
  );

  final String title;
  final String group;
  final String? formula;
  final String? description;
  final Map<String, Object?> controls;

  Map<String, Object?> toJson() => {
    'title': title,
    'group': group,
    'formula': ?formula,
    'description': ?description,
    'controls': controls,
  };
}

/// Ordered heterogeneous notebook document managing cells, result IDs,
/// dependency staleness, layout directives, and JSON/Markdown serialization.
final class NotebookDocument {
  new({
    List<NotebookCell>? cells,
    Environment? env,
    List<NotebookCatalogItem>? catalog,
    this.frontmatter = const NotebookFrontmatter(),
    this._nextMathId = 1,
    this._nextUid = 1,
    Map<int, CalcValue>? tombstones,
  }) : cells = cells ?? [],
       env = env ?? Environment(),
       catalog = catalog ?? [],
       _tombstones = tombstones ?? {};

  final List<NotebookCell> cells;
  final Environment env;
  final List<NotebookCatalogItem> catalog;
  NotebookFrontmatter frontmatter;
  int _nextMathId;
  int _nextUid;
  final Map<int, CalcValue> _tombstones;

  int get nextMathId => _nextMathId;

  int get nextUid => _nextUid;

  String _allocUid() => 'cell-${_nextUid++}';

  int _allocMathId() => _nextMathId++;

  NotebookCell? cellByUid(String uid) {
    for (final c in cells) {
      if (c.uid == uid) return c;
    }
    return null;
  }

  MathCell? mathCellById(int id) {
    for (final c in cells) {
      if (c is MathCell && c.id == id) return c;
    }
    return null;
  }

  int indexOfUid(String uid) => cells.indexWhere((c) => c.uid == uid);

  /// Looks up a result value for `r[id]` from live [MathCell]s or tombstones.
  CalcValue? lookupResult(int id) => mathCellById(id)?.value ?? _tombstones[id];

  MathCell insertMathCell(
    String source, {
    int? index,
    bool hideInput = false,
    bool silent = false,
    bool pinned = false,
    List<LayoutContainer>? layoutPath,
  }) {
    final cell = MathCell(
      uid: _allocUid(),
      source: source,
      id: _allocMathId(),
      hideInput: hideInput,
      silent: silent,
      pinned: pinned,
      layoutPath: layoutPath,
    );
    final at = index == null ? cells.length : index.clamp(0, cells.length);
    cells.insert(at, cell);
    return cell;
  }

  MarkdownCell insertMarkdownCell(
    String source, {
    int? index,
    List<LayoutContainer>? layoutPath,
  }) {
    final cell = MarkdownCell(
      uid: _allocUid(),
      source: source,
      layoutPath: layoutPath,
    )..refreshReferences();
    final at = index == null ? cells.length : index.clamp(0, cells.length);
    cells.insert(at, cell);
    return cell;
  }

  bool moveCell(String uid, int newIndex) {
    final oldIndex = indexOfUid(uid);
    if (oldIndex < 0) return false;
    final target = newIndex.clamp(0, cells.length - 1);
    if (oldIndex == target) return false;
    final cell = cells.removeAt(oldIndex);
    cells.insert(target, cell);
    return true;
  }

  bool deleteCell(String uid) {
    final idx = indexOfUid(uid);
    if (idx < 0) return false;
    final removed = cells.removeAt(idx);
    if (removed is MathCell) {
      final isReferenced = cells.any(
        (c) => switch (c) {
          MathCell(:final referencedResults) => referencedResults.contains(
            removed.id,
          ),
          MarkdownCell(:final referencedResults) => referencedResults.contains(
            removed.id,
          ),
        },
      );
      if (isReferenced && removed.value != null) {
        _tombstones[removed.id] = removed.value!;
      }
      markDependentsStale(
        changedResultId: removed.id,
        changedSymbol: removed.assignedSymbol ?? removed.definedFunction,
      );
    }
    return true;
  }

  NotebookCell? convertCellType(String uid) {
    final idx = indexOfUid(uid);
    if (idx < 0) return null;
    final current = cells[idx];
    final replacement = switch (current) {
      MathCell(:final source, :final uid, :final layoutPath) => MarkdownCell(
        uid: uid,
        source: source,
        layoutPath: layoutPath,
      )..refreshReferences(),
      MarkdownCell(:final source, :final uid, :final layoutPath) => MathCell(
        uid: uid,
        source: source,
        id: _allocMathId(),
        layoutPath: layoutPath,
      ),
    };
    cells[idx] = replacement;
    return replacement;
  }

  /// Marks downstream [MathCell]s and [MarkdownCell]s stale when a result ID or
  /// symbol changes.
  void markDependentsStale({int? changedResultId, String? changedSymbol}) {
    if (changedResultId == null && changedSymbol == null) return;
    final dirtyResults = <int>{?changedResultId};
    final dirtySymbols = <String>{?changedSymbol};

    var changed = true;
    while (changed) {
      changed = false;
      for (final cell in cells) {
        if (cell is MathCell && !cell.stale) {
          final hit =
              cell.referencedResults.any(dirtyResults.contains) ||
              cell.referencedSymbols.any(dirtySymbols.contains);
          if (hit) {
            cell.stale = true;
            dirtyResults.add(cell.id);
            dirtySymbols.addAll(cell.assignedSymbols);
            dirtySymbols.addAll(cell.definedFunctions);
            changed = true;
          }
        } else if (cell is MarkdownCell && !cell.stale) {
          final hit =
              cell.referencedResults.any(dirtyResults.contains) ||
              cell.referencedSymbols.any(dirtySymbols.contains);
          if (hit) {
            cell.stale = true;
            changed = true;
          }
        }
      }
    }
  }

  /// Exports the notebook as portable Markdown with optional YAML frontmatter,
  /// layout directives (`:::grid`, `:::card`, `:::tabs`, `:::tab`,
  /// `:::details`), and fenced ```` ```math ```` blocks.
  String toMarkdown() {
    final parts = <String>[];
    final frontmatterText = _emitFrontmatter();
    if (frontmatterText != null) {
      parts.add(frontmatterText);
    }

    final openLayout = <LayoutContainer>[];
    for (final cell in cells) {
      final rendered = switch (cell) {
        MarkdownCell(:final source) => source.trim(),
        MathCell(
          :final source,
          :final hideInput,
          :final silent,
          :final pinned,
        ) =>
          () {
            final mods = <String>[
              if (silent) 'silent' else if (hideInput) 'hide',
              if (pinned) 'pin',
            ];
            final info = mods.isEmpty ? 'math' : 'math ${mods.join(' ')}';
            return '```$info\n${source.trim()}\n```';
          }(),
      };
      if (rendered.isEmpty) continue;

      final targetLayout = cell.layoutPath;
      var common = 0;
      while (common < openLayout.length &&
          common < targetLayout.length &&
          openLayout[common] == targetLayout[common]) {
        common++;
      }
      while (openLayout.length > common) {
        openLayout.removeLast();
        parts.add(':::');
      }
      for (var k = common; k < targetLayout.length; k++) {
        final c = targetLayout[k];
        openLayout.add(c);
        parts.add(c.arg.isEmpty ? ':::${c.kind}' : ':::${c.kind} ${c.arg}');
      }
      parts.add(rendered);
    }

    while (openLayout.isNotEmpty) {
      openLayout.removeLast();
      parts.add(':::');
    }
    return parts.join('\n\n');
  }

  /// Replaces the document's cells, frontmatter, and catalog by parsing
  /// portable Markdown with optional YAML frontmatter, layout directives, and
  /// fenced ```` ```math ```` blocks.
  void loadFromMarkdown(String markdown) {
    cells.clear();
    catalog.clear();
    frontmatter = const NotebookFrontmatter();
    _tombstones.clear();
    _nextMathId = 1;
    _nextUid = 1;

    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    var i = _parseFrontmatter(lines);

    final activeLayout = <LayoutContainer>[];
    var nextLayoutId = 1;
    final mdBuf = <String>[];
    var inCodeFence = false;
    var inDisplayMath = false;

    void flushMarkdown() {
      final text = mdBuf.join('\n').trim();
      mdBuf.clear();
      if (text.isNotEmpty) {
        insertMarkdownCell(text, layoutPath: List.of(activeLayout));
      }
    }

    while (i < lines.length) {
      final trimmed = lines[i].trim();
      if (inCodeFence) {
        mdBuf.add(lines[i]);
        if (trimmed.startsWith('```')) {
          inCodeFence = false;
        }
        i++;
        continue;
      }
      if (inDisplayMath) {
        mdBuf.add(lines[i]);
        if (trimmed == r'$$') {
          inDisplayMath = false;
        }
        i++;
        continue;
      }
      final mathFence = _mathFencePattern.firstMatch(trimmed);
      if (mathFence != null) {
        flushMarkdown();
        final rawMods = mathFence.group(1)?.trim() ?? '';
        final modSet = rawMods.isEmpty
            ? const <String>{}
            : rawMods.split(RegExp(r'\s+')).toSet();
        final isSilent = modSet.contains('silent');
        final isHide = isSilent || modSet.contains('hide');
        final isPinned = modSet.contains('pin');
        i++;
        final mathLines = <String>[];
        while (i < lines.length && lines[i].trim() != '```') {
          mathLines.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++; // consume closing ```
        final code = mathLines.join('\n').trim();
        if (code.isNotEmpty) {
          insertMathCell(
            code,
            hideInput: isHide,
            silent: isSilent,
            pinned: isPinned,
            layoutPath: List.of(activeLayout),
          );
        }
        continue;
      }
      final openDir = _openDirectivePattern.firstMatch(trimmed);
      if (openDir != null) {
        flushMarkdown();
        final kind = openDir.group(1)!.toLowerCase();
        final arg = openDir.group(2)?.trim() ?? '';
        if (kind == 'tab' &&
            activeLayout.isNotEmpty &&
            activeLayout.last.kind == 'tab') {
          activeLayout.removeLast();
        }
        activeLayout.add(
          LayoutContainer(id: 'lay-${nextLayoutId++}', kind: kind, arg: arg),
        );
        i++;
        continue;
      }
      if (trimmed == ':::') {
        if (activeLayout.isNotEmpty) {
          flushMarkdown();
          activeLayout.removeLast();
          i++;
          continue;
        }
      }
      if (trimmed.startsWith('```')) {
        inCodeFence = true;
      } else if (trimmed == r'$$') {
        inDisplayMath = true;
      } else if (_atxHeadingPattern.hasMatch(trimmed)) {
        flushMarkdown();
      }
      mdBuf.add(lines[i]);
      i++;
    }
    flushMarkdown();
  }

  String? _emitFrontmatter() {
    if (frontmatter.isDefault && catalog.isEmpty) return null;
    final buf = StringBuffer()..writeln('---');
    if (frontmatter.title != null) {
      buf.writeln('title: ${_yamlString(frontmatter.title!)}');
    }
    if (frontmatter.mode != NotebookMode.notebook) {
      buf.writeln('mode: ${frontmatter.mode.name}');
    }
    if (frontmatter.width != NotebookWidth.editorial) {
      buf.writeln('width: ${frontmatter.width.name}');
    }
    if (frontmatter.sidebar != null) {
      buf.writeln('sidebar: ${frontmatter.sidebar!.name}');
    }
    if (catalog.isNotEmpty) {
      buf.writeln('catalog:');
      for (final item in catalog) {
        buf.writeln('  - title: ${_yamlString(item.title)}');
        if (item.group != 'Presets') {
          buf.writeln('    group: ${_yamlString(item.group)}');
        }
        if (item.formula != null) {
          buf.writeln('    formula: ${_yamlString(item.formula!)}');
        }
        if (item.description != null) {
          buf.writeln('    description: ${_yamlString(item.description!)}');
        }
        if (item.controls.isNotEmpty) {
          buf.writeln('    controls:');
          for (final entry in item.controls.entries) {
            buf.writeln('      ${entry.key}: ${_yamlScalar(entry.value)}');
          }
        }
      }
    }
    buf.write('---');
    return buf.toString();
  }

  int _parseFrontmatter(List<String> lines) {
    if (lines.isEmpty || lines[0].trim() != '---') return 0;
    var endIdx = -1;
    for (var j = 1; j < lines.length; j++) {
      if (lines[j].trim() == '---') {
        endIdx = j;
        break;
      }
    }
    if (endIdx < 0) return 0;

    String? title;
    var mode = NotebookMode.notebook;
    var width = NotebookWidth.editorial;
    NotebookSidebarMode? sidebar;

    var j = 1;
    while (j < endIdx) {
      final raw = lines[j];
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        j++;
        continue;
      }
      if (trimmed == 'catalog:') {
        j++;
        j = _parseYamlCatalog(lines, j, endIdx);
        continue;
      }
      final colon = trimmed.indexOf(':');
      if (colon > 0) {
        final key = trimmed.substring(0, colon).trim();
        final val = _unquoteYaml(trimmed.substring(colon + 1).trim());
        switch (key) {
          case 'title':
            if (val.isNotEmpty) title = val;
          case 'mode':
            mode = NotebookMode.values.firstWhere(
              (m) => m.name == val.toLowerCase(),
              orElse: () => NotebookMode.notebook,
            );
          case 'width':
            width = NotebookWidth.values.firstWhere(
              (w) => w.name == val.toLowerCase(),
              orElse: () => NotebookWidth.editorial,
            );
          case 'sidebar':
            sidebar = NotebookSidebarMode.values
                .cast<NotebookSidebarMode?>()
                .firstWhere(
                  (s) => s?.name == val.toLowerCase(),
                  orElse: () => null,
                );
        }
      }
      j++;
    }

    frontmatter = NotebookFrontmatter(
      title: title,
      mode: mode,
      width: width,
      sidebar: sidebar,
    );
    return endIdx + 1;
  }

  int _parseYamlCatalog(List<String> lines, int start, int endIdx) {
    var j = start;
    Map<String, Object?>? current;
    Map<String, Object?>? currentControls;
    var controlsIndent = -1;

    void flushItem() {
      if (current == null) return;
      final itemTitle = current!['title'] as String?;
      if (itemTitle != null && itemTitle.isNotEmpty) {
        catalog.add(
          NotebookCatalogItem(
            title: itemTitle,
            group: (current!['group'] as String?) ?? 'Presets',
            formula: current!['formula'] as String?,
            description: current!['description'] as String?,
            controls: Map<String, Object?>.of(currentControls ?? const {}),
          ),
        );
      }
      current = null;
      currentControls = null;
      controlsIndent = -1;
    }

    while (j < endIdx) {
      final raw = lines[j];
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        j++;
        continue;
      }
      final indent = raw.length - raw.trimLeft().length;
      if (indent == 0 && !trimmed.startsWith('-')) {
        break;
      }
      if (trimmed.startsWith('- ') || trimmed == '-') {
        flushItem();
        current = <String, Object?>{};
        currentControls = <String, Object?>{};
        controlsIndent = -1;
        final rest = trimmed.length > 1 ? trimmed.substring(1).trim() : '';
        if (rest.isNotEmpty) {
          _applyCatalogField(rest, current!, currentControls!);
        }
        j++;
        continue;
      }
      if (current != null) {
        if (controlsIndent >= 0 && indent >= controlsIndent) {
          final colon = trimmed.indexOf(':');
          if (colon > 0) {
            final k = trimmed.substring(0, colon).trim();
            final rawVal = trimmed.substring(colon + 1).trim();
            currentControls![k] = _parseYamlTypedValue(rawVal);
          }
          j++;
          continue;
        }
        controlsIndent = -1;
        if (trimmed == 'controls:') {
          controlsIndent = indent + 1;
          j++;
          continue;
        }
        _applyCatalogField(trimmed, current!, currentControls!);
      }
      j++;
    }
    flushItem();
    return j;
  }

  static void _applyCatalogField(
    String line,
    Map<String, Object?> item,
    Map<String, Object?> controls,
  ) {
    final colon = line.indexOf(':');
    if (colon <= 0) return;
    final key = line.substring(0, colon).trim();
    final rawVal = line.substring(colon + 1).trim();
    if (key == 'controls') {
      if (rawVal.startsWith('{') && rawVal.endsWith('}')) {
        final inner = rawVal.substring(1, rawVal.length - 1).trim();
        if (inner.isNotEmpty) {
          for (final entry in _splitFlowMapEntries(inner)) {
            final c = entry.indexOf(':');
            if (c <= 0) continue;
            final k = _unquoteYaml(entry.substring(0, c).trim());
            final v = _parseYamlTypedValue(entry.substring(c + 1).trim());
            controls[k] = v;
          }
        }
      }
      return;
    }
    item[key] = _unquoteYaml(rawVal);
  }

  static List<String> _splitFlowMapEntries(String input) {
    final parts = <String>[];
    final buf = StringBuffer();
    String? quote;
    var depth = 0;
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (quote != null) {
        buf.write(ch);
        if (ch == r'\' && quote == '"' && i + 1 < input.length) {
          buf.write(input[++i]);
        } else if (ch == quote) {
          quote = null;
        }
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
        buf.write(ch);
      } else if (ch == '(' || ch == '[' || ch == '{') {
        depth++;
        buf.write(ch);
      } else if (ch == ')' || ch == ']' || ch == '}') {
        if (depth > 0) depth--;
        buf.write(ch);
      } else if (ch == ',' && depth == 0) {
        final s = buf.toString().trim();
        if (s.isNotEmpty) parts.add(s);
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    final tail = buf.toString().trim();
    if (tail.isNotEmpty) parts.add(tail);
    return parts;
  }

  static String _unquoteYaml(String raw) {
    if (raw.length >= 2 && raw.startsWith('"') && raw.endsWith('"')) {
      final inner = raw.substring(1, raw.length - 1);
      final buf = StringBuffer();
      for (var i = 0; i < inner.length; i++) {
        final ch = inner[i];
        if (ch == r'\' && i + 1 < inner.length) {
          final next = inner[++i];
          switch (next) {
            case '"':
              buf.write('"');
            case r'\':
              buf.write(r'\');
            case 'n':
              buf.write('\n');
            case 't':
              buf.write('\t');
            case 'r':
              buf.write('\r');
            default:
              buf
                ..write(r'\')
                ..write(next);
          }
        } else {
          buf.write(ch);
        }
      }
      return buf.toString();
    }
    if (raw.length >= 2 && raw.startsWith("'") && raw.endsWith("'")) {
      return raw.substring(1, raw.length - 1).replaceAll("''", "'");
    }
    return raw;
  }

  static Object? _parseYamlTypedValue(String raw) {
    if (raw.isEmpty || raw == 'null' || raw == '~') return null;
    if ((raw.startsWith('"') && raw.endsWith('"')) ||
        (raw.startsWith("'") && raw.endsWith("'"))) {
      return _unquoteYaml(raw);
    }
    if (raw == 'true') return true;
    if (raw == 'false') return false;
    final asInt = int.tryParse(raw);
    if (asInt != null) return asInt;
    final asDouble = double.tryParse(raw);
    if (asDouble != null && asDouble.isFinite) return asDouble;
    return raw;
  }

  static String _yamlString(String s) {
    final needsQuote =
        s.isEmpty ||
        s != s.trim() ||
        s.contains(':') ||
        s.contains('#') ||
        s.contains('\n') ||
        s.contains('\r') ||
        s.contains('\t') ||
        s.contains(r'\') ||
        s.contains('"') ||
        s.contains("'") ||
        s.startsWith('{') ||
        s.startsWith('[') ||
        s.startsWith('-') ||
        s == 'true' ||
        s == 'false' ||
        s == 'null' ||
        s == '~' ||
        num.tryParse(s) != null;
    if (!needsQuote) return s;
    final escaped = s
        .replaceAll(r'\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('\n', r'\n')
        .replaceAll('\r', r'\r')
        .replaceAll('\t', r'\t');
    return '"$escaped"';
  }

  static String _yamlScalar(Object? v) => switch (v) {
    null => 'null',
    bool() || num() => '$v',
    _ => _yamlString('$v'),
  };

  /// Computes variable-to-cell UID references for variables whose runtime
  /// value is already stored on a [MathCell], avoiding duplicate serialization.
  Map<String, String> _computeVarRefs() {
    final varRefs = <String, String>{};
    for (final c in cells) {
      if (c is! MathCell || c.value == null) continue;
      final cellVal = c.value!;
      for (final sym in c.assignedSymbols) {
        final envVal = env.variables[sym];
        if (envVal == null) continue;
        if (identical(cellVal, envVal)) {
          varRefs[sym] = c.uid;
        } else if (cellVal case ControlValue(:final unwrapped)
            when identical(unwrapped, envVal)) {
          varRefs[sym] = c.uid;
        }
      }
    }
    return varRefs;
  }

  /// Serializes an incremental delta containing only [changedUids], environment
  /// updates, and optional `cellOrder` when cells were inserted or reordered.
  Map<String, Object?> toDeltaJson(
    Set<String> changedUids, {
    bool includeOrder = false,
  }) {
    final varRefs = _computeVarRefs();
    return {
      'nextMathId': _nextMathId,
      'nextUid': _nextUid,
      'changedCells': [
        for (final c in cells)
          if (changedUids.contains(c.uid)) c.toJson(),
      ],
      if (includeOrder) 'cellOrder': [for (final c in cells) c.uid],
      'env': env.toJson(omitVariables: varRefs.keys.toSet()),
      if (varRefs.isNotEmpty) 'varRefs': varRefs,
    };
  }

  /// Applies an incremental delta generated by [toDeltaJson] in-place.
  void applyDelta(Map<String, Object?> delta) {
    _nextMathId = (delta['nextMathId'] as num?)?.toInt() ?? _nextMathId;
    _nextUid = (delta['nextUid'] as num?)?.toInt() ?? _nextUid;

    final byUid = <String, NotebookCell>{for (final c in cells) c.uid: c};
    final rawChanged = delta['changedCells'] as List<Object?>? ?? const [];
    for (final raw in rawChanged) {
      final map = (raw! as Map).cast<String, Object?>();
      final cell = map['kind'] == 'markdown'
          ? MarkdownCell.fromJson(map)
          : MathCell.fromJson(map);
      final idx = indexOfUid(cell.uid);
      if (idx >= 0) {
        cells[idx] = cell;
      } else {
        cells.add(cell);
      }
      byUid[cell.uid] = cell;
    }

    final rawOrder = delta['cellOrder'] as List<Object?>?;
    if (rawOrder != null) {
      final ordered = <NotebookCell>[];
      for (final rawUid in rawOrder) {
        final c = byUid[rawUid! as String];
        if (c != null) ordered.add(c);
      }
      cells
        ..clear()
        ..addAll(ordered);
    }

    final rawEnv = delta['env'] as Map<String, Object?>?;
    if (rawEnv != null) {
      final loaded = Environment.fromJson(rawEnv);
      env.variables
        ..clear()
        ..addAll(loaded.variables);
      env.functions
        ..clear()
        ..addAll(loaded.functions);
      env.settings = loaded.settings;
    }

    final rawVarRefs = delta['varRefs'] as Map<String, Object?>?;
    if (rawVarRefs != null) {
      for (final entry in rawVarRefs.entries) {
        final cell = cellByUid(entry.value! as String);
        if (cell is MathCell && cell.value != null) {
          final v = cell.value!;
          env.variables[entry.key] = v is ControlValue ? v.unwrapped : v;
        }
      }
    }
  }

  /// Applies a single streamed cell update during progressive evaluation.
  void applyCellProgress(Map<String, Object?> cellJson) {
    final cell = cellJson['kind'] == 'markdown'
        ? MarkdownCell.fromJson(cellJson)
        : MathCell.fromJson(cellJson);
    final idx = indexOfUid(cell.uid);
    if (idx >= 0) {
      cells[idx] = cell;
    }
  }

  Map<String, Object?> toJson() {
    // Avoid duplicating values already serialized on a MathCell.
    final varRefs = _computeVarRefs();
    return {
      'version': 1,
      'nextMathId': _nextMathId,
      'nextUid': _nextUid,
      if (!frontmatter.isDefault) 'frontmatter': frontmatter.toJson(),
      'cells': [for (final c in cells) c.toJson()],
      'tombstones': {
        for (final entry in _tombstones.entries)
          entry.key.toString(): valueToJson(entry.value),
      },
      'env': env.toJson(omitVariables: varRefs.keys.toSet()),
      if (varRefs.isNotEmpty) 'varRefs': varRefs,
      if (catalog.isNotEmpty)
        'catalog': [for (final item in catalog) item.toJson()],
    };
  }

  void loadFromJson(Map<String, Object?> json) {
    cells.clear();
    catalog.clear();
    _tombstones.clear();
    _nextMathId = (json['nextMathId'] as num?)?.toInt() ?? 1;
    _nextUid = (json['nextUid'] as num?)?.toInt() ?? 1;
    final rawFm = json['frontmatter'] as Map<String, Object?>?;
    frontmatter = rawFm != null
        ? NotebookFrontmatter.fromJson(rawFm)
        : const NotebookFrontmatter();

    final rawCells = json['cells'] as List<Object?>? ?? const [];
    for (final raw in rawCells) {
      final map = raw! as Map<String, Object?>;
      final kind = map['kind'] as String?;
      if (kind == 'markdown') {
        cells.add(MarkdownCell.fromJson(map));
      } else {
        cells.add(MathCell.fromJson(map));
      }
    }

    final rawTombs = json['tombstones'] as Map<String, Object?>? ?? const {};
    for (final entry in rawTombs.entries) {
      _tombstones[int.parse(entry.key)] = valueFromJson(
        entry.value! as Map<String, Object?>,
      );
    }

    final rawEnv = json['env'] as Map<String, Object?>?;
    if (rawEnv != null) {
      final loaded = Environment.fromJson(rawEnv);
      env.variables
        ..clear()
        ..addAll(loaded.variables);
      env.functions
        ..clear()
        ..addAll(loaded.functions);
      env.settings = loaded.settings;
    }

    final rawVarRefs = json['varRefs'] as Map<String, Object?>?;
    if (rawVarRefs != null) {
      for (final entry in rawVarRefs.entries) {
        final cell = cellByUid(entry.value! as String);
        if (cell is MathCell && cell.value != null) {
          final v = cell.value!;
          env.variables[entry.key] = v is ControlValue ? v.unwrapped : v;
        }
      }
    }

    final rawCatalog = json['catalog'] as List<Object?>?;
    if (rawCatalog != null) {
      for (final item in rawCatalog) {
        catalog.add(
          NotebookCatalogItem.fromJson((item! as Map).cast<String, Object?>()),
        );
      }
    }
  }

  static final RegExp _atxHeadingPattern = RegExp(r'^#{1,6}\s+');
  static final RegExp _mathFencePattern = RegExp(r'^```math(?:\s+(.*))?$');
  static final RegExp _openDirectivePattern = RegExp(
    r'^:::\s*(grid|card|tabs|tab|details)(?:\s+(.*))?$',
    caseSensitive: false,
  );
}
