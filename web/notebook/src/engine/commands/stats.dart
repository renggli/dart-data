import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';
import 'distributions.dart';

final List<Command> statsCommands = [
  Command(
    name: 'mean',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('data', type: ParamType.any)],
    ),
    doc: 'Computes the arithmetic mean of a numeric vector/list or the expected value of a distribution.',
    examples: ['mean([1, 2, 3, 4, 5])', 'mean(NormalDistribution(mu, sigma))'],
    chipLabel: 'Mean',
    appliesTo: (v) => v is DistributionValue,
    buildChipCall: (input, _) => 'mean($input)',
    run: (args, ctx) {
      final raw = args.raw('data')! as CalcValue;
      if (raw is DistributionValue) return evalDistributionMean(raw, ctx);
      return ExprValue(RealNumber.fromDouble(mean(valueToDoubleList(raw))));
    },
  ),
  Command(
    name: 'median',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('data', type: ParamType.any)],
    ),
    doc: 'Computes the median of a numeric vector/list or a univariate probability distribution.',
    examples: [
      'median([1, 2, 10, 4, 5])',
      'median(ExponentialDistribution(2))',
    ],
    run: (args, ctx) {
      final raw = args.raw('data')! as CalcValue;
      if (raw is DistributionValue) return evalDistributionMedian(raw, ctx);
      return ExprValue(RealNumber.fromDouble(median(valueToDoubleList(raw))));
    },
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
    doc: 'Computes sample/population variance of a vector/list or the theoretical variance of a distribution.',
    examples: [
      'variance([1, 2, 3, 4, 5])',
      'variance(BinomialDistribution(n, p))',
    ],
    chipLabel: 'Variance',
    appliesTo: (v) =>
        v is DistributionValue &&
        (v.family != DistributionFamily.multivariate ||
            v.distribution == DistributionKind.wishart),
    buildChipCall: (input, _) => 'variance($input)',
    run: (args, ctx) {
      final raw = args.raw('data')! as CalcValue;
      if (raw is DistributionValue) return evalDistributionVariance(raw, ctx);
      return ExprValue(
        RealNumber.fromDouble(
          variance(
            valueToDoubleList(raw),
            population: args.boolVal('population', fallback: false),
          ),
        ),
      );
    },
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
    doc: 'Computes sample/population standard deviation of a vector/list or a univariate distribution.',
    examples: ['std([1, 2, 3, 4, 5])', 'std(NormalDistribution(0, 3))'],
    run: (args, ctx) {
      final raw = args.raw('data')! as CalcValue;
      if (raw is DistributionValue) return evalDistributionStd(raw, ctx);
      return ExprValue(
        RealNumber.fromDouble(
          standardDeviation(
            valueToDoubleList(raw),
            population: args.boolVal('population', fallback: false),
          ),
        ),
      );
    },
  ),
  Command(
    name: 'quantile',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('data', type: ParamType.any),
        ParamSpec.positional('p', type: ParamType.expr),
      ],
    ),
    doc: 'Computes the empirical quantile of a sample or the inverse CDF of a distribution at p ∈ [0, 1].',
    examples: [
      'quantile([1, 2, 3, 4, 5], 0.75)',
      'quantile(NormalDistribution(0, 1), 0.975)',
    ],
    run: (args, ctx) {
      final raw = args.raw('data')! as CalcValue;
      final pExpr = args.expr('p');
      if (raw is DistributionValue) {
        return evalDistributionQuantile(raw, pExpr, ctx);
      }
      final p = exprToDouble(pExpr);
      if (p == null) {
        throw ArgumentBindingException(
          'Empirical quantile() expects a real probability p in [0, 1] (got $pExpr)',
        );
      }
      return ExprValue(
        RealNumber.fromDouble(quantile(valueToDoubleList(raw), p)),
      );
    },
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
        ParamSpec.optional('y', type: ParamType.any),
      ],
      named: [
        ParamSpec.named(
          'population',
          type: ParamType.boolean,
          defaultValue: false,
        ),
      ],
    ),
    doc: 'Computes sample/population covariance between two samples or the covariance matrix of a multivariate distribution.',
    examples: [
      'cov([1, 2, 3, 4], [2, 4, 5, 8])',
      'cov(MultivariateNormalDistribution([0, 0], [[1, 0.5], [0.5, 1]]))',
    ],
    run: (args, ctx) {
      final rawX = args.raw('x')! as CalcValue;
      final rawY = args.raw('y');
      if (rawX is DistributionValue && rawY == null) {
        return evalDistributionCov(rawX, ctx);
      }
      if (rawY == null) {
        throw const ArgumentBindingException(
          'cov() expects either two sample vectors (x, y) or a multivariate distribution.',
        );
      }
      return ExprValue(
        RealNumber.fromDouble(
          covariance(
            valueToDoubleList(rawX),
            valueToDoubleList(rawY as CalcValue),
            population: args.boolVal('population', fallback: false),
          ),
        ),
      );
    },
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
