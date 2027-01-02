import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';
import 'distributions.dart';

/// Descriptive statistics, distribution evaluation/fitting, hypothesis testing,
/// and linear regression commands.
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
      final raw = args.raw('data')! as NablaValue;
      if (raw is DistributionValue) return evalDistributionMean(raw, ctx);
      return _evalSampleColumnwise(raw, mean);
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
      final raw = args.raw('data')! as NablaValue;
      if (raw is DistributionValue) return evalDistributionMedian(raw, ctx);
      return ExprValue(RealNumber.fromDouble(median(valueToDoubleList(raw))));
    },
  ),
  Command(
    name: 'variance',
    category: CommandCategory.stats,
    signature: _dataPopSignature,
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
      final raw = args.raw('data')! as NablaValue;
      if (raw is DistributionValue) return evalDistributionVariance(raw, ctx);
      final pop = args.boolean('population');
      return _evalSampleColumnwise(raw, (xs) => variance(xs, population: pop));
    },
  ),
  Command(
    name: 'standardDeviation',
    category: CommandCategory.stats,
    signature: _dataPopSignature,
    doc: 'Computes sample/population standard deviation of a vector/list or a univariate distribution.',
    examples: [
      'standardDeviation([1, 2, 3, 4, 5])',
      'standardDeviation(NormalDistribution(0, 3))',
    ],
    run: (args, ctx) {
      final raw = args.raw('data')! as NablaValue;
      if (raw is DistributionValue) {
        return evalDistributionStandardDeviation(raw, ctx);
      }
      final pop = args.boolean('population');
      return _evalSampleColumnwise(
        raw,
        (xs) => standardDeviation(xs, population: pop),
      );
    },
  ),
  Command(
    name: 'quantile',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('data', type: ParamType.any),
        ParamSpec.positional('probability', type: ParamType.expr),
      ],
    ),
    doc: 'Computes the empirical quantile of a sample or the inverse CDF of a distribution at probability ∈ [0, 1].',
    examples: [
      'quantile([1, 2, 3, 4, 5], 0.75)',
      'quantile(NormalDistribution(0, 1), 0.975)',
    ],
    run: (args, ctx) {
      final raw = args.raw('data')! as NablaValue;
      final pExpr = args.expr('probability');
      if (raw is DistributionValue) {
        return evalDistributionQuantile(raw, pExpr, ctx);
      }
      final p = exprToDouble(pExpr);
      if (p == null) {
        throw ArgumentBindingException(
          'Empirical quantile() expects a real probability in [0, 1] (got $pExpr)',
        );
      }
      return ExprValue(
        RealNumber.fromDouble(quantile(valueToDoubleList(raw), p)),
      );
    },
  ),
  Command(
    name: 'correlation',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.positional('y', type: ParamType.any),
      ],
    ),
    doc: 'Computes the Pearson correlation coefficient between two samples.',
    examples: ['correlation([1, 2, 3, 4], [2, 4, 6, 8])'],
    run: (args, _) => ExprValue(
      RealNumber.fromDouble(
        pearsonCorrelation(
          valueToDoubleList(args.raw('x')! as NablaValue),
          valueToDoubleList(args.raw('y')! as NablaValue),
        ),
      ),
    ),
  ),
  Command(
    name: 'covariance',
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
      'covariance([1, 2, 3, 4], [2, 4, 5, 8])',
      'covariance(MultivariateNormalDistribution([0, 0], [[1, 0.5], [0.5, 1]]))',
    ],
    run: (args, ctx) {
      final rawX = args.raw('x')! as NablaValue;
      final rawY = args.raw('y');
      final pop = args.boolean('population');
      if (rawX is DistributionValue && rawY == null) {
        return evalDistributionCovariance(rawX, ctx);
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
              type: ExprDataType.instance,
            ),
          );
        }
        throw const ArgumentBindingException(
          'covariance() expects two sample vectors (x, y), a multivariate sample matrix/list, or a multivariate distribution.',
        );
      }
      return ExprValue(
        RealNumber.fromDouble(
          covariance(
            valueToDoubleList(rawX),
            valueToDoubleList(rawY as NablaValue),
            population: pop,
          ),
        ),
      );
    },
  ),
  Command(
    name: 'tTest',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('x', type: ParamType.any),
        ParamSpec.optional('y', type: ParamType.any),
      ],
      named: [
        ParamSpec.named('mean', type: ParamType.number, defaultValue: 0.0),
      ],
    ),
    doc: 'Runs a one- or two-sample t-test, returning [statistic, pValue].',
    examples: [
      'tTest([10.1, 10.4, 9.8, 10.2], mean: 10)',
      'tTest([1, 2, 3], [4, 5, 6])',
    ],
    run: (args, _) {
      final x = valueToDoubleList(args.raw('x')! as NablaValue);
      final rawY = args.raw('y');
      final res = rawY == null
          ? oneSampleTTest(x, mean: args.number('mean'))
          : twoSampleTTest(x, valueToDoubleList(rawY as NablaValue));
      return ListValue([
        ExprValue(RealNumber.fromDouble(res.statistic)),
        ExprValue(RealNumber.fromDouble(res.pValue)),
      ]);
    },
  ),
  Command(
    name: 'linearRegression',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('features', type: ParamType.matrix),
        ParamSpec.positional('response', type: ParamType.any),
      ],
      named: [
        ParamSpec.named(
          'intercept',
          type: ParamType.boolean,
          defaultValue: true,
        ),
      ],
    ),
    doc: 'Fits ordinary least-squares linear regression and returns fitted coefficients.',
    examples: ['linearRegression([[1], [2], [3], [4]], [3, 5, 7, 9])'],
    run: (args, _) {
      final x = exprMatrixToDouble(
        args.matrix('features'),
        label: 'linearRegression() feature matrix',
      );
      final y = Vector<double>.fromList(
        valueToDoubleList(args.raw('response')! as NablaValue),
        type: DataType.float64,
      );
      final fit = OrdinaryLeastSquares.fit(
        x,
        y,
        intercept: args.boolean('intercept'),
      );
      return VectorValue(doubleVectorToExpr(fit.coefficients));
    },
  ),
  Command(
    name: 'mode',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('distribution', type: ParamType.distribution),
      ],
    ),
    doc: 'Computes the mode (most likely value) of a probability distribution.',
    examples: [
      'mode(GammaDistribution(3, 2))',
      'mode(NormalDistribution(mu, sigma))',
    ],
    run: (args, ctx) =>
        evalDistributionMode(args.distribution('distribution'), ctx),
  ),
  Command(
    name: 'skewness',
    category: CommandCategory.stats,
    signature: _dataPopSignature,
    doc: 'Computes sample/population skewness of a vector/list or the theoretical skewness of a distribution.',
    examples: [
      'skewness([1, 2, 2, 3, 10])',
      'skewness(ExponentialDistribution(2))',
      'skewness(PoissonDistribution(lambda))',
    ],
    run: (args, ctx) => _evalHigherMoment(
      args,
      ctx,
      onDist: evalDistributionSkewness,
      onSample: (xs, pop) => skewness(xs, population: pop),
    ),
  ),
  Command(
    name: 'kurtosis',
    category: CommandCategory.stats,
    signature: _dataPopSignature,
    doc: 'Computes sample/population excess kurtosis of a vector/list or the theoretical excess kurtosis of a distribution.',
    examples: [
      'kurtosis([1, 2, 3, 4, 10])',
      'kurtosis(NormalDistribution(0, 1))',
      'kurtosis(ExponentialDistribution(2))',
    ],
    run: (args, ctx) => _evalHigherMoment(
      args,
      ctx,
      onDist: evalDistributionKurtosis,
      onSample: (xs, pop) => kurtosis(xs, population: pop),
    ),
  ),
  Command(
    name: 'pdf',
    category: CommandCategory.stats,
    signature: _distAnyXSignature,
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
      args.distribution('distribution'),
      args.raw('x')! as NablaValue,
      ctx,
    ),
  ),
  Command(
    name: 'logPdf',
    category: CommandCategory.stats,
    signature: _distAnyXSignature,
    doc: 'Evaluates the natural logarithm of the PDF or PMF of a distribution at x.',
    examples: [
      'logPdf(NormalDistribution(0, 1), x)',
      'logPdf(PoissonDistribution(5), 3)',
    ],
    run: (args, ctx) => evalDistributionLogPdf(
      args.distribution('distribution'),
      args.raw('x')! as NablaValue,
      ctx,
    ),
  ),
  Command(
    name: 'cdf',
    category: CommandCategory.stats,
    signature: _distExprXSignature,
    doc: 'Evaluates the cumulative distribution function P(X ≤ x), returning a symbolic expression when x or parameters are symbolic.',
    examples: [
      'cdf(NormalDistribution(0, 1), x)',
      'cdf(BinomialDistribution(10, 0.3), 4)',
    ],
    chipLabel: 'CDF',
    appliesTo: (v) =>
        v is DistributionValue && v.family != DistributionFamily.multivariate,
    buildChipCall: (input, _) => 'cdf($input, x)',
    run: (args, ctx) => evalDistributionCdf(
      args.distribution('distribution'),
      args.expr('x'),
      ctx,
    ),
  ),
  Command(
    name: 'survival',
    category: CommandCategory.stats,
    signature: _distExprXSignature,
    doc: 'Evaluates the survival (complementary CDF) function S(x) = P(X > x) = 1 - F(x).',
    examples: [
      'survival(ExponentialDistribution(2), x)',
      'survival(NormalDistribution(0, 1), 1.96)',
    ],
    run: (args, ctx) => evalDistributionSurvival(
      args.distribution('distribution'),
      args.expr('x'),
      ctx,
    ),
  ),
  Command(
    name: 'sample',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('distribution', type: ParamType.distribution),
        ParamSpec.optional('count', type: ParamType.integer),
      ],
      named: [ParamSpec.named('seed', type: ParamType.integer)],
    ),
    doc: 'Draws one or more pseudo-random samples from a probability distribution (with optional integer seed).',
    examples: [
      'sample(NormalDistribution(0, 1), 5, seed: 42)',
      'sample(BinomialDistribution(10, 0.5), 8, seed: 7)',
    ],
    chipLabel: 'Sample',
    appliesTo: (v) => v is DistributionValue,
    buildChipCall: (input, _) => 'sample($input, 10, seed: 42)',
    run: (args, _) => evalDistributionSample(
      args.distribution('distribution'),
      count: args.integerOrNull('count'),
      seed: args.integerOrNull('seed'),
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
        ParamSpec.named('trials', type: ParamType.integer),
        ParamSpec.named('failures', type: ParamType.number),
      ],
    ),
    doc: 'Fits a named probability distribution to sample data via MLE or method of moments.',
    examples: [
      "fit('NormalDistribution', [1.1, 1.4, 0.9, 1.6, 1.2])",
      "fit('ExponentialDistribution', [0.5, 1.2, 0.8, 2.1, 0.4])",
    ],
    run: (args, _) => evalDistributionFit(
      args.string('distribution'),
      args.raw('data')! as NablaValue,
      trials: args.integerOrNull('trials'),
      failures: args.numberOrNull('failures'),
    ),
  ),
  Command(
    name: 'support',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('distribution', type: ParamType.distribution),
      ],
    ),
    doc: 'Returns the support interval (or domain summary for multivariate distributions) of a distribution.',
    examples: [
      'support(BetaDistribution(2, 5))',
      'support(BinomialDistribution(10, 0.4))',
      'support(NormalDistribution(0, 1))',
    ],
    run: (args, _) =>
        evalDistributionSupport(args.distribution('distribution')),
  ),
  Command(
    name: 'inverseSurvival',
    category: CommandCategory.stats,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('distribution', type: ParamType.distribution),
        ParamSpec.positional('probability', type: ParamType.expr),
      ],
    ),
    doc: 'Computes the inverse survival function S⁻¹(p) = Q(1 - p) of a univariate distribution at probability ∈ [0, 1].',
    examples: [
      'inverseSurvival(NormalDistribution(0, 1), 0.025)',
      'inverseSurvival(ExponentialDistribution(2), 0.1)',
    ],
    run: (args, ctx) => evalDistributionInverseSurvival(
      args.distribution('distribution'),
      args.expr('probability'),
      ctx,
    ),
  ),
  Command(
    name: 'mahalanobis',
    category: CommandCategory.stats,
    signature: _distAnyXSignature,
    doc: 'Computes the Mahalanobis distance sqrt((x - μ)ᵀ Σ⁻¹ (x - μ)) for a multivariate Normal or Student-t distribution.',
    examples: [
      'mahalanobis(MultivariateNormalDistribution([0, 0], [[1, 0.5], [0.5, 1]]), [1, -1])',
    ],
    run: (args, _) => evalDistributionMahalanobis(
      args.distribution('distribution'),
      args.raw('x')! as NablaValue,
    ),
  ),
];

NablaValue _evalSampleColumnwise(
  NablaValue raw,
  double Function(List<double>) fn,
) {
  final mv = _tryExtractMultivariateSample(raw);
  if (mv != null) {
    final d = mv.first.length;
    return VectorValue(
      Vector<Expr>.generate(
        d,
        (j) => RealNumber.fromDouble(fn([for (final row in mv) row[j]])),
        type: ExprDataType.instance,
      ),
    );
  }
  final mats = _tryExtractMatrixSample(raw);
  if (mats != null) {
    final rows = mats.first.length;
    final cols = mats.first.first.length;
    return MatrixValue(
      Matrix<Expr>.generate(
        rows,
        cols,
        (r, c) => RealNumber.fromDouble(fn([for (final m in mats) m[r][c]])),
        type: ExprDataType.instance,
      ),
    );
  }
  return ExprValue(RealNumber.fromDouble(fn(valueToDoubleList(raw))));
}

List<List<List<double>>>? _tryExtractMatrixSample(NablaValue val) {
  if (val case ListValue(:final elements)
      when elements.isNotEmpty && elements.every((e) => e is MatrixValue)) {
    final first = (elements.first as MatrixValue).matrix;
    final rows = first.rowCount;
    final cols = first.columnCount;
    if (rows == 0 || cols == 0) return null;
    final mats = <List<List<double>>>[];
    for (final el in elements) {
      final m = (el as MatrixValue).matrix;
      if (m.rowCount != rows || m.columnCount != cols) return null;
      final grid = <List<double>>[];
      for (var r = 0; r < rows; r++) {
        final row = <double>[];
        for (var c = 0; c < cols; c++) {
          final numVal = exprToDouble(m.getUnchecked(r, c));
          if (numVal == null) return null;
          row.add(numVal);
        }
        grid.add(row);
      }
      mats.add(grid);
    }
    return mats;
  }
  return null;
}

NablaValue _evalHigherMoment(
  BoundArgs args,
  EvaluatorContext ctx, {
  required NablaValue Function(DistributionValue, EvaluatorContext) onDist,
  required double Function(List<double>, bool) onSample,
}) {
  final raw = args.raw('data')! as NablaValue;
  if (raw is DistributionValue) return onDist(raw, ctx);
  final val = onSample(valueToDoubleList(raw), args.boolean('population'));
  return ExprValue(RealNumber.fromDouble(val));
}

List<List<double>>? _tryExtractMultivariateSample(NablaValue val) {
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

const _dataPopSignature = FunctionSignature(
  positional: [ParamSpec.positional('data', type: ParamType.any)],
  named: [
    ParamSpec.named('population', type: ParamType.boolean, defaultValue: false),
  ],
);

const _distAnyXSignature = FunctionSignature(
  positional: [
    ParamSpec.positional('distribution', type: ParamType.distribution),
    ParamSpec.positional('x', type: ParamType.any),
  ],
);

const _distExprXSignature = FunctionSignature(
  positional: [
    ParamSpec.positional('distribution', type: ParamType.distribution),
    ParamSpec.positional('x', type: ParamType.expr),
  ],
);
