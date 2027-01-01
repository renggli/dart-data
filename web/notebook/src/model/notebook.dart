import 'package:data/symbolic.dart';

import '../language/markdown.dart';
import 'environment.dart';
import 'serialization.dart';
import 'value.dart';

/// Presentation mode of a [NotebookDocument].
enum NotebookMode { notebook, presentation }

/// Content column width of a [NotebookDocument].
enum NotebookWidth { editorial, wide }

/// Document-level metadata and presentation settings synced with Settings.
final class NotebookFrontmatter {
  const new({
    this.title,
    this.description,
    this.author,
    this.mode = NotebookMode.notebook,
    this.width = NotebookWidth.editorial,
  });

  factory fromJson(Map<String, Object?> json) => NotebookFrontmatter(
    title: _normalizeOptionalString(json['title'] as String?),
    description: _normalizeOptionalString(json['description'] as String?),
    author: _normalizeOptionalString(json['author'] as String?),
    mode: NotebookMode.values.firstWhere(
      (m) => m.name == json['mode'],
      orElse: () => NotebookMode.notebook,
    ),
    width: NotebookWidth.values.firstWhere(
      (w) => w.name == json['width'],
      orElse: () => NotebookWidth.editorial,
    ),
  );

  static const Object _unset = Object();

  final String? title;
  final String? description;
  final String? author;
  final NotebookMode mode;
  final NotebookWidth width;

  NotebookFrontmatter copyWith({
    Object? title = _unset,
    Object? description = _unset,
    Object? author = _unset,
    NotebookMode? mode,
    NotebookWidth? width,
  }) => NotebookFrontmatter(
    title: identical(title, _unset) ? this.title : title as String?,
    description: identical(description, _unset)
        ? this.description
        : description as String?,
    author: identical(author, _unset) ? this.author : author as String?,
    mode: mode ?? this.mode,
    width: width ?? this.width,
  );

  bool get isDefault =>
      title == null &&
      description == null &&
      author == null &&
      mode == NotebookMode.notebook &&
      width == NotebookWidth.editorial;

  Map<String, Object?> toJson() => {
    if (title != null) 'title': title,
    if (description != null) 'description': description,
    if (author != null) 'author': author,
    if (mode != NotebookMode.notebook) 'mode': mode.name,
    if (width != NotebookWidth.editorial) 'width': width.name,
  };

  @override
  bool operator ==(Object other) =>
      other is NotebookFrontmatter &&
      title == other.title &&
      description == other.description &&
      author == other.author &&
      mode == other.mode &&
      width == other.width;

  @override
  int get hashCode => Object.hash(title, description, author, mode, width);

  static String? _normalizeOptionalString(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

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
    this.hideCode = false,
    this.hideOutput = false,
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
      hideCode: json['hideCode'] as bool? ?? false,
      hideOutput: json['hideOutput'] as bool? ?? false,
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
  bool hideCode;
  bool hideOutput;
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
    if (hideCode) 'hideCode': true,
    if (hideOutput) 'hideOutput': true,
    if (pinned) 'pinned': true,
  };
}

/// Ordered heterogeneous notebook document managing cells, result IDs,
/// dependency staleness, layout directives, and JSON/Markdown serialization.
final class NotebookDocument {
  new({
    List<NotebookCell>? cells,
    Environment? env,
    this.frontmatter = const NotebookFrontmatter(),
    this._nextMathId = 1,
    this._nextUid = 1,
    Map<int, CalcValue>? tombstones,
  }) : cells = cells ?? [],
       env = env ?? Environment(),
       _tombstones = tombstones ?? {};

  final List<NotebookCell> cells;
  final Environment env;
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
    bool hideCode = false,
    bool hideOutput = false,
    bool pinned = false,
  }) {
    final cell = MathCell(
      uid: _allocUid(),
      source: source,
      id: _allocMathId(),
      hideCode: hideCode,
      hideOutput: hideOutput,
      pinned: pinned,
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

  /// Exports the notebook as portable Markdown with optional minimal
  /// frontmatter (`mode`, `width`) and fenced ```` ```math ```` blocks.
  String toMarkdown() {
    final parts = <String>[];
    final frontmatterText = _emitFrontmatter();
    if (frontmatterText != null) {
      parts.add(frontmatterText);
    }

    for (final cell in cells) {
      final rendered = switch (cell) {
        MarkdownCell(:final source) => source.trim(),
        MathCell(
          :final source,
          :final hideCode,
          :final hideOutput,
          :final pinned,
        ) =>
          () {
            final mods = <String>[
              if (hideCode) 'hide-code',
              if (hideOutput) 'hide-output',
              if (pinned) 'pin',
            ];
            final info = mods.isEmpty ? 'math' : 'math ${mods.join(' ')}';
            return '```$info\n${source.trim()}\n```';
          }(),
      };
      if (rendered.isEmpty) continue;
      parts.add(rendered);
    }

    return parts.join('\n\n');
  }

  /// Replaces the document's cells and frontmatter by parsing portable
  /// Markdown with optional minimal frontmatter (`mode`, `width`) and fenced
  /// ```` ```math ```` blocks.
  void loadFromMarkdown(String markdown) {
    cells.clear();
    frontmatter = const NotebookFrontmatter();
    env.settings = const NotebookSettings();
    _tombstones.clear();
    _nextMathId = 1;
    _nextUid = 1;

    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    var i = _parseFrontmatter(lines);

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
        final isHideCode = modSet.contains('hide-code');
        final isHideOutput = modSet.contains('hide-output');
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
            hideCode: isHideCode,
            hideOutput: isHideOutput,
            pinned: isPinned,
          );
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

  String? _emitFrontmatter() {
    const defaults = NotebookSettings();
    final s = env.settings;
    final timeoutSec = (s.timeoutMs / 1000).round();
    final hasSettings =
        s.domain != defaults.domain ||
        s.digits != defaults.digits ||
        s.complexDisplay != defaults.complexDisplay ||
        timeoutSec != (defaults.timeoutMs / 1000).round() ||
        s.autoSimplify != defaults.autoSimplify ||
        s.approxMode != defaults.approxMode ||
        s.implicitMultiplication != defaults.implicitMultiplication;
    if (frontmatter.isDefault && !hasSettings) return null;
    final buf = StringBuffer()..writeln('---');
    if (frontmatter.title != null) {
      buf.writeln('title: ${_formatYamlScalar(frontmatter.title!)}');
    }
    if (frontmatter.description != null) {
      buf.writeln(
        'description: ${_formatYamlScalar(frontmatter.description!)}',
      );
    }
    if (frontmatter.author != null) {
      buf.writeln('author: ${_formatYamlScalar(frontmatter.author!)}');
    }
    if (frontmatter.mode != NotebookMode.notebook) {
      buf.writeln('mode: ${frontmatter.mode.name}');
    }
    if (frontmatter.width != NotebookWidth.editorial) {
      buf.writeln('width: ${frontmatter.width.name}');
    }
    if (s.domain != defaults.domain) {
      buf.writeln('domain: ${s.domain.name}');
    }
    if (s.digits != defaults.digits) {
      buf.writeln('digits: ${s.digits}');
    }
    if (s.complexDisplay != defaults.complexDisplay) {
      buf.writeln('complex: ${s.complexDisplay.name}');
    }
    if (timeoutSec != (defaults.timeoutMs / 1000).round()) {
      buf.writeln('timeout: $timeoutSec');
    }
    if (!s.autoSimplify) {
      buf.writeln('autoSimplify: false');
    }
    if (s.approxMode) {
      buf.writeln('approx: true');
    }
    if (!s.implicitMultiplication) {
      buf.writeln('implicitMultiplication: false');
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
    String? description;
    String? author;
    var mode = NotebookMode.notebook;
    var width = NotebookWidth.editorial;
    const defaults = NotebookSettings();
    var domain = defaults.domain;
    var digits = defaults.digits;
    var complexDisplay = defaults.complexDisplay;
    var timeoutMs = defaults.timeoutMs;
    var autoSimplify = defaults.autoSimplify;
    var approxMode = defaults.approxMode;
    var implicitMultiplication = defaults.implicitMultiplication;

    for (var j = 1; j < endIdx; j++) {
      final trimmed = lines[j].trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final colon = trimmed.indexOf(':');
      if (colon <= 0) continue;
      final key = trimmed.substring(0, colon).trim();
      final rawVal = trimmed.substring(colon + 1).trim();
      switch (key) {
        case 'title':
          final parsed = _parseYamlScalar(rawVal).trim();
          title = parsed.isEmpty ? null : parsed;
        case 'description':
          final parsed = _parseYamlScalar(rawVal).trim();
          description = parsed.isEmpty ? null : parsed;
        case 'author':
          final parsed = _parseYamlScalar(rawVal).trim();
          author = parsed.isEmpty ? null : parsed;
        case 'mode':
          final lower = _parseYamlScalar(rawVal).trim().toLowerCase();
          mode = NotebookMode.values.firstWhere(
            (m) => m.name == lower,
            orElse: () => NotebookMode.notebook,
          );
        case 'width':
          final lower = _parseYamlScalar(rawVal).trim().toLowerCase();
          width = NotebookWidth.values.firstWhere(
            (w) => w.name == lower,
            orElse: () => NotebookWidth.editorial,
          );
        case 'domain':
          final lower = _parseYamlScalar(rawVal).trim().toLowerCase();
          domain = VariableDomain.values.firstWhere(
            (d) => d.name == lower,
            orElse: () => domain,
          );
        case 'digits':
          final parsed = int.tryParse(_parseYamlScalar(rawVal).trim());
          if (parsed != null) digits = parsed.clamp(2, 16);
        case 'complex':
          final lower = _parseYamlScalar(rawVal).trim().toLowerCase();
          complexDisplay = ComplexDisplayMode.values.firstWhere(
            (c) => c.name == lower,
            orElse: () => complexDisplay,
          );
        case 'timeout':
          final parsed = int.tryParse(_parseYamlScalar(rawVal).trim());
          if (parsed != null) timeoutMs = parsed.clamp(1, 60) * 1000;
        case 'autoSimplify':
          final parsed = _parseYamlBool(rawVal);
          if (parsed != null) autoSimplify = parsed;
        case 'approx':
          final parsed = _parseYamlBool(rawVal);
          if (parsed != null) approxMode = parsed;
        case 'implicitMultiplication':
          final parsed = _parseYamlBool(rawVal);
          if (parsed != null) implicitMultiplication = parsed;
      }
    }

    frontmatter = NotebookFrontmatter(
      title: title,
      description: description,
      author: author,
      mode: mode,
      width: width,
    );
    env.settings = NotebookSettings(
      domain: domain,
      digits: digits,
      complexDisplay: complexDisplay,
      timeoutMs: timeoutMs,
      autoSimplify: autoSimplify,
      approxMode: approxMode,
      implicitMultiplication: implicitMultiplication,
    );
    return endIdx + 1;
  }

  static bool? _parseYamlBool(String raw) =>
      switch (_parseYamlScalar(raw).trim().toLowerCase()) {
        'true' => true,
        'false' => false,
        _ => null,
      };

  static final RegExp _yamlSafePlainRe = RegExp(
    r'^[A-Za-z0-9][A-Za-z0-9 .,_/+()—–-]*$',
  );

  static String _formatYamlScalar(String value) {
    final normalized = value.replaceAll('\r\n', '\n');
    if (normalized.isNotEmpty &&
        !normalized.contains('\n') &&
        !normalized.contains(':') &&
        !normalized.contains('#') &&
        normalized.trim() == normalized &&
        _yamlSafePlainRe.hasMatch(normalized)) {
      return normalized;
    }
    final escaped = normalized
        .replaceAll(r'\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('\n', r'\n')
        .replaceAll('\t', r'\t');
    return '"$escaped"';
  }

  static String _parseYamlScalar(String raw) {
    if (raw.length >= 2 && raw.startsWith('"') && raw.endsWith('"')) {
      final inner = raw.substring(1, raw.length - 1);
      final buf = StringBuffer();
      for (var i = 0; i < inner.length; i++) {
        final ch = inner[i];
        if (ch == r'\' && i + 1 < inner.length) {
          final next = inner[++i];
          switch (next) {
            case 'n':
              buf.write('\n');
            case 'r':
              buf.write('\r');
            case 't':
              buf.write('\t');
            case '"':
              buf.write('"');
            case r'\':
              buf.write(r'\');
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
    };
  }

  void loadFromJson(Map<String, Object?> json) {
    cells.clear();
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
  }

  static final RegExp _atxHeadingPattern = RegExp(r'^#{1,6}\s+');
  static final RegExp _mathFencePattern = RegExp(r'^```math(?:\s+(.*))?$');
}
