import 'dart:math' as math;

import 'package:data/linear.dart';
import 'package:data/symbolic.dart';

import '../../../shared/assumptions.dart';
import '../language/ast.dart';
import '../language/grammar.dart';
import '../language/signature.dart';
import '../model/environment.dart';
import '../model/notebook.dart';
import '../model/value.dart';
import 'commands.dart';

/// Result of evaluating a notebook math cell.
final class EvalResult {
  new({
    required this.value,
    this.assignedSymbols = const {},
    this.definedFunctions = const {},
    this.assumedVariables = const {},
    this.assumedRelations = const [],
    this.preserveForm = false,
    this.referencedResults = const {},
    this.referencedSymbols = const {},
  });

  final NablaValue value;
  final Set<String> assignedSymbols;
  final Set<String> definedFunctions;
  final Map<String, VariableAssumption> assumedVariables;
  final List<Relational> assumedRelations;
  final bool preserveForm;
  final Set<int> referencedResults;
  final Set<String> referencedSymbols;
}

/// Callback resolving `r[n]` / `r[-n]` cell references during evaluation.
typedef ResultLookup = NablaValue? Function(int id);

/// Evaluates notebook math statements against an [Environment] and
/// [CommandRegistry].
final class NablaEvaluator implements EvaluatorContext {
  new({Environment? environment, CommandRegistry? registry})
    : environment = environment ?? Environment(),
      registry = registry ?? CommandRegistry();

  @override
  final Environment environment;

  @override
  final CommandRegistry registry;

  @override
  Assumptions get assumptions => environment.settings.toAssumptions();

  Map<String, VariableAssumption>? _activeAssumedVariables;
  List<Relational>? _activeAssumedRelations;

  final List<String> _unevaluatedDerivativeTargets = [];

  @override
  bool isUnevaluatedDerivativeTarget(String variable) =>
      _unevaluatedDerivativeTargets.contains(variable);

  @override
  void recordAssumption(String variable, VariableAssumption assumption) {
    final next = Map<String, VariableAssumption>.of(
      environment.settings.variableAssumptions,
    )..[variable] = assumption;
    environment.settings = environment.settings.copyWith(
      variableAssumptions: next,
    );
    _activeAssumedVariables?[variable] = assumption;
  }

  @override
  void recordRelationAssumption(Relational relation) {
    final next = List<Relational>.of(environment.settings.assumedRelations);
    if (!next.contains(relation)) {
      next.add(relation);
    }
    environment.settings = environment.settings.copyWith(
      assumedRelations: next,
    );
    if (_activeAssumedRelations != null &&
        !_activeAssumedRelations!.contains(relation)) {
      _activeAssumedRelations!.add(relation);
    }
  }

  @override
  NablaValue? evalCallbackFunction(String name, List<double> args) {
    if (args.any((a) => !a.isFinite)) return null;
    final userFn = environment.functions[name];
    if (userFn != null) {
      final posParams = [
        for (final p in userFn.params)
          if (p.kind != ParamKind.named) p,
      ];
      final requiredPos = posParams
          .where((p) => p.kind == ParamKind.positional)
          .length;
      if (requiredPos > args.length) {
        throw ArgumentBindingException(
          "Function '$name' requires $requiredPos positional argument(s) (got ${args.length} coordinate(s))",
        );
      }
      NablaValue evalCallbackNode(
        NablaNode node,
        Map<String, NablaValue> scope,
      ) => _evalNode(
        node,
        resolveRef: (idx, offset) => throw ArgumentBindingException(
          'Result reference r[$idx] is not supported inside plot styling callbacks',
          offset: offset,
        ),
        referencedSymbols: <String>{},
        onPreserveForm: () {},
        localScope: scope,
        boundSymbols: const {},
      );

      final scope = <String, NablaValue>{};
      for (var i = 0; i < posParams.length; i++) {
        if (i < args.length) {
          scope[posParams[i].name] = ExprValue(RealNumber.fromDouble(args[i]));
        } else if (posParams[i].defaultExpr != null) {
          scope[posParams[i].name] = evalCallbackNode(
            posParams[i].defaultExpr!,
            const {},
          );
        }
      }
      for (final p in userFn.params) {
        if (p.kind != ParamKind.named) continue;
        if (p.defaultExpr == null) {
          throw ArgumentBindingException(
            "Function '$name' has required named parameter '${p.name}' and cannot be used as a plot styling callback",
          );
        }
        scope[p.name] = evalCallbackNode(p.defaultExpr!, const {});
      }
      var val = evalCallbackNode(userFn.body, scope);
      if (val is ControlValue) val = val.unwrapped;
      return val;
    }
    final unary = ExprSyntax.standardUnaryFunctions[name];
    if (unary != null && args.isNotEmpty) {
      return ExprValue(unary(RealNumber.fromDouble(args.first)));
    }
    final binary = ExprSyntax.standardBinaryFunctions[name];
    if (binary != null && args.length >= 2) {
      return ExprValue(
        binary(RealNumber.fromDouble(args[0]), RealNumber.fromDouble(args[1])),
      );
    }
    return null;
  }

  /// Evaluates a Markdown `{{target}}` interpolation against [doc] without
  /// mutating `doc.environment`. Returns `null` when [target] is an unresolved `r[n]`
  /// reference or unbound bare identifier.
  static NablaValue? evaluateInterpolation(
    String target,
    NotebookDocument doc, {
    CommandRegistry? registry,
  }) {
    final rMatch = _resultRefRe.firstMatch(target);
    if (rMatch != null) {
      return doc.lookupResult(int.parse(rMatch.group(1)!));
    }
    if (doc.environment.variables.containsKey(target)) {
      return doc.environment.variables[target];
    }
    if (_bareIdentRe.hasMatch(target) &&
        !ExprSyntax.standardConstants.containsKey(target)) {
      return null;
    }
    final evaluator = NablaEvaluator(
      environment: doc.environment.clone(),
      registry: registry,
    );
    return evaluator.evaluate(target, lookupResult: doc.lookupResult).value;
  }

  static final NablaGrammar _grammar = NablaGrammar();
  static final RegExp _bareIdentRe = RegExp(r'^[a-zA-Z_]\w*$');
  static final RegExp _resultRefRe = RegExp(r'^r\[(\d+)\]$');

  /// Evaluates [source] and returns an [EvalResult].
  ///
  /// When [forceApproximate] is `true`, exact symbolic results are numerically
  /// approximated.
  EvalResult evaluate(
    String source, {
    ResultLookup? lookupResult,
    bool forceApproximate = false,
    int? currentMathId,
    Map<String, Object?> controlOverrides = const {},
    Set<String> invalidatedSymbols = const {},
    Set<int> invalidatedResults = const {},
    Set<String>? clearedControlKeys,
  }) {
    final trimmed = source.trim();
    if (trimmed.isEmpty) {
      return EvalResult(value: const InfoValue(''));
    }

    final referencedResults = <int>{};
    final referencedSymbols = <String>{};
    final dirtySymbols = Set<String>.of(invalidatedSymbols);
    final dirtyResults = Set<int>.of(invalidatedResults);
    Set<int>? activeStmtResults;
    final assumedVariables = <String, VariableAssumption>{};
    final assumedRelations = <Relational>[];
    var preserveForm = false;

    NablaValue runWithStmtResults(Set<int> bucket, NablaValue Function() body) {
      final prev = activeStmtResults;
      activeStmtResults = bucket;
      try {
        return body();
      } finally {
        activeStmtResults = prev;
      }
    }

    NablaValue resolveRef(int index, int offset) {
      final targetId = index < 0 && currentMathId != null
          ? currentMathId + index
          : index;
      referencedResults.add(targetId);
      activeStmtResults?.add(targetId);
      final raw = lookupResult?.call(targetId);
      if (raw == null) {
        throw ArgumentBindingException(
          'Undefined result reference r[$index]',
          offset: offset,
        );
      }
      return switch (raw) {
        ControlValue(:final unwrapped) => unwrapped,
        ControlGroupValue(:final controls) when controls.isNotEmpty =>
          controls.last.unwrapped,
        _ => raw,
      };
    }

    final grammar = _grammar;

    final prevAssumedVariables = _activeAssumedVariables;
    final prevAssumedRelations = _activeAssumedRelations;
    _activeAssumedVariables = assumedVariables;
    _activeAssumedRelations = assumedRelations;

    try {
      return _runCatchingEvalErrors(
        () {
          final stmt = grammar.parse(trimmed);
          var controlCounter = 0;
          final result = _evalStatement(
            stmt,
            grammar: grammar,
            resolveRef: resolveRef,
            referencedSymbols: referencedSymbols,
            onPreserveForm: () => preserveForm = true,
            controlOverrides: controlOverrides,
            nextControlKey: () => 'ctrl-${controlCounter++}',
            dirtySymbols: dirtySymbols,
            dirtyResults: dirtyResults,
            clearedControlKeys: clearedControlKeys,
            runWithStmtResults: runWithStmtResults,
          );

          var val = result.value;
          if (forceApproximate && val is ExprValue) {
            val = ExprValue(val.expr.approximate());
          } else if (!preserveForm &&
              environment.settings.autoSimplify &&
              val is ExprValue &&
              val.expr is! Relational) {
            val = ExprValue(val.expr.simplify(assumptions: assumptions));
          }
          if (!forceApproximate && !preserveForm) {
            val = _applyComplexDisplay(val);
          }

          return EvalResult(
            value: val,
            assignedSymbols: result.assignedSymbols,
            definedFunctions: result.definedFunctions,
            assumedVariables: assumedVariables,
            assumedRelations: assumedRelations,
            preserveForm: preserveForm,
            referencedResults: referencedResults,
            referencedSymbols: referencedSymbols,
          );
        },
        (error) => EvalResult(
          value: error,
          assumedVariables: assumedVariables,
          assumedRelations: assumedRelations,
          referencedResults: referencedResults,
          referencedSymbols: referencedSymbols,
        ),
        source: trimmed,
      );
    } finally {
      _activeAssumedVariables = prevAssumedVariables;
      _activeAssumedRelations = prevAssumedRelations;
    }
  }

  ({
    NablaValue value,
    Set<String> assignedSymbols,
    Set<String> definedFunctions,
  })
  _evalStatement(
    NablaStatement stmt, {
    required NablaGrammar grammar,
    required NablaValue Function(int index, int offset) resolveRef,
    required Set<String> referencedSymbols,
    required void Function() onPreserveForm,
    required Map<String, Object?> controlOverrides,
    required String Function() nextControlKey,
    required Set<String> dirtySymbols,
    required Set<int> dirtyResults,
    required Set<String>? clearedControlKeys,
    required NablaValue Function(Set<int> bucket, NablaValue Function() body)
    runWithStmtResults,
    Map<String, NablaValue> localScope = const {},
  }) {
    switch (stmt) {
      case AssignmentStatement(:final name, :final value):
        var rhsPreserveForm = false;
        final stmtSymbols = <String>{};
        final stmtResults = <int>{};
        final NablaValue evaluated;
        try {
          evaluated = runWithStmtResults(
            stmtResults,
            () => _evalNode(
              value,
              resolveRef: resolveRef,
              referencedSymbols: stmtSymbols,
              onPreserveForm: () {
                rhsPreserveForm = true;
                onPreserveForm();
              },
              localScope: localScope,
            ),
          );
        } finally {
          referencedSymbols.addAll(stmtSymbols);
        }
        final dependsOnInvalidated =
            stmtSymbols.any(dirtySymbols.contains) ||
            stmtResults.any(dirtyResults.contains);
        if (evaluated is ControlValue) {
          final bound = _bindControl(
            evaluated,
            key: name,
            symbol: name,
            grammar: grammar,
            resolveRef: resolveRef,
            referencedSymbols: referencedSymbols,
            onPreserveForm: onPreserveForm,
            controlOverrides: dependsOnInvalidated
                ? const {}
                : controlOverrides,
          );
          if (dependsOnInvalidated) {
            clearedControlKeys?.add(name);
            dirtySymbols.add(name);
          }
          environment.variables[name] = bound.unwrapped;
          return (
            value: bound,
            assignedSymbols: {name},
            definedFunctions: const {},
          );
        }
        if (dependsOnInvalidated) {
          dirtySymbols.add(name);
        }
        final simplified =
            (!rhsPreserveForm &&
                environment.settings.autoSimplify &&
                evaluated is ExprValue &&
                evaluated.expr is! Relational)
            ? ExprValue(evaluated.expr.simplify(assumptions: assumptions))
            : evaluated;
        environment.variables[name] = simplified;
        return (
          value: simplified,
          assignedSymbols: {name},
          definedFunctions: const {},
        );

      case FunctionDefStatement(:final name, :final params, :final body):
        final fn = UserFunction(
          name: name,
          params: params,
          body: body,
          source: stmt.toString(),
        );
        environment.functions[name] = fn;
        return (
          value: InfoValue('Defined ${fn.formatSignature()}'),
          assignedSymbols: const {},
          definedFunctions: {name},
        );

      case EvalStatement(:final node):
        final stmtSymbols = <String>{};
        final stmtResults = <int>{};
        NablaValue val;
        try {
          val = runWithStmtResults(
            stmtResults,
            () => _evalNode(
              node,
              resolveRef: resolveRef,
              referencedSymbols: stmtSymbols,
              onPreserveForm: onPreserveForm,
              localScope: localScope,
            ),
          );
        } finally {
          referencedSymbols.addAll(stmtSymbols);
        }
        if (val is ControlValue) {
          final key = nextControlKey();
          final dependsOnInvalidated =
              stmtSymbols.any(dirtySymbols.contains) ||
              stmtResults.any(dirtyResults.contains);
          val = _bindControl(
            val,
            key: key,
            symbol: null,
            grammar: grammar,
            resolveRef: resolveRef,
            referencedSymbols: referencedSymbols,
            onPreserveForm: onPreserveForm,
            controlOverrides: dependsOnInvalidated
                ? const {}
                : controlOverrides,
          );
          if (dependsOnInvalidated) {
            clearedControlKeys?.add(key);
          }
        }
        return (
          value: val,
          assignedSymbols: const {},
          definedFunctions: const {},
        );

      case MultiStatement(:final statements):
        final assigned = <String>{};
        final defined = <String>{};
        final controls = <ControlValue>[];
        late NablaValue lastVal;
        for (final s in statements) {
          final stmtRefs = <String>{};
          final ({
            NablaValue value,
            Set<String> assignedSymbols,
            Set<String> definedFunctions,
          })
          res;
          try {
            res = _evalStatement(
              s,
              grammar: grammar,
              resolveRef: resolveRef,
              referencedSymbols: stmtRefs,
              onPreserveForm: onPreserveForm,
              controlOverrides: controlOverrides,
              nextControlKey: nextControlKey,
              dirtySymbols: dirtySymbols,
              dirtyResults: dirtyResults,
              clearedControlKeys: clearedControlKeys,
              runWithStmtResults: runWithStmtResults,
              localScope: localScope,
            );
          } finally {
            for (final sym in stmtRefs) {
              if (!assigned.contains(sym) && !defined.contains(sym)) {
                referencedSymbols.add(sym);
              }
            }
          }
          assigned.addAll(res.assignedSymbols);
          defined.addAll(res.definedFunctions);
          lastVal = res.value;
          if (res.value case final ControlValue ctrl) {
            controls.add(ctrl);
          } else if (res.value case ControlGroupValue(controls: final group)) {
            controls.addAll(group);
          }
        }
        if (controls.isNotEmpty && lastVal is PlotValue) {
          throw const ArgumentBindingException(
            'Interactive controls (slider, toggle, input, select) and '
            'plot()/plot3D() cannot share a single cell; place the controls '
            'in a separate cell above the plot',
          );
        }
        final outVal = controls.length >= 2
            ? ControlGroupValue(controls)
            : (controls.length == 1 ? controls.first : lastVal);
        return (
          value: outVal,
          assignedSymbols: assigned,
          definedFunctions: defined,
        );
    }
  }

  ControlValue _bindControl(
    ControlValue raw, {
    required String key,
    required String? symbol,
    required NablaGrammar grammar,
    required NablaValue Function(int index, int offset) resolveRef,
    required Set<String> referencedSymbols,
    required void Function() onPreserveForm,
    required Map<String, Object?> controlOverrides,
  }) {
    final overrideVal = controlOverrides[key];
    switch (raw) {
      case SliderValue():
        final parsed = switch (overrideVal) {
          num() => overrideVal.toDouble(),
          String() => double.tryParse(overrideVal.trim()),
          _ => null,
        };
        final nextVal = parsed != null && parsed.isFinite
            ? parsed.clamp(raw.min, raw.max)
            : raw.value;
        return raw.copyWith(
          key: key,
          symbol: symbol,
          label: raw.label ?? symbol ?? key,
          value: nextVal,
        );
      case InputValue():
        if (overrideVal is String || overrideVal is num) {
          final src = overrideVal is String ? overrideVal : '$overrideVal';
          final evaluated = _evalInputFormula(
            src,
            grammar: grammar,
            resolveRef: resolveRef,
            referencedSymbols: referencedSymbols,
            onPreserveForm: onPreserveForm,
            simplify: raw.simplify,
            emptyAsString: raw.defaultSource.isEmpty,
          );
          return raw.copyWith(
            key: key,
            symbol: symbol,
            label: raw.label ?? symbol ?? key,
            source: src,
            evaluated: evaluated,
          );
        }
        if (overrideVal == null &&
            raw.evaluated is StringValue &&
            raw.defaultSource.isNotEmpty) {
          final evaluated = _evalInputFormula(
            raw.defaultSource,
            grammar: grammar,
            resolveRef: resolveRef,
            referencedSymbols: referencedSymbols,
            onPreserveForm: onPreserveForm,
            simplify: raw.simplify,
          );
          return raw.copyWith(
            key: key,
            symbol: symbol,
            label: raw.label ?? symbol ?? key,
            source: raw.defaultSource,
            evaluated: evaluated,
          );
        }
        return raw.copyWith(
          key: key,
          symbol: symbol,
          label: raw.label ?? symbol ?? key,
        );
      case ToggleValue():
        final nextVal = switch (overrideVal) {
          bool() => overrideVal,
          String() when overrideVal.trim().toLowerCase() == 'true' => true,
          String() when overrideVal.trim().toLowerCase() == 'false' => false,
          _ => raw.value,
        };
        return raw.copyWith(
          key: key,
          symbol: symbol,
          label: raw.label ?? symbol ?? key,
          value: nextVal,
        );
      case SelectValue():
        var nextIdx = raw.selectedIndex;
        if (overrideVal is num) {
          nextIdx = overrideVal.toInt().clamp(0, raw.options.length - 1);
        } else if (overrideVal is String) {
          for (var i = 0; i < raw.options.length; i++) {
            final opt = raw.options[i];
            if ((opt is StringValue && opt.value == overrideVal) ||
                opt.toCanonicalText() == overrideVal ||
                raw.labelAt(i) == overrideVal) {
              nextIdx = i;
              break;
            }
          }
        }
        return raw.copyWith(
          key: key,
          symbol: symbol,
          label: raw.label ?? symbol ?? key,
          selectedIndex: nextIdx,
        );
    }
  }

  NablaValue _evalInputFormula(
    String rawSource, {
    required NablaGrammar grammar,
    required NablaValue Function(int index, int offset) resolveRef,
    required Set<String> referencedSymbols,
    required void Function() onPreserveForm,
    bool simplify = true,
    bool emptyAsString = false,
  }) {
    final trimmed = rawSource.trim();
    if (trimmed.isEmpty) {
      return emptyAsString
          ? const StringValue('')
          : ExprValue(IntegerNumber.zero);
    }
    return _runCatchingEvalErrors<NablaValue>(
      () {
        final stmt = grammar.parse(trimmed);
        final NablaNode node;
        if (stmt is EvalStatement) {
          node = stmt.node;
        } else {
          return const ErrorValue('Formula input expects a single expression');
        }
        final evaluated = _evalNode(
          node,
          resolveRef: resolveRef,
          referencedSymbols: referencedSymbols,
          onPreserveForm: onPreserveForm,
        );
        if (evaluated is ControlValue || evaluated is ControlGroupValue) {
          return const ErrorValue(
            'Nested controls are not supported inside input()',
          );
        }
        if (simplify &&
            environment.settings.autoSimplify &&
            evaluated is ExprValue &&
            evaluated.expr is! Relational) {
          return ExprValue(evaluated.expr.simplify(assumptions: assumptions));
        }
        return evaluated;
      },
      (error) => error,
      source: trimmed,
      includeSuggestion: false,
    );
  }

  static T _runCatchingEvalErrors<T>(
    T Function() body,
    T Function(ErrorValue error) onError, {
    required String source,
    bool includeSuggestion = true,
  }) {
    try {
      return body();
    } on NablaParseException catch (e) {
      return onError(
        ErrorValue(
          e.message,
          offset: e.offset,
          suggestion: includeSuggestion ? e.suggestion : null,
          source: source,
        ),
      );
    } on ArgumentBindingException catch (e) {
      return onError(
        ErrorValue(
          e.message,
          offset: e.offset,
          suggestion: includeSuggestion ? e.suggestion : null,
          source: source,
        ),
      );
    } on FormatException catch (e) {
      return onError(ErrorValue(e.message, offset: e.offset, source: source));
    } on ArgumentError catch (e) {
      return onError(ErrorValue('${e.message ?? e}', source: source));
    } on StateError catch (e) {
      return onError(ErrorValue(e.message, source: source));
    } on UnsupportedError catch (e) {
      return onError(ErrorValue(e.message ?? '$e', source: source));
    }
  }

  NablaValue _applyComplexDisplay(NablaValue val) {
    if (environment.settings.complexDisplay != ComplexDisplayMode.polar) {
      return val;
    }
    if (val is ExprValue &&
        val.expr is! Relational &&
        val.expr.anyNode((n) => n is ComplexNumber)) {
      return ExprValue(val.expr.toPolar(assumptions: assumptions));
    }
    return val;
  }

  NablaValue _evalNode(
    NablaNode node, {
    required NablaValue Function(int index, int offset) resolveRef,
    required Set<String> referencedSymbols,
    required void Function() onPreserveForm,
    Map<String, NablaValue> localScope = const {},
    Set<String> boundSymbols = const {},
  }) {
    switch (node) {
      case ExprLeafNode(:final expr):
        return ExprValue(expr);

      case StringLiteralNode(:final value):
        return StringValue(value);

      case BoolLiteralNode(:final value):
        return BoolValue(value);

      case ResultRefNode(:final index, :final offset):
        return resolveRef(index, offset);

      case SymbolNode(:final name):
        if (localScope.containsKey(name)) return localScope[name]!;
        if (boundSymbols.contains(name)) return ExprValue(Variable(name));
        referencedSymbols.add(name);
        if (environment.variables.containsKey(name)) {
          return environment.variables[name]!;
        }
        return ExprValue(Variable(name));

      case VectorLiteralNode(:final elements):
        final vals = [
          for (final el in elements)
            _evalNode(
              el,
              resolveRef: resolveRef,
              referencedSymbols: referencedSymbols,
              onPreserveForm: onPreserveForm,
              localScope: localScope,
              boundSymbols: boundSymbols,
            ),
        ];
        if (vals.every((v) => v is ExprValue)) {
          return VectorValue(
            Vector<Expr>.fromList([
              for (final v in vals) (v as ExprValue).expr,
            ], type: ExprDataType.instance),
          );
        }
        return ListValue(vals);

      case MatrixLiteralNode(:final rows):
        final evaluatedRows = [
          for (final row in rows)
            [
              for (final cell in row)
                _evalNode(
                  cell,
                  resolveRef: resolveRef,
                  referencedSymbols: referencedSymbols,
                  onPreserveForm: onPreserveForm,
                  localScope: localScope,
                  boundSymbols: boundSymbols,
                ),
            ],
        ];
        final allExpr = evaluatedRows.every(
          (row) => row.every((cell) => cell is ExprValue),
        );
        if (!allExpr) {
          return ListValue([
            for (final row in evaluatedRows)
              if (row.every((cell) => cell is ExprValue))
                VectorValue(
                  Vector<Expr>.fromList([
                    for (final cell in row) (cell as ExprValue).expr,
                  ], type: ExprDataType.instance),
                )
              else
                ListValue(row),
          ]);
        }
        final columnCount = rows.first.length;
        for (var r = 1; r < rows.length; r++) {
          if (rows[r].length != columnCount) {
            throw FormatException(
              'Inconsistent matrix row lengths: expected $columnCount, got ${rows[r].length}',
            );
          }
        }
        return MatrixValue(
          Matrix<Expr>.fromRows([
            for (final row in evaluatedRows)
              [for (final cell in row) (cell as ExprValue).expr],
          ], type: ExprDataType.instance),
        );

      case UnaryOpNode(:final op, :final operand):
        final val = _evalNode(
          operand,
          resolveRef: resolveRef,
          referencedSymbols: referencedSymbols,
          onPreserveForm: onPreserveForm,
          localScope: localScope,
          boundSymbols: boundSymbols,
        );
        if (op == '-') {
          return switch (val) {
            ExprValue(:final expr) => ExprValue(-expr),
            VectorValue(:final vector) => VectorValue(-vector),
            MatrixValue(:final matrix) => MatrixValue(-matrix),
            _ => throw ArgumentBindingException(
              "Cannot negate value of type '${val.kind}'",
              offset: node.offset,
            ),
          };
        }
        if (op == 'not') {
          return BoolValue(!_toBool(val, operand.offset));
        }
        if (op == '√') {
          if (val is ExprValue) {
            return ExprValue(Pow.of(val.expr, FractionNumber.half));
          }
          throw ArgumentBindingException(
            "Cannot take square root of '${val.kind}'",
            offset: node.offset,
          );
        }
        return val;

      case PostfixOpNode(:final op, :final operand):
        if (op == '!') {
          final val = _evalNode(
            operand,
            resolveRef: resolveRef,
            referencedSymbols: referencedSymbols,
            onPreserveForm: onPreserveForm,
            localScope: localScope,
            boundSymbols: boundSymbols,
          );
          if (val is ExprValue) return ExprValue(Fn.factorial(val.expr));
        }
        throw ArgumentBindingException(
          "Unsupported postfix operator '$op'",
          offset: node.offset,
        );

      case BinaryOpNode(:final op, :final left, :final right):
        NablaValue evalSub(NablaNode n) => _evalNode(
          n,
          resolveRef: resolveRef,
          referencedSymbols: referencedSymbols,
          onPreserveForm: onPreserveForm,
          localScope: localScope,
          boundSymbols: boundSymbols,
        );
        if (op == 'and' || op == 'or') {
          final isAnd = op == 'and';
          final lb = _toBool(evalSub(left), left.offset);
          if (isAnd ? !lb : lb) return BoolValue(!isAnd);
          return BoolValue(_toBool(evalSub(right), right.offset));
        }
        final lv = evalSub(left);
        final rv = evalSub(right);
        return _evalBinary(op, lv, rv, node.offset);

      case CallNode(:final name, :final positionalArgs, :final namedArgs):
        return _evalCall(
          name,
          positionalArgs,
          namedArgs,
          node.offset,
          resolveRef: resolveRef,
          referencedSymbols: referencedSymbols,
          onPreserveForm: onPreserveForm,
          localScope: localScope,
          boundSymbols: boundSymbols,
        );

      case IndexNode(:final target, :final indices, :final offset):
        final targetVal = _evalNode(
          target,
          resolveRef: resolveRef,
          referencedSymbols: referencedSymbols,
          onPreserveForm: onPreserveForm,
          localScope: localScope,
          boundSymbols: boundSymbols,
        );
        final resolved = <Object>[];
        for (final idxNode in indices) {
          final iv = _evalNode(
            idxNode,
            resolveRef: resolveRef,
            referencedSymbols: referencedSymbols,
            onPreserveForm: onPreserveForm,
            localScope: localScope,
            boundSymbols: boundSymbols,
          );
          if (iv case ExprValue(expr: IntegerNumber(asInt: final i?))) {
            resolved.add(i);
          } else if (iv case StringValue(:final value)) {
            resolved.add(value);
          } else {
            throw ArgumentBindingException(
              'Index must be an integer or column name string, got ${iv.toCanonicalText()}',
              offset: idxNode.offset,
            );
          }
        }
        return _evalIndex(targetVal, resolved, offset);

      case RangeNode(:final start, :final end):
        final sv = _evalNode(
          start,
          resolveRef: resolveRef,
          referencedSymbols: referencedSymbols,
          onPreserveForm: onPreserveForm,
          localScope: localScope,
          boundSymbols: boundSymbols,
        );
        final ev = _evalNode(
          end,
          resolveRef: resolveRef,
          referencedSymbols: referencedSymbols,
          onPreserveForm: onPreserveForm,
          localScope: localScope,
          boundSymbols: boundSymbols,
        );
        if (sv is! ExprValue || ev is! ExprValue) {
          throw ArgumentBindingException(
            'Range bounds must be symbolic expressions',
            offset: node.offset,
          );
        }
        return RangeValue(sv.expr, ev.expr);
    }
  }

  NablaValue _evalCall(
    String name,
    List<NablaNode> positionalArgs,
    List<NamedArg> namedArgs,
    int offset, {
    required NablaValue Function(int index, int offset) resolveRef,
    required Set<String> referencedSymbols,
    required void Function() onPreserveForm,
    required Map<String, NablaValue> localScope,
    required Set<String> boundSymbols,
  }) {
    final inheritedBound = boundSymbols;
    NablaValue evalArg(
      NablaNode argNode, {
      Set<String> boundSymbols = const {},
    }) => _evalNode(
      argNode,
      resolveRef: resolveRef,
      referencedSymbols: referencedSymbols,
      onPreserveForm: onPreserveForm,
      localScope: localScope,
      boundSymbols: {...inheritedBound, ...boundSymbols},
    );

    // 0. Lazy control-flow special forms (`if`, `match`, `try`)
    if (name == 'if') {
      if (namedArgs.isNotEmpty || positionalArgs.length != 3) {
        throw ArgumentBindingException(
          'if(condition, thenValue, elseValue) expects exactly 3 positional arguments',
          offset: offset,
        );
      }
      final condVal = evalArg(positionalArgs[0]);
      final branch = _toBool(condVal, positionalArgs[0].offset)
          ? positionalArgs[1]
          : positionalArgs[2];
      return evalArg(branch);
    }

    if (name == 'match') {
      NamedArg? fallbackNamed;
      for (final na in namedArgs) {
        if (na.name == 'fallback') {
          fallbackNamed = na;
        } else {
          throw ArgumentBindingException(
            "Unknown named argument '${na.name}' in match()",
            offset: na.offset,
          );
        }
      }
      if (positionalArgs.length < 3) {
        throw ArgumentBindingException(
          'match(value, pat1, res1, ..., [fallback]) expects at least 3 positional arguments',
          offset: offset,
        );
      }
      final hasTrailingFallback = positionalArgs.length.isEven;
      if (hasTrailingFallback && fallbackNamed != null) {
        throw ArgumentBindingException(
          'match() cannot specify both a positional fallback and named fallback:',
          offset: fallbackNamed.offset,
        );
      }
      final targetVal = evalArg(positionalArgs[0]);
      final pairEnd = hasTrailingFallback
          ? positionalArgs.length - 1
          : positionalArgs.length;
      for (var i = 1; i + 1 < pairEnd; i += 2) {
        final patVal = evalArg(positionalArgs[i]);
        if (_valuesEqual(targetVal, patVal)) {
          return evalArg(positionalArgs[i + 1]);
        }
      }
      if (hasTrailingFallback) {
        return evalArg(positionalArgs.last);
      }
      if (fallbackNamed != null) {
        return evalArg(fallbackNamed.value);
      }
      throw ArgumentBindingException(
        'No matching case in match() for ${targetVal.toCanonicalText()}',
        offset: offset,
      );
    }

    if (name == 'try') {
      if (namedArgs.isNotEmpty ||
          positionalArgs.isEmpty ||
          positionalArgs.length > 2) {
        throw ArgumentBindingException(
          'try(expression, [fallback]) expects 1 or 2 positional arguments',
          offset: offset,
        );
      }
      try {
        final val = evalArg(positionalArgs[0]);
        if (val is! ErrorValue) return val;
      } on NablaParseException {
        // Fall through to fallback.
      } on ArgumentBindingException {
        // Fall through to fallback.
      } on FormatException {
        // Fall through to fallback.
      } on ArgumentError {
        // Fall through to fallback.
      } on StateError {
        // Fall through to fallback.
      } on UnsupportedError {
        // Fall through to fallback.
      }
      return positionalArgs.length == 2
          ? evalArg(positionalArgs[1])
          : const StringValue('—');
    }

    if (name == 'assume') {
      if (namedArgs.isNotEmpty ||
          positionalArgs.isEmpty ||
          positionalArgs.length > 2) {
        throw ArgumentBindingException(
          "assume() expects either assume(var, 'assumption') or assume(relation)",
          offset: offset,
        );
      }
      if (positionalArgs.length == 2) {
        final targetNode = positionalArgs[0];
        final String varName;
        if (targetNode is SymbolNode) {
          varName = targetNode.name;
        } else {
          final targetVal = evalArg(targetNode);
          if (targetVal case ExprValue(expr: Variable(:final name))) {
            varName = name;
          } else {
            throw ArgumentBindingException(
              'assume(var, assumption) expects a variable symbol as first argument',
              offset: targetNode.offset,
            );
          }
        }
        final propVal = evalArg(positionalArgs[1]);
        if (propVal is! StringValue) {
          throw ArgumentBindingException(
            'assume(var, assumption) expects an assumption name string',
            offset: positionalArgs[1].offset,
          );
        }
        final parsed = parseVariableAssumption(propVal.value);
        recordAssumption(varName, parsed);
        return InfoValue('Assumed $varName is ${parsed.name}.');
      }

      // Single-argument relational constraint: assume(x > 2), assume(x != 0),
      // or empty/none string no-op from an optional input control.
      final relNode = positionalArgs[0];
      final relVal = evalArg(relNode);
      if (relVal case ExprValue(expr: final Relational rel)) {
        recordRelationAssumption(rel);
        return InfoValue('Assumed $rel.');
      }
      if (relVal case StringValue(:final value)) {
        final trimmed = value.trim();
        if (trimmed.isEmpty || trimmed.toLowerCase() == 'none') {
          return const InfoValue('No relational assumption applied.');
        }
        final parsed = Expr.tryParse(trimmed);
        if (parsed is Relational) {
          recordRelationAssumption(parsed);
          return InfoValue('Assumed $parsed.');
        }
      }
      if (relVal case ExprValue(expr: IntegerNumber(isZero: true))) {
        return const InfoValue('No relational assumption applied.');
      }
      throw ArgumentBindingException(
        'assume(relation) expects a relational constraint such as x > 2 or x >= 0',
        offset: relNode.offset,
      );
    }

    // 1. User-defined function
    final userFn = environment.functions[name];
    if (userFn != null) {
      referencedSymbols.add(name);
      final sig = userFn.toSignature(evalArg);
      final bound = ArgumentBinder.bind(
        name,
        sig,
        positionalArgs,
        namedArgs,
        evalArg,
        callOffset: offset,
      );
      final nextScope = <String, NablaValue>{
        ...localScope,
        for (final p in userFn.params)
          if (bound.raw(p.name) case final NablaValue val) p.name: val,
      };
      return _evalNode(
        userFn.body,
        resolveRef: resolveRef,
        referencedSymbols: referencedSymbols,
        onPreserveForm: onPreserveForm,
        localScope: nextScope,
        boundSymbols: boundSymbols,
      );
    }

    // 2. Built-in command
    final cmd = registry.lookup(name);
    if (cmd != null) {
      if (cmd.preserveForm) onPreserveForm();
      String? odeDependentVar;
      if (name == 'solveOde' &&
          positionalArgs.length >= 2 &&
          positionalArgs[1] is SymbolNode) {
        odeDependentVar = (positionalArgs[1] as SymbolNode).name;
        _unevaluatedDerivativeTargets.add(odeDependentVar);
      }
      try {
        final bound = ArgumentBinder.bind(
          name,
          cmd.signature,
          positionalArgs,
          namedArgs,
          evalArg,
          callOffset: offset,
        );
        return cmd.run(bound, this);
      } finally {
        if (odeDependentVar != null) {
          _unevaluatedDerivativeTargets.removeLast();
        }
      }
    }

    // 3. Built-in symbolic function (ExprSyntax) or symbolic VariableFunction
    if (namedArgs.isNotEmpty) {
      throw ArgumentBindingException(
        "Unknown function or command '$name' with named arguments",
        offset: offset,
      );
    }

    final argExprs = <Expr>[];
    for (var i = 0; i < positionalArgs.length; i++) {
      final argNode = positionalArgs[i];
      final val = evalArg(argNode, boundSymbols: boundSymbols);
      if (val is ExprValue) {
        argExprs.add(val.expr);
      } else if (name == 'hypergeometric' && i < 2 && val is VectorValue) {
        argExprs.add(
          Fn.tuple([
            for (var k = 0; k < val.vector.length; k++)
              val.vector.getUnchecked(k),
          ]),
        );
      } else if (name == 'hypergeometric' &&
          i < 2 &&
          val is ListValue &&
          val.elements.every((e) => e is ExprValue)) {
        argExprs.add(
          Fn.tuple([for (final e in val.elements) (e as ExprValue).expr]),
        );
      } else {
        throw ArgumentBindingException(
          "Function '$name' expects symbolic expression arguments",
          offset: argNode.offset,
        );
      }
    }

    if (argExprs.length == 1 &&
        ExprSyntax.standardUnaryFunctions.containsKey(name)) {
      return ExprValue(ExprSyntax.standardUnaryFunctions[name]!(argExprs[0]));
    }
    if (argExprs.length == 2 &&
        ExprSyntax.standardBinaryFunctions.containsKey(name)) {
      return ExprValue(
        ExprSyntax.standardBinaryFunctions[name]!(argExprs[0], argExprs[1]),
      );
    }
    if (ExprSyntax.standardVariadicFunctions.containsKey(name)) {
      return ExprValue(ExprSyntax.standardVariadicFunctions[name]!(argExprs));
    }

    return ExprValue(Fn.symbolic(name, argExprs));
  }

  bool _toBool(NablaValue val, int offset) {
    final unwrapped = val is ControlValue ? val.unwrapped : val;
    if (unwrapped is BoolValue) return unwrapped.value;
    if (unwrapped case ExprValue(
      expr: Relational(:final op, :final left, :final right),
    )) {
      switch (op) {
        case RelationalOp.equal:
          return _exprsEqual(left, right);
        case RelationalOp.notEqual:
          return !_exprsEqual(left, right);
        case RelationalOp.lessThan:
          if ((exprToDouble(left), exprToDouble(right)) case (
            final l?,
            final r?,
          )) {
            return l < r;
          }
        case RelationalOp.lessEqual:
          if ((exprToDouble(left), exprToDouble(right)) case (
            final l?,
            final r?,
          )) {
            return l <= r;
          }
        case RelationalOp.greaterThan:
          if ((exprToDouble(left), exprToDouble(right)) case (
            final l?,
            final r?,
          )) {
            return l > r;
          }
        case RelationalOp.greaterEqual:
          if ((exprToDouble(left), exprToDouble(right)) case (
            final l?,
            final r?,
          )) {
            return l >= r;
          }
      }
    }
    throw ArgumentBindingException(
      'Expected boolean condition, got ${unwrapped.toCanonicalText()}',
      offset: offset,
    );
  }

  bool _exprsEqual(Expr a, Expr b) {
    if (a == b) return true;
    if (a is Number && b is Number) {
      if (a is RealNumber || b is RealNumber) {
        final da = exprToDouble(a);
        final db = exprToDouble(b);
        if (da != null && db != null) {
          return (da - db).abs() <=
              1e-12 * math.max(1.0, math.max(da.abs(), db.abs()));
        }
      }
      return a == b;
    }
    return (a - b).simplify(assumptions: assumptions) == IntegerNumber.zero;
  }

  bool _valuesEqual(NablaValue a, NablaValue b) {
    final ua = a is ControlValue ? a.unwrapped : a;
    final ub = b is ControlValue ? b.unwrapped : b;
    if (ua == ub) return true;
    if (ua is ExprValue && ub is ExprValue) {
      return _exprsEqual(ua.expr, ub.expr);
    }
    return false;
  }

  NablaValue _evalBinary(String op, NablaValue lv, NablaValue rv, int offset) {
    if (op == '==') return BoolValue(_valuesEqual(lv, rv));
    if (op == '!=') {
      if (lv is ExprValue &&
          rv is ExprValue &&
          (lv.expr.hasVariable || rv.expr.hasVariable)) {
        return ExprValue(Relational.notEqual(lv.expr, rv.expr));
      }
      return BoolValue(!_valuesEqual(lv, rv));
    }

    if (lv is ExprValue && rv is ExprValue) {
      final l = lv.expr;
      final r = rv.expr;
      return ExprValue(switch (op) {
        '+' => l + r,
        '-' => l - r,
        '*' => l * r,
        '/' => l / r,
        '^' => Pow.of(l, r),
        '=' => Relational.equal(l, r),
        '<' => Relational.lessThan(l, r),
        '<=' => Relational.lessEqual(l, r),
        '>' => Relational.greaterThan(l, r),
        '>=' => Relational.greaterEqual(l, r),
        _ => throw ArgumentBindingException(
          "Unknown operator '$op'",
          offset: offset,
        ),
      });
    }

    if (lv is MatrixValue && rv is MatrixValue) {
      return switch (op) {
        '+' => MatrixValue(lv.matrix + rv.matrix),
        '-' => MatrixValue(lv.matrix - rv.matrix),
        '*' => MatrixValue(lv.matrix * rv.matrix),
        _ => throw ArgumentBindingException(
          "Unsupported matrix operator '$op'",
          offset: offset,
        ),
      };
    }

    if (lv is MatrixValue && rv is ExprValue) {
      return switch (op) {
        '*' => MatrixValue(
          Matrix<Expr>.generate(
            lv.matrix.rowCount,
            lv.matrix.columnCount,
            (r, c) => lv.matrix.getUnchecked(r, c) * rv.expr,
            type: ExprDataType.instance,
          ),
        ),
        '/' => MatrixValue(
          Matrix<Expr>.generate(
            lv.matrix.rowCount,
            lv.matrix.columnCount,
            (r, c) => lv.matrix.getUnchecked(r, c) / rv.expr,
            type: ExprDataType.instance,
          ),
        ),
        '^' => () {
          if (!lv.matrix.isSquare) {
            throw ArgumentBindingException(
              'Matrix power requires a square matrix (${lv.matrix.rowCount}×${lv.matrix.columnCount})',
              offset: offset,
            );
          }
          if (rv.expr case IntegerNumber(asInt: final exp?)) {
            if (exp == -1) {
              final inv = lv.matrix.inverse();
              if (inv == null) {
                throw ArgumentBindingException(
                  'Matrix is singular and cannot be inverted',
                  offset: offset,
                );
              }
              return MatrixValue(inv);
            }
            if (exp >= 0) {
              var acc = Matrix<Expr>.identity(
                lv.matrix.rowCount,
                type: ExprDataType.instance,
              );
              for (var i = 0; i < exp; i++) {
                acc = acc * lv.matrix;
              }
              return MatrixValue(acc);
            }
          }
          throw ArgumentBindingException(
            'Matrix exponent must be an integer >= -1',
            offset: offset,
          );
        }(),
        _ => throw ArgumentBindingException(
          "Unsupported matrix-scalar operator '$op'",
          offset: offset,
        ),
      };
    }

    if (lv is ExprValue && rv is MatrixValue && op == '*') {
      return MatrixValue(
        Matrix<Expr>.generate(
          rv.matrix.rowCount,
          rv.matrix.columnCount,
          (r, c) => lv.expr * rv.matrix.getUnchecked(r, c),
          type: ExprDataType.instance,
        ),
      );
    }

    if (lv is MatrixValue && rv is VectorValue && op == '*') {
      final m = lv.matrix;
      final v = rv.vector;
      if (m.columnCount != v.length) {
        throw ArgumentBindingException(
          'Matrix columns (${m.columnCount}) must match vector length (${v.length})',
          offset: offset,
        );
      }
      return VectorValue(
        Vector<Expr>.generate(m.rowCount, (r) {
          Expr sum = IntegerNumber.zero;
          for (var c = 0; c < m.columnCount; c++) {
            sum = sum + m.getUnchecked(r, c) * v.getUnchecked(c);
          }
          return sum;
        }, type: ExprDataType.instance),
      );
    }

    if (lv is VectorValue && rv is VectorValue) {
      return switch (op) {
        '+' => VectorValue(lv.vector + rv.vector),
        '-' => VectorValue(lv.vector - rv.vector),
        '*' => () {
          if (lv.vector.length != rv.vector.length) {
            throw ArgumentBindingException(
              'Vector lengths must match for dot product (${lv.vector.length} vs ${rv.vector.length})',
              offset: offset,
            );
          }
          return ExprValue(lv.vector.dot(rv.vector));
        }(),
        _ => throw ArgumentBindingException(
          "Unsupported vector operator '$op'",
          offset: offset,
        ),
      };
    }

    if (lv is VectorValue && rv is ExprValue) {
      return switch (op) {
        '*' => VectorValue(
          Vector<Expr>.generate(
            lv.vector.length,
            (i) => lv.vector.getUnchecked(i) * rv.expr,
            type: ExprDataType.instance,
          ),
        ),
        '/' => VectorValue(
          Vector<Expr>.generate(
            lv.vector.length,
            (i) => lv.vector.getUnchecked(i) / rv.expr,
            type: ExprDataType.instance,
          ),
        ),
        _ => throw ArgumentBindingException(
          "Unsupported vector-scalar operator '$op'",
          offset: offset,
        ),
      };
    }

    if (lv is ExprValue && rv is VectorValue && op == '*') {
      return VectorValue(
        Vector<Expr>.generate(
          rv.vector.length,
          (i) => lv.expr * rv.vector.getUnchecked(i),
          type: ExprDataType.instance,
        ),
      );
    }

    throw ArgumentBindingException(
      "Cannot apply '$op' to '${lv.kind}' and '${rv.kind}'",
      offset: offset,
    );
  }

  NablaValue _evalIndex(
    NablaValue target,
    List<Object> rawIndices,
    int offset,
  ) {
    int normalize(int raw, int length, String kind) {
      final idx = raw < 0 ? raw + length : raw;
      if (idx < 0 || idx >= length) {
        throw ArgumentBindingException(
          'Index $raw out of bounds for $kind of length $length',
          offset: offset,
        );
      }
      return idx;
    }

    NablaValue cellToNabla(Object? raw) => switch (raw) {
      null => const InfoValue('null'),
      final int v => ExprValue(IntegerNumber.of(v)),
      final double v => ExprValue(RealNumber.fromDouble(v)),
      final bool v => BoolValue(v),
      final String v => StringValue(v),
      _ => StringValue('$raw'),
    };

    if (target is TableValue) {
      final df = target.dataFrame;
      if (rawIndices.length != 1) {
        throw ArgumentBindingException(
          'Table indexing expects 1 index (column name or row index), got ${rawIndices.length}',
          offset: offset,
        );
      }
      final key = rawIndices[0];
      if (key is String) {
        if (!df.containsColumn(key)) {
          throw ArgumentBindingException(
            "Unknown table column '$key'",
            offset: offset,
          );
        }
        final col = df[key];
        final values = [for (var i = 0; i < col.length; i++) col[i]];
        final allNonNullNum =
            values.isNotEmpty && values.every((v) => v is num);
        if (allNonNullNum) {
          return VectorValue(
            Vector<Expr>.generate(values.length, (i) {
              final v = values[i]! as num;
              return v is int
                  ? IntegerNumber.of(v)
                  : RealNumber.fromDouble(v.toDouble());
            }, type: ExprDataType.instance),
          );
        }
        return ListValue([for (final v in values) cellToNabla(v)]);
      }
      final r = normalize(key as int, df.rowCount, 'table row');
      return ListValue([for (final col in df.columns) cellToNabla(col[r])]);
    }

    final indices = <int>[
      for (final idx in rawIndices)
        if (idx is int)
          idx
        else
          throw ArgumentBindingException(
            "String index '$idx' is only supported on tables",
            offset: offset,
          ),
    ];

    switch (target) {
      case VectorValue(:final vector):
        if (indices.length != 1) {
          throw ArgumentBindingException(
            'Vector indexing expects 1 index, got ${indices.length}',
            offset: offset,
          );
        }
        return ExprValue(
          vector.getUnchecked(normalize(indices[0], vector.length, 'vector')),
        );
      case ListValue(:final elements):
        if (indices.length != 1) {
          throw ArgumentBindingException(
            'List indexing expects 1 index, got ${indices.length}',
            offset: offset,
          );
        }
        return elements[normalize(indices[0], elements.length, 'list')];
      case MatrixValue(:final matrix):
        if (indices.length == 1) {
          final r = normalize(indices[0], matrix.rowCount, 'matrix row');
          return VectorValue(
            Vector<Expr>.generate(
              matrix.columnCount,
              (c) => matrix.getUnchecked(r, c),
              type: ExprDataType.instance,
            ),
          );
        }
        if (indices.length == 2) {
          final r = normalize(indices[0], matrix.rowCount, 'matrix row');
          final c = normalize(indices[1], matrix.columnCount, 'matrix column');
          return ExprValue(matrix.getUnchecked(r, c));
        }
        throw ArgumentBindingException(
          'Matrix indexing expects 1 or 2 indices, got ${indices.length}',
          offset: offset,
        );
      case StringValue(:final value):
        if (indices.length != 1) {
          throw ArgumentBindingException(
            'String indexing expects 1 index, got ${indices.length}',
            offset: offset,
          );
        }
        final i = normalize(indices[0], value.length, 'string');
        return StringValue(value[i]);
      default:
        throw ArgumentBindingException(
          "Cannot index value of type '${target.kind}'",
          offset: offset,
        );
    }
  }
}
