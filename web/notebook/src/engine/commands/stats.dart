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
      final mv = _tryExtractMultivariateSample(raw);
      if (mv != null) {
        final d = mv.first.length;
        return VectorValue(
          Vector<Expr>.generate(
            d,
            (j) => RealNumber.fromDouble(mean([for (final row in mv) row[j]])),
            type: exprDataType,
          ),
        );
      }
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
      final pop = args.boolVal('population', fallback: false);
      final mv = _tryExtractMultivariateSample(raw);
      if (mv != null) {
        final d = mv.first.length;
        return VectorValue(
          Vector<Expr>.generate(
            d,
            (j) => RealNumber.fromDouble(
              variance([for (final row in mv) row[j]], population: pop),
            ),
            type: exprDataType,
          ),
        );
      }
      return ExprValue(
        RealNumber.fromDouble(
          variance(valueToDoubleList(raw), population: pop),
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
      final pop = args.boolVal('population', fallback: false);
      final mv = _tryExtractMultivariateSample(raw);
      if (mv != null) {
        final d = mv.first.length;
        return VectorValue(
          Vector<Expr>.generate(
            d,
            (j) => RealNumber.fromDouble(
              standardDeviation([
                for (final row in mv) row[j],
              ], population: pop),
            ),
            type: exprDataType,
          ),
        );
      }
      return ExprValue(
        RealNumber.fromDouble(
          standardDeviation(valueToDoubleList(raw), population: pop),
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
      final pop = args.boolVal('population', fallback: false);
      if (rawX is DistributionValue && rawY == null) {
        return evalDistributionCov(rawX, ctx);
      }
      if (rawY == null) {
        final mv = _tryExtractMultivariateSample(rawX);
        if (mv != null) {
          final d = mv.first.length;
          final cols = [
            for (var j = 0; j < d; j++) [for (final row in mv) row[j]],
          ];
          return MatrixValue(
            Matrix<Expr>.generate(
              d,
              d,
              (r, c) => RealNumber.fromDouble(
                covariance(cols[r], cols[c], population: pop),
              ),
              type: exprDataType,
            ),
          );
        }
        throw const ArgumentBindingException(
          'cov() expects two sample vectors (x, y), a multivariate sample matrix/list, or a multivariate distribution.',
        );
      }
      return ExprValue(
        RealNumber.fromDouble(
          covariance(
            valueToDoubleList(rawX),
            valueToDoubleList(rawY as CalcValue),
            population: pop,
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
  Command(
    name: 'mode',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('dist', type: ParamType.distribution)],
    ),
    doc: 'Computes the mode (most likely value) of a probability distribution.',
    examples: [
      'mode(GammaDistribution(3, 2))',
      'mode(NormalDistribution(mu, sigma))',
    ],
    run: (args, ctx) => evalDistributionMode(args.distribution('dist'), ctx),
  ),
  Command(
    name: 'skewness',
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
    doc: 'Computes sample/population skewness of a vector/list or the theoretical skewness of a distribution.',
    examples: [
      'skewness([1, 2, 2, 3, 10])',
      'skewness(ExponentialDistribution(2))',
      'skewness(PoissonDistribution(lambda))',
    ],
    run: (args, ctx) {
      final raw = args.raw('data')! as CalcValue;
      if (raw is DistributionValue) return evalDistributionSkewness(raw, ctx);
      final val = skewness(
        valueToDoubleList(raw),
        bias: args.boolVal('population', fallback: false),
      );
      return ExprValue(
        val.isNaN ? Constant.undefined : RealNumber.fromDouble(val),
      );
    },
  ),
  Command(
    name: 'kurtosis',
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
    doc: 'Computes sample/population excess kurtosis of a vector/list or the theoretical excess kurtosis of a distribution.',
    examples: [
      'kurtosis([1, 2, 3, 4, 10])',
      'kurtosis(NormalDistribution(0, 1))',
      'kurtosis(ExponentialDistribution(2))',
    ],
    run: (args, ctx) {
      final raw = args.raw('data')! as CalcValue;
      if (raw is DistributionValue) return evalDistributionKurtosis(raw, ctx);
      final val = kurtosis(
        valueToDoubleList(raw),
        bias: args.boolVal('population', fallback: false),
      );
      return ExprValue(
        val.isNaN ? Constant.undefined : RealNumber.fromDouble(val),
      );
    },
  ),
  Command(
    name: 'pdf',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('dist', type: ParamType.distribution),
        ParamSpec.positional('x', type: ParamType.any),
      ],
    ),
    doc: 'Evaluates the probability density (PDF) or probability mass (PMF) of a distribution at x, returning a symbolic expression when x or parameters are symbolic.',
    examples: [
      'pdf(NormalDistribution(0, 1), x)',
      'pdf(BinomialDistribution(10, 0.3), 4)',
    ],
    chipLabel: 'PDF',
    appliesTo: (v) =>
        v is DistributionValue && v.distribution != DistributionKind.wishart,
    buildChipCall: (input, v) {
      final d = v as DistributionValue;
      if (d.family == DistributionFamily.multivariate) {
        return 'pdf($input, [x, y])';
      }
      return 'pdf($input, x)';
    },
    run: (args, ctx) => evalDistributionPdf(
      args.distribution('dist'),
      args.raw('x')! as CalcValue,
      ctx,
    ),
  ),
  Command(
    name: 'logpdf',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('dist', type: ParamType.distribution),
        ParamSpec.positional('x', type: ParamType.any),
      ],
    ),
    doc: 'Evaluates the natural logarithm of the PDF or PMF of a distribution at x.',
    examples: [
      'logpdf(NormalDistribution(0, 1), x)',
      'logpdf(PoissonDistribution(5), 3)',
    ],
    run: (args, ctx) => evalDistributionLogPdf(
      args.distribution('dist'),
      args.raw('x')! as CalcValue,
      ctx,
    ),
  ),
  Command(
    name: 'cdf',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('dist', type: ParamType.distribution),
        ParamSpec.positional('x', type: ParamType.expr),
      ],
    ),
    doc: 'Evaluates the cumulative distribution function P(X ≤ x), returning a symbolic expression when x or parameters are symbolic.',
    examples: [
      'cdf(NormalDistribution(0, 1), x)',
      'cdf(BinomialDistribution(10, 0.3), 4)',
    ],
    chipLabel: 'CDF',
    appliesTo: (v) =>
        v is DistributionValue && v.family != DistributionFamily.multivariate,
    buildChipCall: (input, _) => 'cdf($input, x)',
    run: (args, ctx) =>
        evalDistributionCdf(args.distribution('dist'), args.expr('x'), ctx),
  ),
  Command(
    name: 'survival',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('dist', type: ParamType.distribution),
        ParamSpec.positional('x', type: ParamType.expr),
      ],
    ),
    doc: 'Evaluates the survival (complementary CDF) function S(x) = P(X > x) = 1 - F(x).',
    examples: [
      'survival(ExponentialDistribution(2), x)',
      'survival(NormalDistribution(0, 1), 1.96)',
    ],
    run: (args, ctx) => evalDistributionSurvival(
      args.distribution('dist'),
      args.expr('x'),
      ctx,
    ),
  ),
  Command(
    name: 'sample',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('dist', type: ParamType.distribution),
        ParamSpec.optional('n', type: ParamType.integer),
      ],
      named: [ParamSpec.named('seed', type: ParamType.integer)],
    ),
    doc: 'Draws one or n pseudo-random samples from a probability distribution (with optional integer seed).',
    examples: [
      'sample(NormalDistribution(0, 1), 5, seed: 42)',
      'sample(BinomialDistribution(10, 0.5), 8, seed: 7)',
    ],
    chipLabel: 'Sample',
    appliesTo: (v) => v is DistributionValue,
    buildChipCall: (input, _) => 'sample($input, 10, seed: 42)',
    run: (args, _) => evalDistributionSample(
      args.distribution('dist'),
      count: args.intOrNull('n'),
      seed: args.intOrNull('seed'),
    ),
  ),
  Command(
    name: 'fit',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional(
          'distribution',
          type: ParamType.string,
          enumValues: fittableDistributionNames,
        ),
        ParamSpec.positional('data', type: ParamType.any),
      ],
      named: [
        ParamSpec.named('n', type: ParamType.integer),
        ParamSpec.named('r', type: ParamType.number),
      ],
    ),
    doc: 'Fits a named probability distribution to sample data via MLE or method of moments.',
    examples: [
      "fit('NormalDistribution', [1.1, 1.4, 0.9, 1.6, 1.2])",
      "fit('ExponentialDistribution', [0.5, 1.2, 0.8, 2.1, 0.4])",
    ],
    run: (args, _) => evalDistributionFit(
      args.stringVal('distribution'),
      args.raw('data')! as CalcValue,
      n: args.intOrNull('n'),
      r: args.doubleOrNull('r'),
    ),
  ),
  Command(
    name: 'support',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('dist', type: ParamType.distribution)],
    ),
    doc: 'Returns the support interval (or domain summary for multivariate distributions) of a distribution.',
    examples: [
      'support(BetaDistribution(2, 5))',
      'support(BinomialDistribution(10, 0.4))',
      'support(NormalDistribution(0, 1))',
    ],
    run: (args, _) => evalDistributionSupport(args.distribution('dist')),
  ),
  Command(
    name: 'invsurvival',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('dist', type: ParamType.distribution),
        ParamSpec.positional('p', type: ParamType.expr),
      ],
    ),
    doc: 'Computes the inverse survival function S⁻¹(p) = Q(1 - p) of a univariate distribution at p ∈ [0, 1].',
    examples: [
      'invsurvival(NormalDistribution(0, 1), 0.025)',
      'invsurvival(ExponentialDistribution(2), 0.1)',
    ],
    run: (args, ctx) => evalDistributionInvSurvival(
      args.distribution('dist'),
      args.expr('p'),
      ctx,
    ),
  ),
  Command(
    name: 'mahalanobis',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('dist', type: ParamType.distribution),
        ParamSpec.positional('x', type: ParamType.any),
      ],
    ),
    doc: 'Computes the Mahalanobis distance sqrt((x - μ)ᵀ Σ⁻¹ (x - μ)) for a multivariate Normal or Student-t distribution.',
    examples: [
      'mahalanobis(MultivariateNormalDistribution([0, 0], [[1, 0.5], [0.5, 1]]), [1, -1])',
    ],
    run: (args, _) => evalDistributionMahalanobis(
      args.distribution('dist'),
      args.raw('x')! as CalcValue,
    ),
  ),
];

List<List<double>>? _tryExtractMultivariateSample(CalcValue val) {
  if (val case ListValue(:final elements)
      when elements.isNotEmpty && elements.every((e) => e is VectorValue)) {
    final d = (elements.first as VectorValue).vector.length;
    if (d == 0) return null;
    final rows = <List<double>>[];
    for (final el in elements) {
      final v = (el as VectorValue).vector;
      if (v.length != d) return null;
      final row = <double>[];
      for (var j = 0; j < d; j++) {
        final numVal = exprToDouble(v.getUnchecked(j));
        if (numVal == null) return null;
        row.add(numVal);
      }
      rows.add(row);
    }
    return rows;
  }
  if (val case MatrixValue(:final matrix)
      when matrix.rowCount > 0 && matrix.columnCount > 0) {
    final rows = <List<double>>[];
    for (var r = 0; r < matrix.rowCount; r++) {
      final row = <double>[];
      for (var c = 0; c < matrix.columnCount; c++) {
        final numVal = exprToDouble(matrix.getUnchecked(r, c));
        if (numVal == null) return null;
        row.add(numVal);
      }
      rows.add(row);
    }
    return rows;
  }
  return null;
}
