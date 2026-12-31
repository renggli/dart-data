import 'package:collection/collection.dart';
import 'package:data/symbolic.dart';

import '../language/ast.dart';
import '../language/grammar.dart';
import '../language/signature.dart';
import 'serialization.dart';
import 'value.dart';

/// How complex numbers are formatted in the notebook.
enum ComplexDisplayMode { rectangular, polar }

/// All 11 per-variable symbolic assumptions supported by [Assumptions].
enum VariableAssumption {
  unknown,
  complex,
  real,
  positive,
  nonNegative,
  negative,
  nonPositive,
  nonZero,
  integer,
  even,
  odd,
}

/// Canonical list of all 11 variable assumption names for help and validation.
const List<String> allAssumptionNames = [
  'unknown',
  'complex',
  'real',
  'positive',
  'nonNegative',
  'negative',
  'nonPositive',
  'nonZero',
  'integer',
  'even',
  'odd',
];

/// Parses a [VariableAssumption] name case-insensitively.
VariableAssumption parseVariableAssumption(String name) => switch (name
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[-_\s]'), '')) {
  'unknown' => VariableAssumption.unknown,
  'complex' => VariableAssumption.complex,
  'real' => VariableAssumption.real,
  'positive' => VariableAssumption.positive,
  'nonnegative' => VariableAssumption.nonNegative,
  'negative' => VariableAssumption.negative,
  'nonpositive' => VariableAssumption.nonPositive,
  'nonzero' => VariableAssumption.nonZero,
  'integer' => VariableAssumption.integer,
  'even' => VariableAssumption.even,
  'odd' => VariableAssumption.odd,
  _ => throw ArgumentBindingException(
    "Unknown assumption '$name'. Expected one of: ${allAssumptionNames.join(', ')}",
  ),
};

/// Applies [assumption] for [variable] onto [base].
Assumptions applyVariableAssumption(
  Assumptions base,
  String variable,
  VariableAssumption assumption,
) => switch (assumption) {
  VariableAssumption.unknown => base.withDomain(
    variable,
    VariableDomain.unknown,
  ),
  VariableAssumption.complex => base.withComplex(variable),
  VariableAssumption.real => base.withReal(variable),
  VariableAssumption.positive => base.withPositive(variable),
  VariableAssumption.nonNegative => base.withNonNegative(variable),
  VariableAssumption.negative => base.withNegative(variable),
  VariableAssumption.nonPositive => base.withNonPositive(variable),
  VariableAssumption.nonZero => base.withNonZero(variable),
  VariableAssumption.integer => base.withInteger(variable),
  VariableAssumption.even => base.withEven(variable),
  VariableAssumption.odd => base.withOdd(variable),
};

/// Persistent notebook evaluation and display settings.
final class NotebookSettings {
  const new({
    this.autoSimplify = true,
    this.implicitMultiplication = true,
    this.approxMode = false,
    this.digits = 10,
    this.complexDisplay = ComplexDisplayMode.rectangular,
    this.domain = VariableDomain.complex,
    this.variableAssumptions = const {},
    this.assumedRelations = const [],
    this.timeoutMs = 5000,
  });

  factory fromJson(Map<String, Object?> json) {
    final rawAssumptions =
        json['variableAssumptions'] as Map<String, Object?>? ?? const {};
    final rawRelations = json['assumedRelations'] as List<Object?>? ?? const [];
    final relations = <Relational>[];
    for (final raw in rawRelations) {
      if (raw is String) {
        final parsed = Expr.tryParse(raw);
        if (parsed is Relational) relations.add(parsed);
      }
    }
    return NotebookSettings(
      autoSimplify: json['autoSimplify'] as bool? ?? true,
      implicitMultiplication: json['implicitMultiplication'] as bool? ?? true,
      approxMode: json['approxMode'] as bool? ?? false,
      digits: (json['digits'] as num?)?.toInt() ?? 10,
      complexDisplay: ComplexDisplayMode.values.firstWhere(
        (m) => m.name == json['complexDisplay'],
        orElse: () => ComplexDisplayMode.rectangular,
      ),
      domain: VariableDomain.values.firstWhere(
        (d) => d.name == json['domain'],
        orElse: () => VariableDomain.complex,
      ),
      variableAssumptions: {
        for (final entry in rawAssumptions.entries)
          entry.key: VariableAssumption.values.firstWhere(
            (a) => a.name == entry.value,
            orElse: () => VariableAssumption.unknown,
          ),
      },
      assumedRelations: relations,
      timeoutMs: (json['timeoutMs'] as num?)?.toInt() ?? 5000,
    );
  }

  final bool autoSimplify;
  final bool implicitMultiplication;
  final bool approxMode;
  final int digits;
  final ComplexDisplayMode complexDisplay;
  final VariableDomain domain;
  final Map<String, VariableAssumption> variableAssumptions;
  final List<Relational> assumedRelations;
  final int timeoutMs;

  Assumptions toAssumptions() {
    var result = Assumptions(defaultDomain: domain);
    for (final entry in variableAssumptions.entries) {
      result = applyVariableAssumption(result, entry.key, entry.value);
    }
    for (final rel in assumedRelations) {
      result = result.withRelation(rel);
    }
    return result;
  }

  NotebookSettings copyWith({
    bool? autoSimplify,
    bool? implicitMultiplication,
    bool? approxMode,
    int? digits,
    ComplexDisplayMode? complexDisplay,
    VariableDomain? domain,
    Map<String, VariableAssumption>? variableAssumptions,
    List<Relational>? assumedRelations,
    int? timeoutMs,
  }) => NotebookSettings(
    autoSimplify: autoSimplify ?? this.autoSimplify,
    implicitMultiplication:
        implicitMultiplication ?? this.implicitMultiplication,
    approxMode: approxMode ?? this.approxMode,
    digits: digits ?? this.digits,
    complexDisplay: complexDisplay ?? this.complexDisplay,
    domain: domain ?? this.domain,
    variableAssumptions: variableAssumptions ?? this.variableAssumptions,
    assumedRelations: assumedRelations ?? this.assumedRelations,
    timeoutMs: timeoutMs ?? this.timeoutMs,
  );

  Map<String, Object?> toJson() => {
    'autoSimplify': autoSimplify,
    'implicitMultiplication': implicitMultiplication,
    'approxMode': approxMode,
    'digits': digits,
    'complexDisplay': complexDisplay.name,
    'domain': domain.name,
    'variableAssumptions': {
      for (final entry in variableAssumptions.entries)
        entry.key: entry.value.name,
    },
    if (assumedRelations.isNotEmpty)
      'assumedRelations': [for (final r in assumedRelations) r.toString()],
    'timeoutMs': timeoutMs,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NotebookSettings &&
          autoSimplify == other.autoSimplify &&
          implicitMultiplication == other.implicitMultiplication &&
          approxMode == other.approxMode &&
          digits == other.digits &&
          complexDisplay == other.complexDisplay &&
          domain == other.domain &&
          timeoutMs == other.timeoutMs &&
          const MapEquality<String, VariableAssumption>().equals(
            variableAssumptions,
            other.variableAssumptions,
          ) &&
          const ListEquality<Relational>().equals(
            assumedRelations,
            other.assumedRelations,
          ));

  @override
  int get hashCode => Object.hash(
    autoSimplify,
    implicitMultiplication,
    approxMode,
    digits,
    complexDisplay,
    domain,
    timeoutMs,
    const MapEquality<String, VariableAssumption>().hash(variableAssumptions),
    const ListEquality<Relational>().hash(assumedRelations),
  );
}

/// User-defined function with optional positional and named parameters.
final class UserFunction {
  const new({
    required this.name,
    required this.params,
    required this.body,
    required this.source,
  });

  factory fromJson(Map<String, Object?> json) {
    final source = json['source']! as String;
    final stmt = CalcGrammar().parse(source) as FunctionDefStatement;
    return UserFunction(
      name: stmt.name,
      params: stmt.params,
      body: stmt.body,
      source: source,
    );
  }

  final String name;
  final List<ParamDef> params;
  final CalcNode body;
  final String source;

  /// Builds a [FunctionSignature] for [ArgumentBinder] and autocomplete hints.
  FunctionSignature toSignature(CalcValue Function(CalcNode node) evalDefault) {
    final positional = <ParamSpec>[];
    final named = <ParamSpec>[];
    for (final p in params) {
      final defVal = p.defaultExpr == null ? null : evalDefault(p.defaultExpr!);
      if (p.isNamed) {
        named.add(
          ParamSpec.named(
            p.name,
            type: ParamType.any,
            required: defVal == null,
            defaultValue: defVal,
          ),
        );
      } else if (p.isOptionalPositional) {
        positional.add(
          ParamSpec.optional(p.name, type: ParamType.any, defaultValue: defVal),
        );
      } else {
        positional.add(ParamSpec.positional(p.name, type: ParamType.any));
      }
    }
    return FunctionSignature(positional: positional, named: named);
  }

  String formatSignature() => '$name(${params.join(', ')})';

  Map<String, Object?> toJson() => {'name': name, 'source': source};
}

/// Mutable evaluation environment holding bound variables, user functions, and
/// [NotebookSettings].
final class Environment {
  new({
    Map<String, CalcValue>? variables,
    Map<String, UserFunction>? functions,
    NotebookSettings? settings,
  }) : variables = variables ?? {},
       functions = functions ?? {},
       settings = settings ?? const NotebookSettings();

  factory fromJson(Map<String, Object?> json) {
    final rawVars = json['variables'] as Map<String, Object?>? ?? const {};
    final rawFuncs = json['functions'] as Map<String, Object?>? ?? const {};
    final rawSettings = json['settings'] as Map<String, Object?>?;
    return Environment(
      variables: {
        for (final entry in rawVars.entries)
          entry.key: valueFromJson(entry.value! as Map<String, Object?>),
      },
      functions: {
        for (final entry in rawFuncs.entries)
          entry.key: UserFunction.fromJson(
            entry.value! as Map<String, Object?>,
          ),
      },
      settings: rawSettings == null
          ? const NotebookSettings()
          : NotebookSettings.fromJson(rawSettings),
    );
  }

  final Map<String, CalcValue> variables;
  final Map<String, UserFunction> functions;
  NotebookSettings settings;

  void clear() {
    variables.clear();
    functions.clear();
    settings = settings.copyWith(
      variableAssumptions: const {},
      assumedRelations: const [],
    );
  }

  List<String> clearNames(Iterable<String> names) {
    final nameSet = names.toSet();
    final removed = <String>[];
    final nextAssumptions = Map<String, VariableAssumption>.of(
      settings.variableAssumptions,
    );
    final nextRelations = <Relational>[];
    final removedRelVars = <String>{};
    for (final rel in settings.assumedRelations) {
      final hitVars = rel.freeVariables.intersection(nameSet);
      if (hitVars.isNotEmpty) {
        removedRelVars.addAll(hitVars);
      } else {
        nextRelations.add(rel);
      }
    }
    for (final name in names) {
      var hit = false;
      if (variables.remove(name) != null) hit = true;
      if (functions.remove(name) != null) hit = true;
      if (nextAssumptions.remove(name) != null) hit = true;
      if (removedRelVars.contains(name)) hit = true;
      if (hit) removed.add(name);
    }
    settings = settings.copyWith(
      variableAssumptions: nextAssumptions,
      assumedRelations: nextRelations,
    );
    return removed;
  }

  Environment clone() => Environment(
    variables: Map<String, CalcValue>.of(variables),
    functions: Map<String, UserFunction>.of(functions),
    settings: settings,
  );

  Map<String, Object?> toJson({Set<String> omitVariables = const {}}) => {
    'variables': {
      for (final entry in variables.entries)
        if (!omitVariables.contains(entry.key))
          entry.key: valueToJson(entry.value),
    },
    'functions': {
      for (final entry in functions.entries) entry.key: entry.value.toJson(),
    },
    'settings': settings.toJson(),
  };
}
