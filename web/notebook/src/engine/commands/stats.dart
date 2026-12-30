import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

final List<Command> statsCommands = [
  Command(
    name: 'mean',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('data', type: ParamType.any)],
    ),
    doc: 'Computes the arithmetic mean of a numeric vector or list.',
    examples: ['mean([1, 2, 3, 4, 5])'],
    run: (args, _) => ExprValue(
      RealNumber.fromDouble(
        mean(valueToDoubleList(args.raw('data')! as CalcValue)),
      ),
    ),
  ),
  Command(
    name: 'median',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('data', type: ParamType.any)],
    ),
    doc: 'Computes the median of a numeric vector or list.',
    examples: ['median([1, 2, 10, 4, 5])'],
    run: (args, _) => ExprValue(
      RealNumber.fromDouble(
        median(valueToDoubleList(args.raw('data')! as CalcValue)),
      ),
    ),
  ),
  Command(
    name: 'variance',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('data', type: ParamType.any)],
      named: [
        ParamSpec.named(
          'population',
          type: ParamType.boolean,
          defaultValue: false,
        ),
      ],
    ),
    doc: 'Computes sample (or population) variance.',
    examples: ['variance([1, 2, 3, 4, 5])'],
    run: (args, _) => ExprValue(
      RealNumber.fromDouble(
        variance(
          valueToDoubleList(args.raw('data')! as CalcValue),
          population: args.boolVal('population', fallback: false),
        ),
      ),
    ),
  ),
  Command(
    name: 'std',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('data', type: ParamType.any)],
      named: [
        ParamSpec.named(
          'population',
          type: ParamType.boolean,
          defaultValue: false,
        ),
      ],
    ),
    doc: 'Computes sample (or population) standard deviation.',
    examples: ['std([1, 2, 3, 4, 5])'],
    run: (args, _) => ExprValue(
      RealNumber.fromDouble(
        standardDeviation(
          valueToDoubleList(args.raw('data')! as CalcValue),
          population: args.boolVal('population', fallback: false),
        ),
      ),
    ),
  ),
  Command(
    name: 'quantile',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('data', type: ParamType.any),
        ParamSpec.positional('p', type: ParamType.number),
      ],
    ),
    doc: 'Computes the empirical quantile at probability p in [0, 1].',
    examples: ['quantile([1, 2, 3, 4, 5], 0.75)'],
    run: (args, _) => ExprValue(
      RealNumber.fromDouble(
        quantile(
          valueToDoubleList(args.raw('data')! as CalcValue),
          args.doubleVal('p'),
        ),
      ),
    ),
  ),
  Command(
    name: 'corr',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.positional('y', type: ParamType.any),
      ],
    ),
    doc: 'Computes the Pearson correlation coefficient between two samples.',
    examples: ['corr([1, 2, 3, 4], [2, 4, 6, 8])'],
    run: (args, _) => ExprValue(
      RealNumber.fromDouble(
        pearsonCorrelation(
          valueToDoubleList(args.raw('x')! as CalcValue),
          valueToDoubleList(args.raw('y')! as CalcValue),
        ),
      ),
    ),
  ),
  Command(
    name: 'cov',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.positional('y', type: ParamType.any),
      ],
      named: [
        ParamSpec.named(
          'population',
          type: ParamType.boolean,
          defaultValue: false,
        ),
      ],
    ),
    doc: 'Computes the sample (or population) covariance between two samples.',
    examples: ['cov([1, 2, 3, 4], [2, 4, 5, 8])'],
    run: (args, _) => ExprValue(
      RealNumber.fromDouble(
        covariance(
          valueToDoubleList(args.raw('x')! as CalcValue),
          valueToDoubleList(args.raw('y')! as CalcValue),
          population: args.boolVal('population', fallback: false),
        ),
      ),
    ),
  ),
  Command(
    name: 'ttest',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.optional('y', type: ParamType.any),
      ],
      named: [ParamSpec.named('mu', type: ParamType.number, defaultValue: 0.0)],
    ),
    doc: 'Runs a one- or two-sample t-test, returning [statistic, pValue].',
    examples: [
      'ttest([10.1, 10.4, 9.8, 10.2], mu: 10)',
      'ttest([1, 2, 3], [4, 5, 6])',
    ],
    run: (args, _) {
      final x = valueToDoubleList(args.raw('x')! as CalcValue);
      final rawY = args.raw('y');
      final res = rawY == null
          ? oneSampleTTest(x, mu0: args.doubleVal('mu'))
          : twoSampleTTest(x, valueToDoubleList(rawY as CalcValue));
      return ListValue([
        ExprValue(RealNumber.fromDouble(res.statistic)),
        ExprValue(RealNumber.fromDouble(res.pValue)),
      ]);
    },
  ),
  Command(
    name: 'ols',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('X', type: ParamType.matrix),
        ParamSpec.positional('y', type: ParamType.any),
      ],
      named: [
        ParamSpec.named(
          'intercept',
          type: ParamType.boolean,
          defaultValue: true,
        ),
      ],
    ),
    doc: 'Fits ordinary least-squares regression and returns fitted coefficients.',
    examples: ['ols([[1], [2], [3], [4]], [3, 5, 7, 9])'],
    run: (args, _) {
      final xm = args.matrix('X');
      final x = Matrix<double>.generate(xm.rowCount, xm.columnCount, (r, c) {
        final e = xm.getUnchecked(r, c);
        return exprToDouble(e) ??
            (throw ArgumentBindingException(
              'ols() design matrix entries must be real numbers, got $e',
            ));
      }, type: DataType.float64);
      final y = Vector<double>.fromList(
        valueToDoubleList(args.raw('y')! as CalcValue),
        type: DataType.float64,
      );
      final fit = OrdinaryLeastSquares.fit(
        x,
        y,
        intercept: args.boolVal('intercept', fallback: true),
      );
      return VectorValue(
        Vector<Expr>.generate(
          fit.coefficients.length,
          (i) => RealNumber.fromDouble(fit.coefficients[i]),
          type: exprDataType,
        ),
      );
    },
  ),
];
