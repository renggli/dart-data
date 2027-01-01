import 'package:data/symbolic.dart';

import '../../../../shared/assumptions.dart';
import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

/// Session state, assumptions, control flow, formatting, bytecode inspection,
/// and inline help commands.
final List<Command> sessionCommands = [
  Command(
    name: 'clear',
    category: CommandCategory.session,
    signature: const FunctionSignature(
      variadic: true,
      variadicType: ParamType.symbol,
    ),
    doc: 'Clears one or more bound variables, user functions, or assumptions.',
    examples: ['clear(a, b)'],
    run: (args, ctx) {
      final names = args.rest.cast<String>();
      if (names.isEmpty) {
        return const InfoValue('Specify variable or function names to clear.');
      }
      final removed = ctx.environment.clearNames(names);
      return InfoValue(
        removed.isEmpty ? 'Nothing cleared.' : 'Cleared: ${removed.join(', ')}',
      );
    },
  ),
  Command(
    name: 'clearAll',
    category: CommandCategory.session,
    signature: const FunctionSignature(),
    doc: 'Clears all variables, user functions, and variable assumptions.',
    examples: ['clearAll()'],
    run: (_, ctx) {
      ctx.environment.clear();
      return const InfoValue(
        'Cleared all variables, functions, and assumptions.',
      );
    },
  ),
  Command(
    name: 'variables',
    category: CommandCategory.session,
    signature: const FunctionSignature(),
    doc: 'Lists all bound variables, user functions, and assumptions.',
    examples: ['variables()'],
    run: (_, ctx) {
      final buf = StringBuffer();
      if (ctx.environment.variables.isNotEmpty) {
        buf.writeln('Variables:');
        for (final entry in ctx.environment.variables.entries) {
          buf.writeln('  ${entry.key} := ${entry.value.toCanonicalText()}');
        }
      }
      if (ctx.environment.functions.isNotEmpty) {
        buf.writeln('Functions:');
        for (final fn in ctx.environment.functions.values) {
          buf.writeln('  ${fn.source}');
        }
      }
      if (ctx.environment.settings.variableAssumptions.isNotEmpty ||
          ctx.environment.settings.assumedRelations.isNotEmpty) {
        buf.writeln('Assumptions:');
        for (final entry
            in ctx.environment.settings.variableAssumptions.entries) {
          buf.writeln('  ${entry.key}: ${entry.value.name}');
        }
        for (final rel in ctx.environment.settings.assumedRelations) {
          buf.writeln('  $rel');
        }
      }
      if (buf.isEmpty) {
        return const InfoValue(
          'No variables, functions, or assumptions defined.',
        );
      }
      return InfoValue(buf.toString().trimRight(), title: 'Session State');
    },
  ),
  Command(
    name: 'assume',
    category: CommandCategory.session,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('target', type: ParamType.any),
        ParamSpec.optional(
          'assumption',
          type: ParamType.string,
          enumValues: VariableAssumption.allNames,
        ),
      ],
    ),
    doc: 'Sets a domain/property assumption (`assume(x, \'positive\')`) or relational constraint (`assume(x > 2)`).',
    examples: ["assume(x, 'positive')", "assume(n, 'even')", 'assume(x > 2)'],
    run: (_, _) => throw StateError('assume() is handled by NablaEvaluator'),
  ),
  Command(
    name: 'if',
    category: CommandCategory.session,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('condition', type: ParamType.any),
        ParamSpec.positional('thenValue', type: ParamType.any),
        ParamSpec.positional('elseValue', type: ParamType.any),
      ],
    ),
    doc: 'Evaluates thenValue when condition is true, otherwise evaluates elseValue lazily.',
    examples: ["if(2 > 1, 'yes', 'no')", 'if(1 + 1 == 2, 10, 0)'],
    run: (_, _) => throw StateError('if() is evaluated lazily'),
  ),
  Command(
    name: 'match',
    category: CommandCategory.session,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('value', type: ParamType.any)],
      named: [ParamSpec.named('default', type: ParamType.any)],
      variadic: true,
      variadicType: ParamType.any,
    ),
    doc: 'Matches value against pattern/result pairs lazily, returning the first matching branch or an optional default.',
    examples: [
      "match('exp', 'normal', NormalDistribution(0, 1), 'exp', ExponentialDistribution(1), UniformDistribution(0, 1))",
    ],
    run: (_, _) => throw StateError('match() is evaluated lazily'),
  ),
  Command(
    name: 'try',
    category: CommandCategory.session,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression', type: ParamType.any),
        ParamSpec.optional('fallback', type: ParamType.any),
      ],
    ),
    doc: 'Evaluates expression and returns fallback (default \'—\') if evaluation fails.',
    examples: [
      "try(inverse([[1, 1], [1, 1]]), 'singular')",
      "try(solve(x^2 = 4, x), 'none')",
    ],
    run: (_, _) => throw StateError('try() is evaluated lazily'),
  ),
  Command(
    name: 'latex',
    category: CommandCategory.session,
    signature: _valueSignature,
    doc: 'Returns the LaTeX string representation of any notebook value.',
    examples: ['latex(integrate(sin(x), x))', 'latex([[1, 2], [3, 4]])'],
    run: (args, _) => StringValue((args.raw('value')! as CalcValue).toLatex()),
  ),
  Command(
    name: 'mathMl',
    category: CommandCategory.session,
    signature: _valueSignature,
    doc: 'Returns the W3C MathML markup string of any notebook value.',
    examples: ['mathMl(x^2 / (x + 1))'],
    run: (args, _) =>
        StringValue((args.raw('value')! as CalcValue).toMathMl(display: false)),
  ),
  Command(
    name: 'format',
    category: CommandCategory.session,
    signature: _valueSignature,
    doc: 'Returns the canonical plain-text string representation of any notebook value.',
    examples: ['format((x + 1)^2)'],
    run: (args, _) =>
        StringValue((args.raw('value')! as CalcValue).toCanonicalText()),
  ),
  Command(
    name: 'bytecode',
    category: CommandCategory.session,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variables', type: ParamType.symbolList),
      ],
    ),
    doc: 'Compiles an expression to the flat-register bytecode VM and returns its disassembly.',
    examples: ['bytecode(sin(x)^2 + cos(x)^2, [x])', 'bytecode(x^2 + y^2)'],
    run: (args, ctx) {
      final expr = args.expr('expression');
      final vars = args.has('variables')
          ? args.symbolList('variables')
          : (expr.freeVariables.toList()..sort());
      final vm = expr.toBytecode(variables: vars, assumptions: ctx.assumptions);
      final buf = StringBuffer()
        ..writeln(
          'Registers: ${vm.registerCount} · Instructions: ${vm.instructionCount} '
          '· Constants: ${vm.constCount} · Shared (CSE): ${vm.sharedCount}',
        )
        ..writeln('Variables: [${vm.variables.join(', ')}]')
        ..writeln();
      for (final line in vm.disassemble()) {
        buf.writeln(line);
      }
      return InfoValue(buf.toString().trimRight(), title: 'Bytecode VM');
    },
  ),
  Command(
    name: 'help',
    category: CommandCategory.session,
    signature: const FunctionSignature(
      positional: [ParamSpec.optional('name', type: ParamType.string)],
    ),
    doc: 'Displays documentation for a command or built-in function, or lists all available names.',
    examples: ['help()', "help('integrate')", "help('sin')"],
    run: (args, ctx) {
      final name = args.stringOrNull('name')?.trim();
      if (name != null && name.isNotEmpty) {
        final cmd = ctx.registry.lookup(name);
        if (cmd != null) {
          final buf = StringBuffer()
            ..writeln(cmd.signature.format(cmd.name))
            ..writeln(cmd.doc);
          if (cmd.examples.isNotEmpty) {
            buf.writeln('Examples: ${cmd.examples.join(' | ')}');
          }
          return InfoValue(buf.toString().trimRight(), title: cmd.name);
        }
        final fn = _standardFunctionsByName[name];
        if (fn != null) {
          final buf = StringBuffer()
            ..writeln('${fn.name}(${fn.params.join(', ')})')
            ..writeln(fn.doc);
          return InfoValue(buf.toString().trimRight(), title: fn.name);
        }
        return ErrorValue("Unknown command or function '$name'");
      }
      final grouped = <CommandCategory, List<String>>{};
      for (final cmd in ctx.registry.all) {
        grouped.putIfAbsent(cmd.category, () => []).add(cmd.name);
      }
      final buf = StringBuffer();
      for (final entry in grouped.entries) {
        buf.writeln('${entry.key.label}: ${entry.value.join(', ')}');
      }
      final commandNames = ctx.registry.allNames;
      final builtinFunctions = [
        for (final fn in ExprSyntax.standardFunctions)
          if (!commandNames.contains(fn.name)) fn.name,
      ];
      if (builtinFunctions.isNotEmpty) {
        buf.writeln('Functions: ${builtinFunctions.join(', ')}');
      }
      return InfoValue(
        buf.toString().trimRight(),
        title: 'Commands & Functions',
      );
    },
  ),
];

const _valueSignature = FunctionSignature(
  positional: [ParamSpec.positional('value', type: ParamType.any)],
);

final Map<String, ExprFunctionInfo> _standardFunctionsByName = {
  for (final fn in ExprSyntax.standardFunctions) fn.name: fn,
};
