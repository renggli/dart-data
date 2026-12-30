import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

final List<Command> numericCommands = [
  Command(
    name: 'nintegrate',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.positional('var', type: ParamType.symbol),
        ParamSpec.positional('range', type: ParamType.range),
      ],
      named: [
        ParamSpec.named(
          'method',
          type: ParamType.string,
          defaultValue: 'gaussKronrod',
          enumValues: ['gaussKronrod', 'simpson'],
        ),
        ParamSpec.named('tol', type: ParamType.number, defaultValue: 1e-10),
      ],
    ),
    doc: 'Computes a definite integral numerically over `start..end`.',
    examples: ['nintegrate(exp(-x^2), x, 0..1)'],
    run: (args, _) {
      final expr = args.expr('expr');
      final v = args.symbol('var');
      final range = args.numericRange(
        'range',
        allowInfinite: true,
        requireOrdered: false,
      );
      final fn = expr.toFunction1D(v);
      final method = switch (args.stringVal('method')) {
        'simpson' => IntegrationMethod.simpson,
        _ => IntegrationMethod.gaussKronrod,
      };
      final value = integrate(
        fn,
        range.start,
        range.end,
        method: method,
        tolerance: args.doubleVal('tol'),
      );
      return ExprValue(RealNumber.fromDouble(value));
    },
  ),
  Command(
    name: 'nsolve',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('eq', type: ParamType.equation),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named('range', type: ParamType.range),
        ParamSpec.named('guess', type: ParamType.number),
        ParamSpec.named(
          'method',
          type: ParamType.string,
          defaultValue: 'brent',
          enumValues: ['brent', 'bisection', 'newtonRaphson'],
        ),
        ParamSpec.named('tol', type: ParamType.number, defaultValue: 1e-12),
      ],
    ),
    doc: 'Finds a numerical root of an equation or expression.',
    examples: ['nsolve(cos(x) = x, x, range: 0..1)'],
    run: (args, _) {
      final raw = args.expr('eq');
      final expr = raw is Relational && raw.op == RelationalOp.equal
          ? raw.left - raw.right
          : raw;
      final v = inferVariable(expr, args.symbolOrNull('var'));
      final fn = expr.toFunction1D(v);
      final range = args.numericRangeOrNull('range');
      final a = range?.start ?? args.doubleOrNull('guess') ?? 0.0;
      final b = range?.end;
      final method = switch (args.stringVal('method')) {
        'bisection' => RootMethod.bisection,
        'newtonRaphson' => RootMethod.newtonRaphson,
        _ => RootMethod.brent,
      };
      final root = solve(
        fn,
        a,
        b: b,
        method: method,
        tolerance: args.doubleVal('tol'),
      );
      return ExprValue(RealNumber.fromDouble(root));
    },
  ),
  Command(
    name: 'nminimize',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.optional('var', type: ParamType.symbol),
      ],
      named: [
        ParamSpec.named(
          'range',
          type: ParamType.range,
          defaultValue: NumericRange(-5.0, 5.0),
        ),
        ParamSpec.named('guess', type: ParamType.number),
        ParamSpec.named(
          'method',
          type: ParamType.string,
          defaultValue: 'brent',
          enumValues: ['brent', 'nelderMead', 'bfgs', 'lbfgs'],
        ),
        ParamSpec.named('tol', type: ParamType.number, defaultValue: 1e-10),
      ],
    ),
    doc: 'Finds a local minimum of a 1D expression numerically.',
    examples: ['nminimize(x^2 - 4*x + 5, x, range: 0..5)'],
    run: (args, _) {
      final expr = args.expr('expr');
      final v = inferVariable(expr, args.symbolOrNull('var'));
      final fn = expr.toFunction1D(v);
      final range = args.numericRange('range');
      final guess =
          args.doubleOrNull('guess') ?? 0.5 * (range.start + range.end);
      final method = switch (args.stringVal('method')) {
        'nelderMead' => OptimizationMethod.nelderMead,
        'bfgs' => OptimizationMethod.bfgs,
        'lbfgs' => OptimizationMethod.lbfgs,
        _ => OptimizationMethod.brent,
      };
      final res = minimize(
        (vec) => fn(vec[0]),
        initialPoint: Vector<double>.fromList([guess], type: DataType.float64),
        a: range.start,
        b: range.end,
        method: method,
        tolerance: args.doubleVal('tol'),
      );
      return ListValue([
        ExprValue(RealNumber.fromDouble(res.point[0])),
        ExprValue(RealNumber.fromDouble(res.value)),
      ]);
    },
  ),
  Command(
    name: 'nsolvesystem',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('equations', type: ParamType.exprList),
        ParamSpec.positional('vars', type: ParamType.symbolList),
        ParamSpec.positional('guess', type: ParamType.exprList),
      ],
      named: [
        ParamSpec.named('tol', type: ParamType.number, defaultValue: 1e-10),
      ],
    ),
    doc: 'Solves a nonlinear system F(x) = 0 numerically via multivariate Newton-Raphson.',
    examples: ['nsolvesystem([x^2 + y^2 - 5, x - y - 1], [x, y], [2, 1])'],
    run: (args, _) {
      final rawEqs = args.exprList('equations');
      final vars = args.symbolList('vars');
      final guessExprs = args.exprList('guess');
      if (rawEqs.length != vars.length || guessExprs.length != vars.length) {
        throw ArgumentBindingException(
          'nsolvesystem requires matching counts for equations (${rawEqs.length}), '
          'variables (${vars.length}), and initial guess (${guessExprs.length})',
        );
      }
      final guessVals = <double>[
        for (final g in guessExprs)
          exprToDouble(g) ??
              (throw const ArgumentBindingException(
                'Initial guess coordinates must evaluate to real numbers',
              )),
      ];
      final fns = [
        for (final raw in rawEqs)
          (raw is Relational && raw.op == RelationalOp.equal
                  ? raw.left - raw.right
                  : raw)
              .toVectorFunction(vars),
      ];
      final sol = solveSystem(
        fns,
        Vector<double>.fromList(guessVals, type: DataType.float64),
        tolerance: args.doubleVal('tol'),
      );
      return VectorValue(
        Vector<Expr>.generate(
          sol.length,
          (i) => RealNumber.fromDouble(sol[i]),
          type: exprDataType,
        ),
      );
    },
  ),
  Command(
    name: 'nderivative',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expr'),
        ParamSpec.positional('varOrAt', type: ParamType.any),
        ParamSpec.optional('at', type: ParamType.number),
      ],
      named: [
        ParamSpec.named('order', type: ParamType.integer, defaultValue: 1),
      ],
    ),
    doc: 'Computes the numerical derivative at a point.',
    examples: ['nderivative(sin(x), x, 0)', 'nderivative(sin(x), 0)'],
    run: (args, _) {
      final expr = args.expr('expr');
      final atOpt = args.doubleOrNull('at');
      final String v;
      final double at;
      if (atOpt != null) {
        final rawVar = args.raw('varOrAt');
        if (rawVar is ExprValue && rawVar.expr is Variable) {
          v = (rawVar.expr as Variable).name;
        } else {
          throw const ArgumentBindingException(
            'nderivative second argument must be a variable symbol',
          );
        }
        at = atOpt;
      } else {
        v = inferVariable(expr);
        final rawAt = args.raw('varOrAt');
        if (rawAt is ExprValue) {
          at =
              exprToDouble(rawAt.expr) ??
              (throw const ArgumentBindingException(
                'nderivative evaluation point must be a real number',
              ));
        } else {
          throw const ArgumentBindingException(
            'nderivative evaluation point must be a real number',
          );
        }
      }
      final order = args.intVal('order');
      final val = derivative(expr.toFunction1D(v), at, order: order);
      return ExprValue(RealNumber.fromDouble(val));
    },
  ),
  Command(
    name: 'fft',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('data', type: ParamType.any)],
    ),
    doc: 'Computes the 1D discrete Fourier transform of a numeric vector.',
    examples: ['fft([1, 0, -1, 0])'],
    run: (args, _) => _runFft(args.raw('data')! as CalcValue, inverse: false),
  ),
  Command(
    name: 'ifft',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('data', type: ParamType.any)],
    ),
    doc: 'Computes the 1D inverse discrete Fourier transform of a numeric vector.',
    examples: ['ifft(fft([1, 2, 3, 4]))'],
    run: (args, _) => _runFft(args.raw('data')! as CalcValue, inverse: true),
  ),
];

VectorValue _runFft(CalcValue value, {required bool inverse}) {
  final exprs = switch (value) {
    VectorValue(:final vector) => [
      for (var i = 0; i < vector.length; i++) vector.getUnchecked(i),
    ],
    ListValue(:final elements) => [
      for (final el in elements)
        if (el case ExprValue(:final expr))
          expr
        else
          throw ArgumentBindingException(
            'FFT entries must be numeric expressions, got ${el.kind}',
          ),
    ],
    _ => throw ArgumentBindingException(
      'FFT expects a vector or list, got ${value.kind}',
    ),
  };
  final buffer = <Complex>[
    for (final e in exprs)
      switch (e.approximate()) {
        RealNumber(:final value) => Complex(value, 0.0),
        IntegerNumber(:final value) => Complex(value.toDouble(), 0.0),
        FractionNumber(:final numerator, :final denominator) => Complex(
          numerator.toDouble() / denominator.toDouble(),
          0.0,
        ),
        ComplexNumber(:final real, :final imaginary) => Complex(
          real.toDouble(),
          imaginary.toDouble(),
        ),
        _ => throw ArgumentBindingException(
          'FFT entry must evaluate to a real or complex number, got $e',
        ),
      },
  ];
  fft(buffer, inverse: inverse);
  return VectorValue(
    Vector<Expr>.generate(buffer.length, (i) {
      final c = buffer[i];
      final re = c.a.toDouble();
      final im = c.b.toDouble();
      if (!re.isFinite || !im.isFinite) {
        return Constant.undefined;
      }
      if (im.abs() < 1e-12) return RealNumber(re);
      return ComplexNumber.of(RealNumber(re), RealNumber(im));
    }, type: exprDataType),
  );
}
