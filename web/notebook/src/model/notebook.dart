import 'package:data/symbolic.dart';

import '../language/markdown.dart';
import 'environment.dart';
import 'serialization.dart';
import 'value.dart';

/// Base class for ordered cells in a [NotebookDocument].
sealed class NotebookCell {
  new({required this.uid, required this.source});

  final String uid;
  String source;

  Map<String, Object?> toJson();
}

/// Prose Markdown cell with live `$...$` MathML and `{{...}}` interpolations.
final class MarkdownCell extends NotebookCell {
  new({
    required super.uid,
    required super.source,
    this.referencedResults = const {},
    this.referencedSymbols = const {},
    Map<String, CalcValue>? interpolatedValues,
    this.stale = false,
  }) : interpolatedValues = interpolatedValues ?? {};

  factory fromJson(Map<String, Object?> json) {
    final rawInterp =
        json['interpolatedValues'] as Map<String, Object?>? ?? const {};
    return MarkdownCell(
      uid: json['uid']! as String,
      source: json['source']! as String,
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
    return MathCell(
      uid: json['uid']! as String,
      source: json['source']! as String,
      id: (json['id']! as num).toInt(),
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
/// dependency staleness, and JSON/Markdown serialization.
final class NotebookDocument {
  new({
    List<NotebookCell>? cells,
    Environment? env,
    List<NotebookCatalogItem>? catalog,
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
  int _nextMathId;
  int _nextUid;
  final Map<int, CalcValue> _tombstones;

  int get nextMathId => _nextMathId;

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
  }) {
    final cell = MathCell(
      uid: _allocUid(),
      source: source,
      id: _allocMathId(),
      hideInput: hideInput,
      silent: silent,
    );
    final at = index == null ? cells.length : index.clamp(0, cells.length);
    cells.insert(at, cell);
    return cell;
  }

  MarkdownCell insertMarkdownCell(String source, {int? index}) {
    final cell = MarkdownCell(uid: _allocUid(), source: source)
      ..refreshReferences();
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
      MathCell(:final source, :final uid) => MarkdownCell(
        uid: uid,
        source: source,
      )..refreshReferences(),
      MarkdownCell(:final source, :final uid) => MathCell(
        uid: uid,
        source: source,
        id: _allocMathId(),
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

  /// Exports the notebook as portable Markdown with fenced ```` ```math ````
  /// blocks.
  String toMarkdown() {
    final parts = <String>[];
    for (final cell in cells) {
      switch (cell) {
        case MarkdownCell(:final source):
          final trimmed = source.trim();
          if (trimmed.isNotEmpty) parts.add(trimmed);
        case MathCell(:final source, :final hideInput, :final silent):
          final mods = <String>[
            if (silent) 'silent' else if (hideInput) 'hide',
          ];
          final info = mods.isEmpty ? 'math' : 'math ${mods.join(' ')}';
          parts.add('```$info\n${source.trim()}\n```');
      }
    }
    return parts.join('\n\n');
  }

  /// Replaces the document's cells by parsing portable Markdown with fenced
  /// ```` ```math ```` blocks.
  void loadFromMarkdown(String markdown) {
    cells.clear();
    _tombstones.clear();
    _nextMathId = 1;
    _nextUid = 1;

    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    final mdBuf = <String>[];
    var inCodeFence = false;
    var inDisplayMath = false;

    void flushMarkdown() {
      final text = mdBuf.join('\n').trim();
      mdBuf.clear();
      if (text.isNotEmpty) {
        insertMarkdownCell(text);
      }
    }

    var i = 0;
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
        i++;
        final mathLines = <String>[];
        while (i < lines.length && lines[i].trim() != '```') {
          mathLines.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++; // consume closing ```
        final code = mathLines.join('\n').trim();
        if (code.isNotEmpty) {
          insertMathCell(code, hideInput: isHide, silent: isSilent);
        }
        continue;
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

  Map<String, Object?> toJson() {
    // Avoid duplicating values already serialized on a MathCell.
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
    return {
      'version': 1,
      'nextMathId': _nextMathId,
      'nextUid': _nextUid,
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
}
