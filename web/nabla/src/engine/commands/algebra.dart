import 'package:data/symbolic.dart';

import '../../../../shared/assumptions.dart';
import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

/// Algebraic simplification, factoring, solving, and rewriting commands.
final List<Command> algebraCommands = [
  Command(
    name: 'simplify',
    category: CommandCategory.algebra,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('expression')],
      named: [
        ParamSpec.named(
          'domain',
          type: ParamType.string,
          enumValues: VariableAssumption.allNames,
        ),
      ],
    ),
    doc: 'Simplifies an expression algebraically under optional domain assumptions.',
    examples: [
      'simplify(sqrt(12) + sqrt(27))',
      "simplify(sqrt(x^2), domain: 'positive')",
    ],
    chipLabel: 'Simplify',
    appliesTo: (v) => v is ExprValue,
    buildChipCall: (input, _) => 'simplify($input)',
    run: (args, ctx) {
      final expr = args.expr('expression');
      final domName = args.stringOrNull('domain');
      final assumptions = domName == null
          ? ctx.assumptions
          : assumptionsForName(domName, expr.freeVariables);
      return ExprValue(expr.simplify(assumptions: assumptions));
    },
  ),
  Command(
    name: 'expand',
    category: CommandCategory.algebra,
    signature: _expressionSignature,
    doc: 'Expands products and integer powers in an expression.',
    examples: ['expand((x + 1)^4)'],
    preserveForm: true,
    chipLabel: 'Expand',
    appliesTo: (v) => v is ExprValue,
    buildChipCall: (input, _) => 'expand($input)',
    run: (args, ctx) =>
        ExprValue(args.expr('expression').expand(assumptions: ctx.assumptions)),
  ),
  Command(
    name: 'factor',
    category: CommandCategory.algebra,
    signature: _expressionSignature,
    doc: 'Factors an integer, rational, or polynomial over the integers/rationals.',
    examples: ['factor(360)', 'factor(x^3 - 1)', 'factor(x^2 - 5*x + 6)'],
    preserveForm: true,
    chipLabel: 'Factor',
    appliesTo: (v) => v is ExprValue,
    buildChipCall: (input, _) => 'factor($input)',
    run: (args, ctx) =>
        ExprValue(args.expr('expression').factor(assumptions: ctx.assumptions)),
  ),
  Command(
    name: 'solve',
    category: CommandCategory.algebra,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('equation', type: ParamType.equation),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'domain',
          type: ParamType.string,
          enumValues: VariableAssumption.allNames,
        ),
      ],
    ),
    doc: 'Solves an equation (or expression = 0) or real univariate inequality symbolically.',
    examples: [
      'solve(x^2 - 5*x + 6 = 0, x)',
      'solve(x^2 - 4 < 0, x)',
      'solve(sin(x) = 1/2, x)',
    ],
    chipLabel: 'Solve',
    appliesTo: (v) => v is ExprValue && v.expr.freeVariables.isNotEmpty,
    buildChipCall: (input, v) {
      final ev = v as ExprValue;
      final vName = inferVariable(ev.expr);
      return 'solve($input, $vName)';
    },
    run: (args, ctx) {
      final eq = args.expr('equation');
      final v = inferVariable(eq, args.symbolOrNull('variable'));
      final domName = args.stringOrNull('domain');
      final assumptions = domName == null
          ? ctx.assumptions
          : assumptionsForName(domName, {v, ...eq.freeVariables});
      if (eq is Relational && eq.op != RelationalOp.equal) {
        final intervals = eq.solveInequality(v, assumptions: assumptions);
        return IntervalSetValue(v, intervals);
      }
      final solutions = eq.solve(v, assumptions: assumptions);
      if (solutions.length == 1) return ExprValue(solutions.first);
      return ListValue([for (final s in solutions) ExprValue(s)]);
    },
  ),
  Command(
    name: 'substitute',
    category: CommandCategory.algebra,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('expression')],
      variadic: true,
      variadicType: ParamType.equation,
    ),
    doc: 'Substitutes variables using variable = value equations.',
    examples: ['substitute(x^2 + y, x = 3, y = 1)'],
    run: (args, ctx) {
      var expr = args.expr('expression');
      for (final item in args.rest) {
        if (item is Relational && item.op == RelationalOp.equal) {
          if (item.left case Variable(:final name)) {
            expr = expr.substitute(name, item.right);
            continue;
          }
        }
        throw const ArgumentBindingException(
          'substitute() replacements must have the form variable = value',
        );
      }
      return ExprValue(expr.simplify(assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'partialFractions',
    category: CommandCategory.algebra,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
    ),
    doc:
        'Computes the partial fraction decomposition of a rational expression.',
    examples: ['partialFractions(1 / (x^2 - 1), x)'],
    preserveForm: true,
    run: (args, ctx) {
      final expr = args.expr('expression');
      final v = inferVariable(expr, args.symbolOrNull('variable'));
      return ExprValue(expr.apart(v, assumptions: ctx.assumptions));
    },
  ),
  Command(
    name: 'together',
    category: CommandCategory.algebra,
    signature: _expressionSignature,
    doc: 'Combines sums of fractions over a common denominator.',
    examples: ['together(1/x + 1/(x + 1))'],
    preserveForm: true,
    run: (args, ctx) => ExprValue(
      args.expr('expression').together(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'cancel',
    category: CommandCategory.algebra,
    signature: _expressionSignature,
    doc: 'Cancels common polynomial factors in numerator and denominator.',
    examples: ['cancel((x^2 - 4)/(x - 2))'],
    run: (args, ctx) =>
        ExprValue(args.expr('expression').cancel(assumptions: ctx.assumptions)),
  ),
  Command(
    name: 'collect',
    category: CommandCategory.algebra,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.positional('variable', type: ParamType.symbol),
      ],
    ),
    doc: 'Collects terms by powers of a variable.',
    examples: ['collect(a*x^2 + b*x + c*x^2, x)'],
    preserveForm: true,
    run: (args, ctx) => ExprValue(
      args
          .expr('expression')
          .collect(args.symbol('variable'), assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'numerator',
    category: CommandCategory.algebra,
    signature: _expressionSignature,
    doc: 'Extracts the numerator of a rational expression.',
    examples: ['numerator((x + 1)/(x - 2))'],
    run: (args, _) => ExprValue(args.expr('expression').numerator),
  ),
  Command(
    name: 'denominator',
    category: CommandCategory.algebra,
    signature: _expressionSignature,
    doc: 'Extracts the denominator of a rational expression.',
    examples: ['denominator((x + 1)/(x - 2))'],
    run: (args, _) => ExprValue(args.expr('expression').denominator),
  ),
  Command(
    name: 'expandTrig',
    category: CommandCategory.algebra,
    signature: _expressionSignature,
    doc: 'Expands trigonometric functions of sums and multiples.',
    examples: ['expandTrig(sin(2*x))'],
    preserveForm: true,
    run: (args, ctx) => ExprValue(
      args.expr('expression').expandTrig(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'simplifyTrig',
    category: CommandCategory.algebra,
    signature: _expressionSignature,
    doc: 'Simplifies trigonometric expressions using Pythagorean and angle identities.',
    examples: ['simplifyTrig(sin(x)^2 + cos(x)^2)'],
    run: (args, ctx) => ExprValue(
      args.expr('expression').simplifyTrig(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'rewrite',
    category: CommandCategory.algebra,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.positional(
          'target',
          type: ParamType.string,
          enumValues: ['exp', 'trig', 'sinCos'],
        ),
      ],
    ),
    doc: 'Rewrites trigonometric and hyperbolic expressions into exp, trig, or sinCos forms.',
    examples: ["rewrite(sin(x), 'exp')", "rewrite(exp(i*x), 'trig')"],
    preserveForm: true,
    run: (args, ctx) {
      final target = switch (args.string('target')) {
        'exp' => RewriteTarget.exp,
        'trig' => RewriteTarget.trig,
        'sinCos' => RewriteTarget.sinCos,
        final other => throw ArgumentBindingException(
          "Unknown rewrite target '$other'",
        ),
      };
      return ExprValue(
        args.expr('expression').rewrite(target, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'polynomialDivide',
    category: CommandCategory.algebra,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('dividend'),
        ParamSpec.positional('divisor'),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes polynomial Euclidean division [quotient, remainder] over the variable.',
    examples: ['polynomialDivide(x^3 - 1, x - 1, x)'],
    preserveForm: true,
    run: (args, ctx) {
      final dividend = args.expr('dividend');
      final divisor = args.expr('divisor');
      final v = inferVariable(dividend, args.symbolOrNull('variable'));
      final res = dividend.polynomialDivide(
        divisor,
        v,
        assumptions: ctx.assumptions,
      );
      return ListValue([ExprValue(res.quotient), ExprValue(res.remainder)]);
    },
  ),
  Command(
    name: 'solveSystem',
    category: CommandCategory.algebra,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('equations', type: ParamType.exprList),
        ParamSpec.positional('variables', type: ParamType.symbolList),
      ],
      named: [
        ParamSpec.named(
          'method',
          type: ParamType.string,
          defaultValue: 'auto',
          enumValues: ['auto', 'resultant', 'groebner'],
        ),
      ],
    ),
    doc: 'Solves a system of algebraic or polynomial equations symbolically.',
    examples: [
      'solveSystem([x + y = 10, x - y = 2], [x, y])',
      'solveSystem([x^2 + y^2 = 5, x*y = 2], [x, y])',
    ],
    run: (args, ctx) {
      final eqs = args.exprList('equations');
      final vars = args.symbolList('variables');
      final method = switch (args.string('method')) {
        'resultant' => PolynomialSystemMethod.resultant,
        'groebner' => PolynomialSystemMethod.groebner,
        _ => PolynomialSystemMethod.auto,
      };
      final sols = eqs.solve(
        vars,
        method: method,
        assumptions: ctx.assumptions,
      );
      return ListValue([
        for (final sol in sols)
          ListValue([
            for (final entry in sol.entries)
              ExprValue(Relational.equal(Variable(entry.key), entry.value)),
          ]),
      ]);
    },
  ),
  Command(
    name: 'rootSum',
    category: CommandCategory.algebra,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('polynomial'),
        ParamSpec.positional('variable', type: ParamType.symbol),
        ParamSpec.positional('body'),
      ],
    ),
    doc: 'Represents the symbolic sum of body over all complex roots of polynomial(variable) = 0.',
    examples: [
      'rootSum(t^2 - 2, t, t^2)',
      'rootSum(t^3 + t + 1, t, t * ln(x - t))',
    ],
    run: (args, ctx) {
      final poly = args.expr('polynomial');
      final v = args.symbol('variable');
      final body = args.expr('body');
      return ExprValue(
        RootSum(poly, v, body).simplify(assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'freeVariables',
    category: CommandCategory.algebra,
    signature: _expressionSignature,
    doc: 'Returns the sorted list of free variable names in an expression.',
    examples: ['freeVariables(x^2 + y*z)', 'freeVariables(sin(t) + pi)'],
    run: (args, _) {
      final vars = args.expr('expression').freeVariables.toList()..sort();
      return ListValue([for (final v in vars) StringValue(v)]);
    },
  ),
];

const _expressionSignature = FunctionSignature(
  positional: [ParamSpec.positional('expression')],
);
