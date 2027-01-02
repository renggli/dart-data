import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

import '../../../shared/assumptions.dart';
import '../language/signature.dart';
import '../model/environment.dart';
import '../model/value.dart';
import 'commands/algebra.dart';
import 'commands/calculus.dart';
import 'commands/complex.dart';
import 'commands/data.dart';
import 'commands/distributions.dart';
import 'commands/interactive.dart';
import 'commands/linear.dart';
import 'commands/numbers.dart';
import 'commands/numeric.dart';
import 'commands/plot.dart';
import 'commands/session.dart';
import 'commands/stats.dart';

/// Category of a notebook command for grouping in help and autocomplete.
enum CommandCategory {
  algebra('Algebra'),
  calculus('Calculus'),
  plot('Plotting'),
  interactive('Interactive'),
  numeric('Numeric'),
  distributions('Distributions'),
  stats('Statistics'),
  data('Data'),
  linear('Linear algebra'),
  complex('Complex'),
  numbers('Numbers'),
  session('Session');

  new(this.label);

  final String label;
}

/// Target plot dimension for composable plot layer commands.
enum PlotLayerDim { d2, d3 }

/// Execution context passed to every command handler.
abstract interface class EvaluatorContext {
  /// Mutable session environment storing variables, functions, and settings.
  Environment get environment;

  /// Effective symbolic domain and relational assumptions for evaluation.
  Assumptions get assumptions;

  /// Registry of all built-in notebook commands.
  CommandRegistry get registry;

  /// Records a domain or property [assumption] for [variable].
  void recordAssumption(String variable, VariableAssumption assumption);

  /// Records a relational constraint [relation] (e.g. `x > 0`).
  void recordRelationAssumption(Relational relation);

  /// Whether [variable] is currently treated as an unknown dependent function
  /// (e.g. inside `solveOde`), so `derivative(variable, ...)` constructs an
  /// unevaluated [Derivative] node.
  bool isUnevaluatedDerivativeTarget(String variable);

  /// Evaluates a named user-defined function (or unary/binary built-in math
  /// function) with numeric [args], returning `null` if unknown or if any
  /// argument is non-finite.
  NablaValue? evalCallbackFunction(String name, List<double> args);
}

/// Declarative definition of a notebook command.
final class Command {
  const new({
    required this.name,
    required this.category,
    required this.signature,
    required this.doc,
    required this.run,
    this.examples = const [],
    this.preserveForm = false,
    this.plotLayerDim,
    this.chipLabel,
    this.appliesTo,
    this.buildChipCall,
  });

  final String name;
  final CommandCategory category;
  final FunctionSignature signature;
  final String doc;
  final NablaValue Function(BoundArgs args, EvaluatorContext ctx) run;
  final List<String> examples;
  final bool preserveForm;

  /// Non-null for composable layer commands targeting 2D (`plot`) or 3D (`plot3D`).
  final PlotLayerDim? plotLayerDim;
  final String? chipLabel;
  final bool Function(NablaValue value)? appliesTo;
  final String Function(String input, NablaValue value)? buildChipCall;
}

/// Registry of all built-in notebook commands.
final class CommandRegistry {
  new() {
    for (final cmd in [
      ...algebraCommands,
      ...calculusCommands,
      ...plotCommands,
      ...interactiveCommands,
      ...numericCommands,
      ...distributionCommands,
      ...statsCommands,
      ...dataCommands,
      ...linearCommands,
      ...complexCommands,
      ...numbersCommands,
      ...sessionCommands,
    ]) {
      _byName[cmd.name] = cmd;
      _canonical.add(cmd);
    }
  }

  final Map<String, Command> _byName = {};
  final List<Command> _canonical = [];

  /// Unmodifiable list of all registered commands in canonical order.
  List<Command> get all => List.unmodifiable(_canonical);

  /// Unmodifiable set of all registered command names.
  Set<String> get allNames => Set.unmodifiable(_byName.keys);

  /// Looks up a command by its canonical [name], or returns `null`.
  Command? lookup(String name) => _byName[name];
}

/// Helper to infer the primary free variable of [expr], defaulting to `'x'`.
String inferVariable(Expr expr, [String? explicit]) {
  if (explicit != null) return explicit;
  final vars = expr.freeVariables;
  if (vars.isEmpty) return 'x';
  if (vars.contains('x')) return 'x';
  if (vars.contains('t')) return 't';
  if (vars.contains('z')) return 'z';
  final sorted = vars.toList()..sort();
  return sorted.first;
}

/// Builds temporary [Assumptions] from a single assumption [name] applied to
/// [variables] (or as the default domain for the 5 core domains).
Assumptions assumptionsForName(String name, Iterable<String> variables) {
  final parsed = parseVariableAssumption(name);
  var base = switch (parsed) {
    VariableAssumption.unknown => const Assumptions(
      defaultDomain: VariableDomain.unknown,
    ),
    VariableAssumption.complex => const Assumptions(
      defaultDomain: VariableDomain.complex,
    ),
    VariableAssumption.real => const Assumptions(
      defaultDomain: VariableDomain.real,
    ),
    VariableAssumption.positive => const Assumptions(
      defaultDomain: VariableDomain.positive,
    ),
    VariableAssumption.integer => const Assumptions(
      defaultDomain: VariableDomain.integer,
    ),
    _ => const Assumptions(defaultDomain: VariableDomain.real),
  };
  for (final v in variables) {
    base = parsed.applyTo(base, v);
  }
  return base;
}

/// Converts a symbolic [Matrix] of [Expr] entries to a dense `float64` matrix,
/// throwing [ArgumentBindingException] if any entry is not a finite real number.
Matrix<double> exprMatrixToDouble(Matrix<Expr> m, {String label = 'matrix'}) =>
    Matrix<double>.generate(m.rowCount, m.columnCount, (r, c) {
      final e = m.getUnchecked(r, c);
      return exprToDouble(e) ??
          (throw ArgumentBindingException(
            'Expected real numeric $label entries (got $e)',
          ));
    }, type: DataType.float64);

/// Converts a dense `double` [Matrix] into a symbolic [Matrix] of [Expr]
/// entries.
Matrix<Expr> doubleMatrixToExpr(Matrix<double> m) => Matrix<Expr>.generate(
  m.rowCount,
  m.columnCount,
  (r, c) => RealNumber.fromDouble(m.getUnchecked(r, c)),
  type: ExprDataType.instance,
);

/// Converts a dense `double` [Vector] into a symbolic [Vector] of [Expr]
/// entries.
Vector<Expr> doubleVectorToExpr(Vector<double> v) => Vector<Expr>.generate(
  v.length,
  (i) => RealNumber.fromDouble(v.getUnchecked(i)),
  type: ExprDataType.instance,
);

/// Converts a numeric `List<double>` into a symbolic [Vector] of [Expr]
/// entries.
Vector<Expr> doubleListToExprVector(List<double> values) =>
    Vector<Expr>.generate(
      values.length,
      (i) => RealNumber.fromDouble(values[i]),
      type: ExprDataType.instance,
    );
