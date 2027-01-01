import 'package:collection/collection.dart';
import 'package:data/symbolic.dart';

import '../../../shared/assumptions.dart';
import '../language/ast.dart';
import '../language/grammar.dart';
import '../language/signature.dart';
import 'serialization.dart';
import 'value.dart';

/// How complex numbers are formatted in the notebook.
enum ComplexDisplayMode { rectangular, polar }

/// Parses a [VariableAssumption] name case-insensitively, throwing
/// [ArgumentBindingException] on unknown names.
VariableAssumption parseVariableAssumption(String name) =>
    VariableAssumption.tryParse(name) ??
    (throw ArgumentBindingException(
      "Unknown assumption '$name'. Expected one of: ${VariableAssumption.allNames.join(', ')}",
    ));

/// Parses serialized [Relational] expressions from a JSON list.
List<Relational> parseAssumedRelations(List<Object?>? rawRelations) {
  if (rawRelations == null || rawRelations.isEmpty) return const [];
  final relations = <Relational>[];
  for (final raw in rawRelations) {
    if (raw is String) {
      final parsed = Expr.tryParse(raw);
      if (parsed is Relational) relations.add(parsed);
    }
  }
  return relations;
}

/// Parses serialized per-variable assumptions from a JSON map.
Map<String, VariableAssumption> parseVariableAssumptions(
  Map<String, Object?>? rawAssumptions,
) {
  if (rawAssumptions == null || rawAssumptions.isEmpty) return const {};
  return {
    for (final entry in rawAssumptions.entries)
      entry.key: VariableAssumption.values.firstWhere(
        (a) => a.name == entry.value,
        orElse: () => VariableAssumption.unknown,
      ),
  };
}

/// Persistent notebook evaluation and display settings.
final class NotebookSettings {
  const new({
    this.autoSimplify = true,
    this.digits = 10,
    this.complexDisplay = ComplexDisplayMode.rectangular,
    this.domain = VariableDomain.complex,
    this.variableAssumptions = const {},
    this.assumedRelations = const [],
    this.timeoutMs = 5000,
  });

  factory fromJson(Map<String, Object?> json) => NotebookSettings(
    autoSimplify: json['autoSimplify'] as bool? ?? true,
    digits: (json['digits'] as num?)?.toInt() ?? 10,
    complexDisplay: ComplexDisplayMode.values.firstWhere(
      (m) => m.name == json['complexDisplay'],
      orElse: () => ComplexDisplayMode.rectangular,
    ),
    domain: VariableDomain.values.firstWhere(
      (d) => d.name == json['domain'],
      orElse: () => VariableDomain.complex,
    ),
    variableAssumptions: parseVariableAssumptions(
      json['variableAssumptions'] as Map<String, Object?>?,
    ),
    assumedRelations: parseAssumedRelations(
      json['assumedRelations'] as List<Object?>?,
    ),
    timeoutMs: (json['timeoutMs'] as num?)?.toInt() ?? 5000,
  );

  final bool autoSimplify;
  final int digits;
  final ComplexDisplayMode complexDisplay;
  final VariableDomain domain;
  final Map<String, VariableAssumption> variableAssumptions;
  final List<Relational> assumedRelations;
  final int timeoutMs;

  /// Builds symbolic [Assumptions] from the active default domain, variable
  /// assumptions, and relational constraints.
  Assumptions toAssumptions() {
    var result = Assumptions(defaultDomain: domain);
    for (final entry in variableAssumptions.entries) {
      result = entry.value.applyTo(result, entry.key);
    }
    for (final rel in assumedRelations) {
      result = result.withRelation(rel);
    }
    return result;
  }

  /// Returns a copy of these settings with the specified fields replaced.
  NotebookSettings copyWith({
    bool? autoSimplify,
    int? digits,
    ComplexDisplayMode? complexDisplay,
    VariableDomain? domain,
    Map<String, VariableAssumption>? variableAssumptions,
    List<Relational>? assumedRelations,
    int? timeoutMs,
  }) => NotebookSettings(
    autoSimplify: autoSimplify ?? this.autoSimplify,
    digits: digits ?? this.digits,
    complexDisplay: complexDisplay ?? this.complexDisplay,
    domain: domain ?? this.domain,
    variableAssumptions: variableAssumptions ?? this.variableAssumptions,
    assumedRelations: assumedRelations ?? this.assumedRelations,
    timeoutMs: timeoutMs ?? this.timeoutMs,
  );

  /// Serializes these settings to a JSON-compatible map.
  Map<String, Object?> toJson() => {
    'autoSimplify': autoSimplify,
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
    final stmt = NablaGrammar().parse(source) as FunctionDefStatement;
    return UserFunction(
      name: stmt.name,
      params: stmt.params,
      body: stmt.body,
      source: source,
    );
  }

  final String name;
  final List<ParamDef> params;
  final NablaNode body;
  final String source;

  /// Builds a [FunctionSignature] for [ArgumentBinder] and autocomplete hints.
  FunctionSignature toSignature(
    NablaValue Function(NablaNode node) evalDefault,
  ) {
    final positional = <ParamSpec>[];
    final named = <ParamSpec>[];
    for (final p in params) {
      final defVal = p.defaultExpr == null ? null : evalDefault(p.defaultExpr!);
      switch (p.kind) {
        case ParamKind.named:
          named.add(
            ParamSpec.named(
              p.name,
              type: ParamType.any,
              required: defVal == null,
              defaultValue: defVal,
            ),
          );
        case ParamKind.optionalPositional:
          positional.add(
            ParamSpec.optional(
              p.name,
              type: ParamType.any,
              defaultValue: defVal,
            ),
          );
        case ParamKind.positional:
          positional.add(ParamSpec.positional(p.name, type: ParamType.any));
      }
    }
    return FunctionSignature(positional: positional, named: named);
  }

  /// Formats this function's declaration signature
  /// (e.g. `f(x, [a = 1, b = 2], {scale = 2})`).
  String formatSignature() => '$name(${formatParamDefs(params)})';

  /// Serializes this user function to a JSON-compatible map.
  Map<String, Object?> toJson() => {'name': name, 'source': source};
}

/// Mutable evaluation environment holding bound variables, user functions, and
/// [NotebookSettings].
final class Environment {
  new({
    Map<String, NablaValue>? variables,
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

  final Map<String, NablaValue> variables;
  final Map<String, UserFunction> functions;
  NotebookSettings settings;

  /// Clears all bound variables, user functions, and variable assumptions.
  void clear() {
    variables.clear();
    functions.clear();
    settings = settings.copyWith(
      variableAssumptions: const {},
      assumedRelations: const [],
    );
  }

  /// Clears the specified variable, function, or assumption [names] and returns
  /// the names that were actually removed.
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

  /// Returns a shallow copy of this environment with independent variable and
  /// function maps.
  Environment clone() => Environment(
    variables: Map<String, NablaValue>.of(variables),
    functions: Map<String, UserFunction>.of(functions),
    settings: settings,
  );

  /// Serializes this environment to a JSON-compatible map, optionally skipping
  /// variable names in [omitVariables].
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
