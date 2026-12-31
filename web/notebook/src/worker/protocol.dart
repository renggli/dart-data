import 'package:data/symbolic.dart';

import '../engine/evaluator.dart';
import '../language/markdown.dart';
import '../model/environment.dart';
import '../model/notebook.dart';
import '../model/value.dart';

/// Pure-Dart request/response dispatcher for the notebook worker and tests.
final class WorkerDispatcher {
  new({NotebookDocument? document})
    : document = document ?? NotebookDocument() {
    _evaluator = NotebookEvaluator(env: this.document.env);
  }

  final NotebookDocument document;
  late final NotebookEvaluator _evaluator;
  final List<Map<String, Object?>> _undoStack = [];
  final List<Map<String, Object?>> _redoStack = [];

  static const int _maxHistory = 50;

  /// Dispatches a JSON request map `{id, type, ...}` and returns a response map
  /// `{id, ok, ...}`.
  ///
  /// When [onProgress] is provided, long-running multi-cell operations
  /// (`importMarkdown`, `recomputeAll`) stream per-cell progress events before
  /// returning the final response.
  Map<String, Object?> handle(
    Map<String, Object?> request, {
    void Function(Map<String, Object?> event)? onProgress,
  }) {
    final reqId = request['id'];
    final type = request['type']! as String;

    try {
      final payload = switch (type) {
        'evalCell' => _handleEvalCell(request),
        'updateControl' => _handleUpdateControl(request),
        'updateControls' => _handleUpdateControls(request),
        'insertMarkdown' => _handleInsertMarkdown(request),
        'updateMarkdown' => _handleUpdateMarkdown(request),
        'moveCell' => _handleMoveCell(request),
        'deleteCell' => _handleDeleteCell(request),
        'convertCell' => _handleConvertCell(request),
        'recomputeStale' => _handleRecomputeStale(),
        'recomputeAll' => _handleRecomputeAll(reqId, onProgress: onProgress),
        'importMarkdown' => _handleImportMarkdown(
          request,
          reqId,
          onProgress: onProgress,
        ),
        'exportMarkdown' => {'markdown': document.toMarkdown()},
        'loadSnapshot' => _handleLoadSnapshot(request),
        'getSnapshot' => _snapshotPayload(),
        'undo' => _handleUndo(),
        'redo' => _handleRedo(),
        'updateSettings' => _handleUpdateSettings(request),
        'clearSession' => _handleClearSession(),
        _ => throw FormatException('Unknown worker request type: $type'),
      };
      return {'id': reqId, 'ok': true, ...payload};
    } on Object catch (e) {
      return {'id': reqId, 'ok': false, 'error': '$e'};
    }
  }

  void _pushUndo() {
    _undoStack.add(document.toJson());
    if (_undoStack.length > _maxHistory) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  Map<String, Object?> _snapshotPayload() => {
    'snapshot': document.toJson(),
    'canUndo': _undoStack.isNotEmpty,
    'canRedo': _redoStack.isNotEmpty,
  };

  Map<String, Object?> _deltaPayload(
    Set<String> changedUids, {
    bool includeOrder = false,
  }) => {
    'delta': document.toDeltaJson(changedUids, includeOrder: includeOrder),
    'canUndo': _undoStack.isNotEmpty,
    'canRedo': _redoStack.isNotEmpty,
  };

  Map<String, Object?> _handleEvalCell(Map<String, Object?> req) {
    _pushUndo();
    final source = req['source']! as String;
    final uid = req['uid'] as String?;
    final index = (req['index'] as num?)?.toInt();
    final forceApprox = req['forceApprox'] as bool? ?? false;

    MathCell cell;
    var inserted = false;
    var removedSymbols = <String>{};
    var removedFunctions = <String>{};
    if (uid != null && document.cellByUid(uid) is MathCell) {
      cell = document.cellByUid(uid)! as MathCell;
      removedSymbols = Set<String>.of(cell.assignedSymbols);
      removedFunctions = Set<String>.of(cell.definedFunctions);
      cell.source = source;
    } else {
      cell = document.insertMathCell(source, index: index);
      inserted = true;
    }

    final assumptionsChanged = _evaluateMathCell(
      cell,
      forceApprox: forceApprox,
    );

    removedSymbols = removedSymbols.difference(cell.assignedSymbols);
    removedFunctions = removedFunctions.difference(cell.definedFunctions);
    _removeOrphanedBindings(removedSymbols, removedFunctions);

    final changedUids = _propagateDependents(
      origin: cell,
      extraChangedSymbols: {...removedSymbols, ...removedFunctions},
      assumptionsChanged: assumptionsChanged,
    )..add(cell.uid);
    return {
      'evaluatedUid': cell.uid,
      ..._deltaPayload(changedUids, includeOrder: inserted),
    };
  }

  Map<String, Object?> _handleUpdateControl(Map<String, Object?> req) {
    final recordUndo = req['recordUndo'] as bool? ?? false;
    if (recordUndo) {
      _pushUndo();
    }
    final uid = req['uid']! as String;
    final key = req['key']! as String;
    final value = req['value'];
    final cell = document.cellByUid(uid);
    if (cell is! MathCell) return _deltaPayload(const {});

    if (value == null) {
      cell.controlValues.remove(key);
    } else {
      cell.controlValues[key] = value;
    }

    final assumptionsChanged = _evaluateMathCell(cell);
    final changedUids = _propagateDependents(
      origin: cell,
      assumptionsChanged: assumptionsChanged,
    )..add(cell.uid);
    return _deltaPayload(changedUids);
  }

  Map<String, Object?> _handleUpdateControls(Map<String, Object?> req) {
    final recordUndo = req['recordUndo'] as bool? ?? true;
    if (recordUndo) {
      _pushUndo();
    }
    final rawUpdates = req['updates'] as List<Object?>? ?? const [];
    if (rawUpdates.isEmpty) return _deltaPayload(const {});

    final touchedCells = <MathCell>{};
    final explicitKeysByUid = <String, Set<String>>{};
    for (final raw in rawUpdates) {
      final map = (raw! as Map).cast<String, Object?>();
      final uid = map['uid'] as String?;
      final key = map['key']! as String;
      final value = map['value'];
      MathCell? target;
      if (uid != null) {
        final cell = document.cellByUid(uid);
        if (cell is MathCell) target = cell;
      } else {
        target = _findControlCellByKey(key);
      }
      if (target == null) continue;
      if (value == null) {
        target.controlValues.remove(key);
      } else {
        target.controlValues[key] = value;
      }
      explicitKeysByUid.putIfAbsent(target.uid, () => <String>{}).add(key);
      touchedCells.add(target);
    }

    if (touchedCells.isEmpty) return _deltaPayload(const {});

    // Evaluate all touched cells and their dependents in topological order so
    // intermediate cells between two updated control cells run before the
    // downstream control cell (preserving explicit overrides without premature
    // pruning or stale bounds).
    final changedUids = _propagateDependents(
      forcedUids: {for (final c in touchedCells) c.uid},
      explicitControlKeysByUid: explicitKeysByUid,
    );
    return _deltaPayload(changedUids);
  }

  MathCell? _findControlCellByKey(String key) {
    for (final c in document.cells) {
      if (c is! MathCell) continue;
      final v = c.value;
      if (v is ControlValue && (v.key == key || v.symbol == key)) return c;
      if (v is ControlGroupValue &&
          v.controls.any((ctrl) => ctrl.key == key || ctrl.symbol == key)) {
        return c;
      }
      if (c.assignedSymbols.contains(key)) return c;
    }
    return null;
  }

  Map<String, String> _extractSliderLabels(CalcValue? value) {
    final labels = <String, String>{};
    if (value case final SliderValue s) {
      labels[s.key] = s.label ?? s.symbol ?? s.key;
    } else if (value case ControlGroupValue(:final controls)) {
      for (final ctrl in controls) {
        if (ctrl is SliderValue) {
          labels[ctrl.key] = ctrl.label ?? ctrl.symbol ?? ctrl.key;
        }
      }
    }
    return labels;
  }

  bool _evaluateMathCell(
    MathCell cell, {
    bool forceApprox = false,
    bool resetRelabeledSliders = false,
    Set<String> keepOverrideKeys = const {},
  }) {
    final prevAssumptions = document.env.settings.toAssumptions();
    final prevCellVars = Map<String, VariableAssumption>.of(
      cell.assumedVariables,
    );
    final prevCellRels = List<Relational>.of(cell.assumedRelations);
    final prevSliderLabels =
        resetRelabeledSliders && cell.controlValues.isNotEmpty
        ? _extractSliderLabels(cell.value)
        : const <String, String>{};

    var res = _evaluator.evaluate(
      cell.source,
      lookupResult: document.lookupResult,
      forceApprox: forceApprox,
      currentMathId: cell.id,
      controlOverrides: cell.controlValues,
    );

    if (resetRelabeledSliders && prevSliderLabels.isNotEmpty) {
      final nextSliderLabels = _extractSliderLabels(res.value);
      final staleSliderKeys = <String>[];
      for (final entry in nextSliderLabels.entries) {
        final key = entry.key;
        if (keepOverrideKeys.contains(key)) continue;
        if (!cell.controlValues.containsKey(key)) continue;
        final prevLabel = prevSliderLabels[key];
        if (prevLabel != null && prevLabel != entry.value) {
          staleSliderKeys.add(key);
        }
      }
      if (staleSliderKeys.isNotEmpty) {
        for (final key in staleSliderKeys) {
          cell.controlValues.remove(key);
        }
        res = _evaluator.evaluate(
          cell.source,
          lookupResult: document.lookupResult,
          forceApprox: forceApprox,
          currentMathId: cell.id,
          controlOverrides: cell.controlValues,
        );
      }
    }

    cell
      ..value = res.value
      ..assignedSymbols = res.assignedSymbols
      ..definedFunctions = res.definedFunctions
      ..assumedVariables = res.assumedVariables
      ..assumedRelations = res.assumedRelations
      ..preserveForm = res.preserveForm
      ..referencedResults = res.referencedResults
      ..referencedSymbols = res.referencedSymbols
      ..stale = false;

    _pruneControlOverrides(cell);

    final removedVars = {
      for (final k in prevCellVars.keys)
        if (!cell.assumedVariables.containsKey(k)) k,
    };
    final touchedVars = {...removedVars, ...cell.assumedVariables.keys};
    final removedRels = [
      for (final r in prevCellRels)
        if (!cell.assumedRelations.contains(r)) r,
    ];
    final addedRels = [
      for (final r in cell.assumedRelations)
        if (!prevCellRels.contains(r)) r,
    ];
    if (touchedVars.isNotEmpty ||
        removedRels.isNotEmpty ||
        addedRels.isNotEmpty) {
      _syncCellAssumptions(
        touchedVars: touchedVars,
        removedRelations: removedRels,
        addedRelations: addedRels,
      );
    }
    return prevAssumptions != document.env.settings.toAssumptions();
  }

  bool _syncCellAssumptions({
    Set<String> touchedVars = const {},
    List<Relational> removedRelations = const [],
    List<Relational> addedRelations = const [],
  }) {
    if (touchedVars.isEmpty &&
        removedRelations.isEmpty &&
        addedRelations.isEmpty) {
      return false;
    }
    final prevAssumptions = document.env.settings.toAssumptions();
    var nextVars = document.env.settings.variableAssumptions;
    if (touchedVars.isNotEmpty) {
      final map = Map<String, VariableAssumption>.of(nextVars);
      for (final v in touchedVars) {
        map.remove(v);
      }
      for (final c in document.cells) {
        if (c is MathCell && c.assumedVariables.isNotEmpty) {
          for (final entry in c.assumedVariables.entries) {
            if (touchedVars.contains(entry.key)) {
              map[entry.key] = entry.value;
            }
          }
        }
      }
      nextVars = map;
    }
    var nextRels = document.env.settings.assumedRelations;
    if (removedRelations.isNotEmpty || addedRelations.isNotEmpty) {
      final rels = List<Relational>.of(nextRels);
      for (final rel in removedRelations) {
        final stillOwned = document.cells.any(
          (c) => c is MathCell && c.assumedRelations.contains(rel),
        );
        if (!stillOwned) {
          rels.remove(rel);
        }
      }
      for (final rel in addedRelations) {
        if (!rels.contains(rel)) rels.add(rel);
      }
      nextRels = rels;
    }
    document.env.settings = document.env.settings.copyWith(
      variableAssumptions: nextVars,
      assumedRelations: nextRels,
    );
    return prevAssumptions != document.env.settings.toAssumptions();
  }

  void _pruneControlOverrides(MathCell cell) {
    if (cell.controlValues.isEmpty) return;
    final activeKeys = switch (cell.value) {
      ControlValue(:final key) => {key},
      ControlGroupValue(:final controls) => {for (final c in controls) c.key},
      _ => const <String>{},
    };
    if (activeKeys.isEmpty) {
      cell.controlValues.clear();
    } else {
      cell.controlValues.removeWhere((k, _) => !activeKeys.contains(k));
    }
  }

  void _removeOrphanedBindings(
    Set<String> candidateSymbols,
    Set<String> candidateFunctions,
  ) {
    if (candidateSymbols.isEmpty && candidateFunctions.isEmpty) return;
    final definedSymbols = <String>{};
    final definedFunctions = <String>{};
    for (final c in document.cells) {
      if (c is MathCell) {
        definedSymbols.addAll(c.assignedSymbols);
        definedFunctions.addAll(c.definedFunctions);
      }
    }
    for (final s in candidateSymbols) {
      if (!definedSymbols.contains(s)) {
        document.env.variables.remove(s);
      }
    }
    for (final f in candidateFunctions) {
      if (!definedFunctions.contains(f)) {
        document.env.functions.remove(f);
      }
    }
  }

  /// Propagates updates across downstream [MathCell]s in loop-free topological
  /// order, flagging circular dependencies cleanly with [ErrorValue].
  ///
  /// Returns the set of cell UIDs modified during propagation.
  Set<String> _propagateDependents({
    MathCell? origin,
    List<MathCell> origins = const [],
    Set<String> forcedUids = const {},
    Map<String, Set<String>> explicitControlKeysByUid = const {},
    Set<String> extraChangedSymbols = const {},
    Set<int> extraChangedResults = const {},
    bool assumptionsChanged = false,
  }) {
    final modifiedUids = <String>{};
    final originList = <MathCell>[?origin, ...origins];
    final originUids = {for (final o in originList) o.uid};
    final changedResults = <int>{
      ...extraChangedResults,
      for (final o in originList) o.id,
    };
    final changedSymbols = <String>{
      ...extraChangedSymbols,
      for (final o in originList) ...o.assignedSymbols,
      for (final o in originList) ...o.definedFunctions,
    };

    final mathCells = <MathCell>[
      for (final c in document.cells)
        if (c is MathCell) c,
    ];
    if (mathCells.isEmpty) {
      modifiedUids.addAll(
        _refreshMarkdownCells(
          changedResults: changedResults,
          changedSymbols: changedSymbols,
          assumptionsChanged: assumptionsChanged,
        ),
      );
      return modifiedUids;
    }

    final idxByUid = <String, int>{
      for (var i = 0; i < mathCells.length; i++) mathCells[i].uid: i,
    };
    final byId = <int, MathCell>{for (final c in mathCells) c.id: c};

    MathCell? definingCell(String sym, int consumerIdx) {
      for (var i = consumerIdx - 1; i >= 0; i--) {
        final c = mathCells[i];
        if (c.assignedSymbols.contains(sym) ||
            c.definedFunctions.contains(sym)) {
          return c;
        }
      }
      for (var i = consumerIdx + 1; i < mathCells.length; i++) {
        final c = mathCells[i];
        if (c.assignedSymbols.contains(sym) ||
            c.definedFunctions.contains(sym)) {
          return c;
        }
      }
      return null;
    }

    final depsOf = <String, Set<String>>{
      for (final c in mathCells) c.uid: <String>{},
    };
    final consumersOf = <String, Set<String>>{
      for (final c in mathCells) c.uid: <String>{},
    };

    final selfCycleOrigins = <String>{};
    for (var i = 0; i < mathCells.length; i++) {
      final v = mathCells[i];
      for (final resId in v.referencedResults) {
        final u = byId[resId];
        if (u == null) continue;
        if (u.uid == v.uid) {
          if (originUids.contains(v.uid)) selfCycleOrigins.add(v.uid);
          continue;
        }
        depsOf[v.uid]!.add(u.uid);
        consumersOf[u.uid]!.add(v.uid);
      }
      for (final sym in v.referencedSymbols) {
        final u = definingCell(sym, i);
        if (u == null) continue;
        depsOf[v.uid]!.add(u.uid);
        consumersOf[u.uid]!.add(v.uid);
      }
    }

    final reachable = <String>{};
    final bfs = <String>[];

    void enqueue(String uid) {
      if (reachable.add(uid)) bfs.add(uid);
    }

    for (final uid in selfCycleOrigins) {
      enqueue(uid);
    }
    for (final uid in forcedUids) {
      if (idxByUid.containsKey(uid)) enqueue(uid);
    }
    for (final o in originList) {
      for (final nextUid in consumersOf[o.uid]!) {
        if (!originUids.contains(nextUid)) {
          enqueue(nextUid);
        }
      }
    }
    if (extraChangedSymbols.isNotEmpty || extraChangedResults.isNotEmpty) {
      for (final c in mathCells) {
        if (!originUids.contains(c.uid) &&
            (c.referencedSymbols.any(extraChangedSymbols.contains) ||
                c.referencedResults.any(extraChangedResults.contains))) {
          enqueue(c.uid);
        }
      }
    }
    if (assumptionsChanged) {
      final startIdx = originList.isEmpty
          ? 0
          : originList
                    .map((o) => idxByUid[o.uid]!)
                    .reduce((a, b) => a < b ? a : b) +
                1;
      for (var i = startIdx; i < mathCells.length; i++) {
        if (!originUids.contains(mathCells[i].uid)) {
          enqueue(mathCells[i].uid);
        }
      }
    }

    for (var head = 0; head < bfs.length; head++) {
      final cur = bfs[head];
      for (final nextUid in consumersOf[cur] ?? const <String>{}) {
        enqueue(nextUid);
      }
    }

    if (reachable.isEmpty) {
      modifiedUids.addAll(
        _refreshMarkdownCells(
          changedResults: changedResults,
          changedSymbols: changedSymbols,
          assumptionsChanged: assumptionsChanged,
        ),
      );
      return modifiedUids;
    }

    final inDegree = <String, int>{for (final uid in reachable) uid: 0};
    for (final uid in reachable) {
      for (final dep in depsOf[uid]!) {
        if (dep != uid && reachable.contains(dep)) {
          inDegree[uid] = inDegree[uid]! + 1;
        }
      }
    }

    final cellByUid = <String, MathCell>{for (final c in mathCells) c.uid: c};
    final ready = <String>[
      for (final entry in inDegree.entries)
        if (entry.value == 0) entry.key,
    ]..sort((a, b) => idxByUid[a]!.compareTo(idxByUid[b]!));

    final visited = <String>{};
    int? minAssumeChangedIdx;
    while (ready.isNotEmpty) {
      final uid = ready.removeAt(0);
      visited.add(uid);
      modifiedUids.add(uid);
      final cell = cellByUid[uid]!;
      if (cell.source.trim().isNotEmpty) {
        final prevAssigned = Set<String>.of(cell.assignedSymbols);
        final prevDefined = Set<String>.of(cell.definedFunctions);
        final cellAssumedChanged = _evaluateMathCell(
          cell,
          resetRelabeledSliders: true,
          keepOverrideKeys: explicitControlKeysByUid[uid] ?? const {},
        );
        changedResults.add(cell.id);
        changedSymbols
          ..addAll(prevAssigned)
          ..addAll(prevDefined)
          ..addAll(cell.assignedSymbols)
          ..addAll(cell.definedFunctions);
        if (cellAssumedChanged) {
          final idx = idxByUid[uid]!;
          if (minAssumeChangedIdx == null || idx < minAssumeChangedIdx) {
            minAssumeChangedIdx = idx;
          }
        }
      } else {
        cell.stale = false;
      }
      for (final nextUid in consumersOf[uid]!) {
        if (!reachable.contains(nextUid)) continue;
        final nextDeg = inDegree[nextUid]! - 1;
        inDegree[nextUid] = nextDeg;
        if (nextDeg == 0) {
          ready
            ..add(nextUid)
            ..sort((a, b) => idxByUid[a]!.compareTo(idxByUid[b]!));
        }
      }
    }

    // Any remaining reachable cell could not be ordered topologically (cycle).
    for (final uid in reachable) {
      if (visited.contains(uid)) continue;
      modifiedUids.add(uid);
      final cell = cellByUid[uid]!;
      cell
        ..value = const ErrorValue('Circular dependency detected')
        ..stale = false;
      changedResults.add(cell.id);
      for (final sym in cell.assignedSymbols) {
        document.env.variables[sym] = cell.value!;
        changedSymbols.add(sym);
      }
    }

    // If any propagated cell updated assumptions (e.g. `assume(x, dom)`),
    // re-evaluate downstream math cells in document order under the new
    // assumptions.
    if (minAssumeChangedIdx != null) {
      for (var i = minAssumeChangedIdx + 1; i < mathCells.length; i++) {
        final cell = mathCells[i];
        modifiedUids.add(cell.uid);
        if (cell.source.trim().isNotEmpty) {
          _evaluateMathCell(cell);
          changedResults.add(cell.id);
          changedSymbols
            ..addAll(cell.assignedSymbols)
            ..addAll(cell.definedFunctions);
        } else {
          cell.stale = false;
        }
      }
    }

    modifiedUids.addAll(
      _refreshMarkdownCells(
        changedResults: changedResults,
        changedSymbols: changedSymbols,
        assumptionsChanged: assumptionsChanged || minAssumeChangedIdx != null,
      ),
    );
    return modifiedUids;
  }

  Set<String> _refreshMarkdownCells({
    bool all = false,
    Set<int> changedResults = const {},
    Set<String> changedSymbols = const {},
    bool assumptionsChanged = false,
  }) {
    final refreshed = <String>{};
    final userFnNames = document.env.functions.keys.toSet();
    for (final c in document.cells) {
      if (c is! MarkdownCell) continue;
      if (!all) {
        final hasInterp =
            c.referencedResults.isNotEmpty ||
            c.referencedSymbols.isNotEmpty ||
            c.interpolatedValues.isNotEmpty;
        if (!hasInterp && !c.stale) continue;
        final needsRefresh =
            c.stale ||
            assumptionsChanged ||
            c.referencedResults.any(changedResults.contains) ||
            c.referencedSymbols.any(changedSymbols.contains) ||
            (changedSymbols.isNotEmpty &&
                c.referencedSymbols.any(userFnNames.contains));
        if (!needsRefresh) continue;
      }
      _refreshMarkdownCell(c);
      refreshed.add(c.uid);
    }
    return refreshed;
  }

  void _refreshMarkdownCell(MarkdownCell cell) {
    cell
      ..refreshReferences()
      ..stale = false;
    final next = <String, CalcValue>{};
    for (final target in MarkdownParser.extractInterpolations(cell.source)) {
      final val = NotebookEvaluator.evaluateInterpolation(
        target,
        document,
        registry: _evaluator.registry,
      );
      if (val != null) next[target] = val;
    }
    cell.interpolatedValues = next;
  }

  Map<String, Object?> _handleInsertMarkdown(Map<String, Object?> req) {
    _pushUndo();
    final source = req['source'] as String? ?? '';
    final index = (req['index'] as num?)?.toInt();
    final cell = document.insertMarkdownCell(source, index: index);
    _refreshMarkdownCell(cell);
    return {'insertedUid': cell.uid, ..._snapshotPayload()};
  }

  Map<String, Object?> _handleUpdateMarkdown(Map<String, Object?> req) {
    _pushUndo();
    final uid = req['uid']! as String;
    final source = req['source']! as String;
    final cell = document.cellByUid(uid);
    if (cell is MarkdownCell) {
      cell.source = source;
      _refreshMarkdownCell(cell);
      return _deltaPayload({uid});
    }
    return _deltaPayload(const {});
  }

  Map<String, Object?> _handleMoveCell(Map<String, Object?> req) {
    final uid = req['uid']! as String;
    final newIndex = (req['newIndex']! as num).toInt();
    final prevIndex = document.indexOfUid(uid);
    if (prevIndex < 0) return _snapshotPayload();
    final target = newIndex.clamp(0, document.cells.length - 1);
    if (prevIndex == target) return _snapshotPayload();

    _pushUndo();
    document.moveCell(uid, newIndex);
    final moved = document.cellByUid(uid);
    if (moved is MathCell) {
      final assumptionsChanged =
          (moved.assumedVariables.isNotEmpty ||
              moved.assumedRelations.isNotEmpty) &&
          _syncCellAssumptions(
            touchedVars: moved.assumedVariables.keys.toSet(),
            addedRelations: moved.assumedRelations,
          );
      final touchedSymbols = <String>{
        ...moved.assignedSymbols,
        ...moved.definedFunctions,
        ...moved.referencedSymbols,
      };
      if (assumptionsChanged) {
        _propagateDependents(assumptionsChanged: true);
      } else {
        _recomputeAffectedInOrder(
          touchedSymbols: touchedSymbols,
          touchedResults: {moved.id},
        );
      }
    }
    return _snapshotPayload();
  }

  /// Re-evaluates math cells affected by [touchedSymbols] or [touchedResults]
  /// in document order so shadowed definitions resolve to the nearest preceding
  /// cell while preserving unrelated bindings.
  void _recomputeAffectedInOrder({
    required Set<String> touchedSymbols,
    required Set<int> touchedResults,
  }) {
    final dirtySymbols = Set<String>.of(touchedSymbols);
    final dirtyResults = Set<int>.of(touchedResults);
    if (dirtySymbols.isEmpty && dirtyResults.isEmpty) {
      return;
    }

    for (final cell in document.cells) {
      if (cell is! MathCell) continue;
      final definesDirty =
          cell.assignedSymbols.any(dirtySymbols.contains) ||
          cell.definedFunctions.any(dirtySymbols.contains);
      final readsDirty =
          cell.referencedSymbols.any(dirtySymbols.contains) ||
          cell.referencedResults.any(dirtyResults.contains);
      if (!definesDirty && !readsDirty) continue;

      if (cell.source.trim().isNotEmpty) {
        _evaluateMathCell(cell);
      } else {
        cell.stale = false;
      }
      dirtyResults.add(cell.id);
      dirtySymbols.addAll(cell.assignedSymbols);
      dirtySymbols.addAll(cell.definedFunctions);
    }

    _refreshMarkdownCells(
      changedResults: dirtyResults,
      changedSymbols: dirtySymbols,
    );
  }

  Map<String, Object?> _handleDeleteCell(Map<String, Object?> req) {
    _pushUndo();
    final uid = req['uid']! as String;
    final removed = document.cellByUid(uid);
    final removedSymbols = removed is MathCell
        ? Set<String>.of(removed.assignedSymbols)
        : const <String>{};
    final removedFunctions = removed is MathCell
        ? Set<String>.of(removed.definedFunctions)
        : const <String>{};
    final removedAssumed = removed is MathCell
        ? Set<String>.of(removed.assumedVariables.keys)
        : const <String>{};
    final removedRels = removed is MathCell
        ? List<Relational>.of(removed.assumedRelations)
        : const <Relational>[];

    document.deleteCell(uid);
    _removeOrphanedBindings(removedSymbols, removedFunctions);
    final assumptionsChanged = _syncCellAssumptions(
      touchedVars: removedAssumed,
      removedRelations: removedRels,
    );

    if (removed is MathCell) {
      final affected = <String>{...removedSymbols, ...removedFunctions};
      // Also catch dependents of the deleted r[id] via tombstone removal?
      // Look up any remaining cells referencing removed.id.
      for (final c in document.cells) {
        if (c is MathCell && c.referencedResults.contains(removed.id)) {
          affected.addAll(c.assignedSymbols);
          affected.addAll(c.definedFunctions);
        }
      }
      _propagateDependents(
        extraChangedSymbols: affected,
        extraChangedResults: {removed.id},
        assumptionsChanged: assumptionsChanged,
      );
    }
    return _snapshotPayload();
  }

  Map<String, Object?> _handleConvertCell(Map<String, Object?> req) {
    _pushUndo();
    final uid = req['uid']! as String;
    final existing = document.cellByUid(uid);
    final removedSymbols = existing is MathCell
        ? Set<String>.of(existing.assignedSymbols)
        : const <String>{};
    final removedFunctions = existing is MathCell
        ? Set<String>.of(existing.definedFunctions)
        : const <String>{};
    final removedAssumed = existing is MathCell
        ? Set<String>.of(existing.assumedVariables.keys)
        : const <String>{};
    final removedRels = existing is MathCell
        ? List<Relational>.of(existing.assumedRelations)
        : const <Relational>[];

    final converted = document.convertCellType(uid);
    if (converted is MathCell && converted.source.trim().isNotEmpty) {
      final assumptionsChanged = _evaluateMathCell(converted);
      _propagateDependents(
        origin: converted,
        assumptionsChanged: assumptionsChanged,
      );
    } else if (existing is MathCell) {
      _removeOrphanedBindings(removedSymbols, removedFunctions);
      final assumptionsChanged = _syncCellAssumptions(
        touchedVars: removedAssumed,
        removedRelations: removedRels,
      );
      if (converted is MarkdownCell) {
        _refreshMarkdownCell(converted);
      }
      _propagateDependents(
        extraChangedSymbols: {...removedSymbols, ...removedFunctions},
        extraChangedResults: {existing.id},
        assumptionsChanged: assumptionsChanged,
      );
    } else if (converted is MarkdownCell) {
      _refreshMarkdownCell(converted);
    }
    return {'convertedUid': converted?.uid, ..._snapshotPayload()};
  }

  Map<String, Object?> _handleRecomputeStale() {
    _pushUndo();
    for (final cell in document.cells) {
      if (cell is MathCell && cell.stale) {
        _evaluateMathCell(cell);
      } else if (cell is MarkdownCell && cell.stale) {
        _refreshMarkdownCell(cell);
      }
    }
    _refreshMarkdownCells(all: true);
    return _snapshotPayload();
  }

  void _evaluateMathCellIsolated(MathCell cell) {
    try {
      _evaluateMathCell(cell);
    } on Object catch (e) {
      cell
        ..value = ErrorValue('Evaluation error: $e')
        ..stale = false;
    }
  }

  Map<String, Object?> _handleRecomputeAll(
    Object? reqId, {
    void Function(Map<String, Object?> event)? onProgress,
  }) {
    _pushUndo();
    document.env.clear();
    final totalMath = document.cells.whereType<MathCell>().length;
    var completed = 0;
    for (final cell in document.cells) {
      if (cell is MathCell) {
        if (cell.source.trim().isEmpty) {
          cell
            ..value = const InfoValue('')
            ..stale = false;
        } else {
          _evaluateMathCellIsolated(cell);
        }
        completed++;
        if (onProgress != null && totalMath > 1) {
          onProgress({
            'id': reqId,
            'type': 'cellProgress',
            'completed': completed,
            'total': totalMath,
            'cell': cell.toJson(),
          });
        }
      }
    }
    _refreshMarkdownCells(all: true);
    return _snapshotPayload();
  }

  Map<String, Object?> _handleImportMarkdown(
    Map<String, Object?> req,
    Object? reqId, {
    void Function(Map<String, Object?> event)? onProgress,
  }) {
    _pushUndo();
    final markdown = req['markdown']! as String;
    document.env.clear();
    document.loadFromMarkdown(markdown);
    final mathCells = document.cells
        .whereType<MathCell>()
        .where((c) => c.source.trim().isNotEmpty)
        .toList();
    if (onProgress != null && mathCells.length > 1) {
      onProgress({
        'id': reqId,
        'type': 'importInit',
        'snapshot': document.toJson(),
      });
    }
    var completed = 0;
    for (final cell in mathCells) {
      _evaluateMathCellIsolated(cell);
      completed++;
      if (onProgress != null && mathCells.length > 1) {
        onProgress({
          'id': reqId,
          'type': 'cellProgress',
          'completed': completed,
          'total': mathCells.length,
          'cell': cell.toJson(),
        });
      }
    }
    _refreshMarkdownCells(all: true);
    return _snapshotPayload();
  }

  Map<String, Object?> _handleLoadSnapshot(Map<String, Object?> req) {
    final snapshot = req['snapshot']! as Map<String, Object?>;
    document.loadFromJson(snapshot);
    return _snapshotPayload();
  }

  Map<String, Object?> _handleUndo() {
    if (_undoStack.isEmpty) return _snapshotPayload();
    _redoStack.add(document.toJson());
    document.loadFromJson(_undoStack.removeLast());
    return _snapshotPayload();
  }

  Map<String, Object?> _handleRedo() {
    if (_redoStack.isEmpty) return _snapshotPayload();
    _undoStack.add(document.toJson());
    document.loadFromJson(_redoStack.removeLast());
    return _snapshotPayload();
  }

  Map<String, Object?> _handleUpdateSettings(Map<String, Object?> req) {
    _pushUndo();
    final prev = document.env.settings;
    final raw = req['settings']! as Map<String, Object?>;
    final next = NotebookSettings.fromJson(raw);
    document.env.settings = next;

    final evalChanged =
        prev.domain != next.domain ||
        prev.toAssumptions() != next.toAssumptions() ||
        prev.autoSimplify != next.autoSimplify ||
        prev.approxMode != next.approxMode ||
        prev.implicitMultiplication != next.implicitMultiplication ||
        prev.complexDisplay != next.complexDisplay;
    if (evalChanged) {
      for (final cell in document.cells) {
        if (cell is MathCell && cell.source.trim().isNotEmpty) {
          cell.stale = true;
        } else if (cell is MarkdownCell &&
            (cell.referencedResults.isNotEmpty ||
                cell.referencedSymbols.isNotEmpty)) {
          cell.stale = true;
        }
      }
    }
    return _snapshotPayload();
  }

  Map<String, Object?> _handleClearSession() {
    _pushUndo();
    document.env.clear();
    return _snapshotPayload();
  }
}
