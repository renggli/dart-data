import 'dart:typed_data';

import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

/// Numerical quadrature, root-finding, optimization, differentiation, FFT,
/// digital filter design, and spectral estimation commands.
final List<Command> numericCommands = [
  Command(
    name: 'numericIntegrate',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.positional('variable', type: ParamType.symbol),
        ParamSpec.positional('range', type: ParamType.range),
      ],
      named: [
        ParamSpec.named(
          'method',
          type: ParamType.string,
          defaultValue: 'gaussKronrod',
          enumValues: ['gaussKronrod', 'simpson'],
        ),
        ParamSpec.named(
          'tolerance',
          type: ParamType.number,
          defaultValue: 1e-10,
        ),
      ],
    ),
    doc: 'Computes a definite integral numerically over `start..end`.',
    examples: ['numericIntegrate(exp(-x^2), x, 0..1)'],
    run: (args, _) {
      final expr = args.expr('expression');
      final v = args.symbol('variable');
      final range = args.numericRange(
        'range',
        allowInfinite: true,
        requireOrdered: false,
      );
      final fn = expr.toFunction1D(v);
      final method = switch (args.string('method')) {
        'simpson' => IntegrationMethod.simpson,
        _ => IntegrationMethod.gaussKronrod,
      };
      final double value;
      try {
        value = integrate(
          fn,
          range.start,
          range.end,
          method: method,
          tolerance: args.number('tolerance'),
        );
      } on IntegrateError catch (e) {
        return ErrorValue('$e');
      }
      if (!value.isFinite) {
        return const ErrorValue('Numerical integration did not converge');
      }
      return ExprValue(RealNumber.fromDouble(value));
    },
  ),
  Command(
    name: 'numericSolve',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('equation', type: ParamType.equation),
        ParamSpec.optional('variable', type: ParamType.symbol),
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
        ParamSpec.named(
          'tolerance',
          type: ParamType.number,
          defaultValue: 1e-12,
        ),
      ],
    ),
    doc: 'Finds a numerical root of an equation or expression.',
    examples: ['numericSolve(cos(x) = x, x, range: 0..1)'],
    run: (args, _) {
      final raw = args.expr('equation');
      final expr = raw is Relational && raw.op == RelationalOp.equal
          ? raw.left - raw.right
          : raw;
      final v = inferVariable(expr, args.symbolOrNull('variable'));
      final fn = expr.toFunction1D(v);
      final range = args.numericRangeOrNull('range');
      final a = range?.start ?? args.numberOrNull('guess') ?? 0.0;
      final b = range?.end;
      final method = switch (args.string('method')) {
        'bisection' => RootMethod.bisection,
        'newtonRaphson' => RootMethod.newtonRaphson,
        _ => RootMethod.brent,
      };
      final root = solve(
        fn,
        a,
        b: b,
        method: method,
        tolerance: args.number('tolerance'),
      );
      return ExprValue(RealNumber.fromDouble(root));
    },
  ),
  Command(
    name: 'minimize',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.optional('variable', type: ParamType.symbol),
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
        ParamSpec.named(
          'tolerance',
          type: ParamType.number,
          defaultValue: 1e-10,
        ),
      ],
    ),
    doc: 'Finds a local minimum of a 1D expression numerically.',
    examples: ['minimize(x^2 - 4*x + 5, x, range: 0..5)'],
    run: (args, _) {
      final expr = args.expr('expression');
      final v = inferVariable(expr, args.symbolOrNull('variable'));
      final fn = expr.toFunction1D(v);
      final range = args.numericRange('range');
      final guess =
          args.numberOrNull('guess') ?? 0.5 * (range.start + range.end);
      final method = switch (args.string('method')) {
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
        tolerance: args.number('tolerance'),
      );
      return ListValue([
        ExprValue(RealNumber.fromDouble(res.point[0])),
        ExprValue(RealNumber.fromDouble(res.value)),
      ]);
    },
  ),
  Command(
    name: 'numericSolveSystem',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('equations', type: ParamType.exprList),
        ParamSpec.positional('variables', type: ParamType.symbolList),
        ParamSpec.positional('guess', type: ParamType.exprList),
      ],
      named: [
        ParamSpec.named(
          'tolerance',
          type: ParamType.number,
          defaultValue: 1e-10,
        ),
      ],
    ),
    doc: 'Solves a nonlinear system F(x) = 0 numerically via multivariate Newton-Raphson.',
    examples: [
      'numericSolveSystem([x^2 + y^2 - 5, x - y - 1], [x, y], [2, 1])',
    ],
    run: (args, _) {
      final rawEqs = args.exprList('equations');
      final vars = args.symbolList('variables');
      final guessExprs = args.exprList('guess');
      if (rawEqs.length != vars.length || guessExprs.length != vars.length) {
        throw ArgumentBindingException(
          'numericSolveSystem requires matching counts for equations (${rawEqs.length}), '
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
        tolerance: args.number('tolerance'),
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
    name: 'numericDerivative',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('expression'),
        ParamSpec.positional('variableOrPoint', type: ParamType.any),
        ParamSpec.optional('at', type: ParamType.number),
      ],
      named: [
        ParamSpec.named('order', type: ParamType.integer, defaultValue: 1),
      ],
    ),
    doc: 'Computes the numerical derivative at a point.',
    examples: [
      'numericDerivative(sin(x), x, 0)',
      'numericDerivative(sin(x), 0)',
    ],
    run: (args, _) {
      final expr = args.expr('expression');
      final atOpt = args.numberOrNull('at');
      final String v;
      final double at;
      if (atOpt != null) {
        final rawVar = args.raw('variableOrPoint');
        if (rawVar is ExprValue && rawVar.expr is Variable) {
          v = (rawVar.expr as Variable).name;
        } else {
          throw const ArgumentBindingException(
            'numericDerivative second argument must be a variable symbol',
          );
        }
        at = atOpt;
      } else {
        v = inferVariable(expr);
        final rawAt = args.raw('variableOrPoint');
        if (rawAt is ExprValue) {
          at =
              exprToDouble(rawAt.expr) ??
              (throw const ArgumentBindingException(
                'numericDerivative evaluation point must be a real number',
              ));
        } else {
          throw const ArgumentBindingException(
            'numericDerivative evaluation point must be a real number',
          );
        }
      }
      final order = args.integer('order');
      final val = derivative(expr.toFunction1D(v), at, order: order);
      return ExprValue(RealNumber.fromDouble(val));
    },
  ),
  Command(
    name: 'fft',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('signal', type: ParamType.any)],
    ),
    doc: 'Computes the 1D discrete Fourier transform of a numeric vector.',
    examples: ['fft([1, 0, -1, 0])'],
    run: (args, _) => _runFft(args.raw('signal')! as CalcValue, inverse: false),
  ),
  Command(
    name: 'ifft',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('spectrum', type: ParamType.any)],
    ),
    doc: 'Computes the 1D inverse discrete Fourier transform of a numeric vector.',
    examples: ['ifft(fft([1, 2, 3, 4]))'],
    run: (args, _) =>
        _runFft(args.raw('spectrum')! as CalcValue, inverse: true),
  ),
  Command(
    name: 'butterworth',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('order', type: ParamType.integer),
        ParamSpec.positional('cutoff', type: ParamType.number),
      ],
      named: _filterDesignCommonNamed,
    ),
    doc: 'Designs a digital Butterworth IIR filter returning [b, a] coefficient vectors.',
    examples: [
      'butterworth(2, 0.25)',
      "butterworth(2, 20, highCutoff: 60, type: 'bandPass', sampleRate: 200)",
    ],
    run: (args, _) {
      final coeffs = designButterworth(
        args.integer('order'),
        cutoff: args.number('cutoff'),
        highCutoff: args.numberOrNull('highCutoff'),
        type: _parseFilterType(args.string('type')),
        sampleRate: args.number('sampleRate'),
      );
      return ListValue([
        _float64ToVector(coeffs.b),
        _float64ToVector(coeffs.a),
      ]);
    },
  ),
  Command(
    name: 'fir',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('taps', type: ParamType.integer),
        ParamSpec.positional('cutoff', type: ParamType.number),
      ],
      named: [
        ..._filterDesignCommonNamed,
        ParamSpec.named(
          'window',
          type: ParamType.string,
          defaultValue: 'hamming',
          enumValues: _windowTypeEnum,
        ),
        ParamSpec.named('beta', type: ParamType.number, defaultValue: 14),
      ],
    ),
    doc: 'Designs a linear-phase windowed-sinc FIR filter coefficient vector.',
    examples: [
      'fir(9, 0.3)',
      "fir(11, 0.25, type: 'highPass', window: 'blackman')",
    ],
    run: (args, _) {
      final taps = designFir(
        args.integer('taps'),
        cutoff: args.number('cutoff'),
        highCutoff: args.numberOrNull('highCutoff'),
        type: _parseFilterType(args.string('type')),
        sampleRate: args.number('sampleRate'),
        windowType: _parseWindowType(args.string('window')),
        beta: args.number('beta'),
      );
      return _float64ToVector(taps);
    },
  ),
  Command(
    name: 'filter',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('coefficients', type: ParamType.any),
        ParamSpec.positional('signalOrDenominator', type: ParamType.any),
        ParamSpec.optional('signal', type: ParamType.any),
      ],
      named: [
        ParamSpec.named(
          'zeroPhase',
          type: ParamType.boolean,
          defaultValue: false,
        ),
      ],
    ),
    doc: 'Filters a signal with FIR taps, a [b, a] pair (e.g. from butterworth), or explicit b, a vectors.',
    examples: [
      'filter([0.5, 0.5], [1, 3, 5, 7])',
      'filter(butterworth(2, 0.25), [1, 0, -1, 0, 1, 0, -1, 0], zeroPhase: true)',
    ],
    run: (args, _) {
      final first = args.raw('coefficients')! as CalcValue;
      final second = args.raw('signalOrDenominator')! as CalcValue;
      final third = args.raw('signal') as CalcValue?;
      final Float64List b;
      final Float64List a;
      final Float64List x;
      if (third != null) {
        b = _toFloat64List(first, 'b');
        a = _toFloat64List(second, 'a');
        x = _toFloat64List(third, 'signal');
      } else if (first case ListValue(elements: [final bVal, final aVal])
          when bVal is VectorValue || bVal is ListValue) {
        b = _toFloat64List(bVal, 'b');
        a = _toFloat64List(aVal, 'a');
        x = _toFloat64List(second, 'signal');
      } else {
        b = _toFloat64List(first, 'b');
        a = Float64List.fromList([1.0]);
        x = _toFloat64List(second, 'signal');
      }
      final zeroPhase = args.boolean('zeroPhase');
      final out = zeroPhase ? filterZeroPhase(b, a, x) : filterSignal(b, a, x);
      return _float64ToVector(out);
    },
  ),
  Command(
    name: 'psd',
    category: CommandCategory.numeric,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('signal', type: ParamType.any)],
      named: [
        ParamSpec.named('sampleRate', type: ParamType.number, defaultValue: 1),
        ParamSpec.named('segmentLength', type: ParamType.integer),
        ParamSpec.named('overlap', type: ParamType.integer),
        ParamSpec.named(
          'window',
          type: ParamType.string,
          defaultValue: 'hann',
          enumValues: _windowTypeEnum,
        ),
        ParamSpec.named('detrend', type: ParamType.boolean, defaultValue: true),
        ParamSpec.named('beta', type: ParamType.number, defaultValue: 14),
      ],
    ),
    doc: 'Estimates one-sided power spectral density via Welch method, returning a table with frequency and power columns.',
    examples: ['psd([0, 1, 0, -1, 0, 1, 0, -1], sampleRate: 8)'],
    run: (args, _) {
      final signal = _toFloat64List(args.raw('signal')! as CalcValue, 'signal');
      final result = welchPsd(
        signal,
        sampleRate: args.number('sampleRate'),
        segmentLength: args.integerOrNull('segmentLength'),
        overlap: args.integerOrNull('overlap'),
        windowType: _parseWindowType(args.string('window')),
        detrendMean: args.boolean('detrend'),
        beta: args.number('beta'),
      );
      return TableValue(
        DataFrame.fromColumns({
          'frequency': result.frequencies,
          'power': result.power,
        }),
      );
    },
  ),
];

FilterType _parseFilterType(String name) => switch (name) {
  'lowPass' => FilterType.lowPass,
  'highPass' => FilterType.highPass,
  'bandPass' => FilterType.bandPass,
  'bandStop' => FilterType.bandStop,
  _ => throw ArgumentBindingException("Unknown filter type '$name'"),
};

WindowType _parseWindowType(String name) => switch (name) {
  'rectangular' => WindowType.rectangular,
  'hann' => WindowType.hann,
  'hamming' => WindowType.hamming,
  'blackman' => WindowType.blackman,
  'kaiser' => WindowType.kaiser,
  _ => throw ArgumentBindingException("Unknown window type '$name'"),
};

Float64List _toFloat64List(CalcValue value, String name) {
  try {
    return Float64List.fromList(valueToDoubleList(value));
  } on ArgumentError catch (e) {
    throw ArgumentBindingException(
      "Invalid numeric vector for '$name': ${e.message}",
    );
  }
}

VectorValue _float64ToVector(Float64List values) => VectorValue(
  Vector<Expr>.generate(
    values.length,
    (i) => RealNumber.fromDouble(values[i]),
    type: exprDataType,
  ),
);

VectorValue _runFft(CalcValue value, {required bool inverse}) {
  final List<Expr> exprs;
  try {
    exprs = valueToExprList(value);
  } on ArgumentError catch (e) {
    throw ArgumentBindingException('FFT: ${e.message}');
  }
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

const List<String> _filterTypeEnum = [
  'lowPass',
  'highPass',
  'bandPass',
  'bandStop',
];

const List<String> _windowTypeEnum = [
  'rectangular',
  'hann',
  'hamming',
  'blackman',
  'kaiser',
];

const _filterDesignCommonNamed = [
  ParamSpec.named('highCutoff', type: ParamType.number),
  ParamSpec.named(
    'type',
    type: ParamType.string,
    defaultValue: 'lowPass',
    enumValues: _filterTypeEnum,
  ),
  ParamSpec.named('sampleRate', type: ParamType.number, defaultValue: 2),
];
