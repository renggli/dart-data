import 'dart:math' as math;

import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

/// All 30 continuous, discrete, and multivariate probability distribution
/// constructors.
final List<Command> distributionCommands = [
  // ---------------------------------------------------------------------------
  // Continuous distributions (16)
  // ---------------------------------------------------------------------------
  Command(
    name: 'NormalDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional('mean', type: ParamType.expr),
        ParamSpec.optional('std', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Normal (Gaussian) distribution N(mean, std²).',
    examples: [
      'NormalDistribution(0, 1)',
      'pdf(NormalDistribution(mu, sigma), x)',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.normal, [
      ExprValue(args.exprOrNull('mean') ?? IntegerNumber.zero),
      ExprValue(args.exprOrNull('std') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'UniformDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional('min', type: ParamType.expr),
        ParamSpec.optional('max', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a continuous Uniform distribution on [min, max].',
    examples: ['UniformDistribution(0, 1)', 'mean(UniformDistribution(a, b))'],
    run: (args, _) => _makeDistribution(DistributionKind.uniform, [
      ExprValue(args.exprOrNull('min') ?? IntegerNumber.zero),
      ExprValue(args.exprOrNull('max') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'ExponentialDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [ParamSpec.optional('rate', type: ParamType.expr)],
    ),
    doc: 'Creates an Exponential distribution with rate λ > 0.',
    examples: [
      'ExponentialDistribution(2)',
      'integrate(pdf(ExponentialDistribution(2), x), x, 0..infinity)',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.exponential, [
      ExprValue(args.exprOrNull('rate') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'GammaDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('shape', type: ParamType.expr),
        ParamSpec.optional('scale', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Gamma distribution with shape α > 0 and scale β > 0.',
    examples: ['GammaDistribution(3, 2)', 'mean(GammaDistribution(3, 2))'],
    run: (args, _) => _makeDistribution(DistributionKind.gamma, [
      ExprValue(args.expr('shape')),
      ExprValue(args.exprOrNull('scale') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'InverseGammaDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('shape', type: ParamType.expr),
        ParamSpec.optional('scale', type: ParamType.expr),
      ],
    ),
    doc: 'Creates an Inverse-Gamma distribution with shape α > 0 and scale β > 0.',
    examples: [
      'InverseGammaDistribution(3, 2)',
      'mean(InverseGammaDistribution(3, 2))',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.inverseGamma, [
      ExprValue(args.expr('shape')),
      ExprValue(args.exprOrNull('scale') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'BetaDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('alpha', type: ParamType.expr),
        ParamSpec.positional('beta', type: ParamType.expr),
      ],
    ),
    doc:
        'Creates a Beta distribution on [0, 1] with shape parameters α, β > 0.',
    examples: ['BetaDistribution(2, 5)', 'mean(BetaDistribution(2, 5))'],
    run: (args, _) => _makeDistribution(DistributionKind.beta, [
      ExprValue(args.expr('alpha')),
      ExprValue(args.expr('beta')),
    ]),
  ),
  Command(
    name: 'ChiSquaredDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('dof', type: ParamType.expr)],
    ),
    doc: 'Creates a Chi-squared distribution χ²(dof) with dof > 0.',
    examples: [
      'ChiSquaredDistribution(5)',
      'cdf(ChiSquaredDistribution(5), 3)',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.chiSquared, [
      ExprValue(args.expr('dof')),
    ]),
  ),
  Command(
    name: 'StudentDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('dof', type: ParamType.expr)],
    ),
    doc: "Creates Student's t-distribution with dof > 0 degrees of freedom.",
    examples: [
      'StudentDistribution(10)',
      'quantile(StudentDistribution(10), 0.975)',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.student, [
      ExprValue(args.expr('dof')),
    ]),
  ),
  Command(
    name: 'FDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('d1', type: ParamType.expr),
        ParamSpec.positional('d2', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Fisher-Snedecor F-distribution with degrees of freedom d1, d2 > 0.',
    examples: ['FDistribution(5, 10)', 'cdf(FDistribution(5, 10), 2.5)'],
    run: (args, _) => _makeDistribution(DistributionKind.f, [
      ExprValue(args.expr('d1')),
      ExprValue(args.expr('d2')),
    ]),
  ),
  Command(
    name: 'LogNormalDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional('mu', type: ParamType.expr),
        ParamSpec.optional('sigma', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Log-Normal distribution with log-scale location mu and scale sigma > 0.',
    examples: [
      'LogNormalDistribution(0, 1)',
      'mean(LogNormalDistribution(0, 1))',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.logNormal, [
      ExprValue(args.exprOrNull('mu') ?? IntegerNumber.zero),
      ExprValue(args.exprOrNull('sigma') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'WeibullDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional('shape', type: ParamType.expr),
        ParamSpec.optional('scale', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Weibull distribution with shape k > 0 and scale λ > 0.',
    examples: [
      'WeibullDistribution(2, 1)',
      'cdf(WeibullDistribution(2, 1), x)',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.weibull, [
      ExprValue(args.exprOrNull('shape') ?? IntegerNumber.one),
      ExprValue(args.exprOrNull('scale') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'CauchyDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional('location', type: ParamType.expr),
        ParamSpec.optional('scale', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Cauchy (Lorentz) distribution with location x₀ and scale γ > 0.',
    examples: ['CauchyDistribution(0, 1)', 'cdf(CauchyDistribution(0, 1), x)'],
    run: (args, _) => _makeDistribution(DistributionKind.cauchy, [
      ExprValue(args.exprOrNull('location') ?? IntegerNumber.zero),
      ExprValue(args.exprOrNull('scale') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'LaplaceDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional('location', type: ParamType.expr),
        ParamSpec.optional('scale', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Laplace (double exponential) distribution with location μ and scale b > 0.',
    examples: [
      'LaplaceDistribution(0, 1)',
      'variance(LaplaceDistribution(0, 2))',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.laplace, [
      ExprValue(args.exprOrNull('location') ?? IntegerNumber.zero),
      ExprValue(args.exprOrNull('scale') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'LogisticDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional('location', type: ParamType.expr),
        ParamSpec.optional('scale', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Logistic distribution with location μ and scale s > 0.',
    examples: [
      'LogisticDistribution(0, 1)',
      'cdf(LogisticDistribution(0, 1), x)',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.logistic, [
      ExprValue(args.exprOrNull('location') ?? IntegerNumber.zero),
      ExprValue(args.exprOrNull('scale') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'ParetoDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.optional('shape', type: ParamType.expr),
        ParamSpec.optional('scale', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Pareto power-law distribution with shape α > 0 and scale x₀ > 0.',
    examples: ['ParetoDistribution(3, 1)', 'mean(ParetoDistribution(3, 1))'],
    run: (args, _) => _makeDistribution(DistributionKind.pareto, [
      ExprValue(args.exprOrNull('shape') ?? IntegerNumber.one),
      ExprValue(args.exprOrNull('scale') ?? IntegerNumber.one),
    ]),
  ),
  Command(
    name: 'DegenerateDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [ParamSpec.optional('k', type: ParamType.expr)],
    ),
    doc: 'Creates a Degenerate point-mass distribution concentrated at k.',
    examples: ['DegenerateDistribution(3)', 'mean(DegenerateDistribution(3))'],
    run: (args, _) => _makeDistribution(DistributionKind.degenerate, [
      ExprValue(args.exprOrNull('k') ?? IntegerNumber.zero),
    ]),
  ),

  // ---------------------------------------------------------------------------
  // Discrete distributions (9)
  // ---------------------------------------------------------------------------
  Command(
    name: 'BernoulliDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('p', type: ParamType.expr)],
    ),
    doc: 'Creates a Bernoulli distribution over {0, 1} with success probability p ∈ [0, 1].',
    examples: [
      'BernoulliDistribution(0.3)',
      'variance(BernoulliDistribution(p))',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.bernoulli, [
      ExprValue(args.expr('p')),
    ]),
  ),
  Command(
    name: 'BinomialDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('n', type: ParamType.expr),
        ParamSpec.positional('p', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Binomial distribution with n trials and success probability p ∈ [0, 1].',
    examples: [
      'BinomialDistribution(10, 0.3)',
      'pdf(BinomialDistribution(10, 0.3), 3)',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.binomial, [
      ExprValue(args.expr('n')),
      ExprValue(args.expr('p')),
    ]),
  ),
  Command(
    name: 'PoissonDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('rate', type: ParamType.expr)],
    ),
    doc: 'Creates a Poisson distribution with mean rate λ > 0.',
    examples: ['PoissonDistribution(4)', 'pdf(PoissonDistribution(4), 3)'],
    run: (args, _) => _makeDistribution(DistributionKind.poisson, [
      ExprValue(args.expr('rate')),
    ]),
  ),
  Command(
    name: 'GeometricDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('p', type: ParamType.expr)],
    ),
    doc: 'Creates a Geometric distribution (failures before first success) with p ∈ (0, 1].',
    examples: ['GeometricDistribution(0.25)', 'mean(GeometricDistribution(p))'],
    run: (args, _) => _makeDistribution(DistributionKind.geometric, [
      ExprValue(args.expr('p')),
    ]),
  ),
  Command(
    name: 'NegativeBinomialDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('r', type: ParamType.expr),
        ParamSpec.positional('p', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Negative Binomial distribution (successes before r failures) with r > 0 and p ∈ (0, 1).',
    examples: [
      'NegativeBinomialDistribution(5, 0.4)',
      'mean(NegativeBinomialDistribution(5, 0.4))',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.negativeBinomial, [
      ExprValue(args.expr('r')),
      ExprValue(args.expr('p')),
    ]),
  ),
  Command(
    name: 'HypergeometricDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('population', type: ParamType.expr),
        ParamSpec.positional('successes', type: ParamType.expr),
        ParamSpec.positional('draws', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Hypergeometric distribution for sampling without replacement.',
    examples: [
      'HypergeometricDistribution(50, 20, 10)',
      'pdf(HypergeometricDistribution(50, 20, 10), 4)',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.hypergeometric, [
      ExprValue(args.expr('population')),
      ExprValue(args.expr('successes')),
      ExprValue(args.expr('draws')),
    ]),
  ),
  Command(
    name: 'DiscreteUniformDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('min', type: ParamType.expr),
        ParamSpec.positional('max', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Discrete Uniform distribution over integers {min, ..., max}.',
    examples: [
      'DiscreteUniformDistribution(1, 6)',
      'mean(DiscreteUniformDistribution(1, 6))',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.discreteUniform, [
      ExprValue(args.expr('min')),
      ExprValue(args.expr('max')),
    ]),
  ),
  Command(
    name: 'CategoricalDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('probabilities', type: ParamType.vector),
      ],
    ),
    doc: 'Creates a Categorical distribution over {0, ..., k - 1} with event probabilities summing to 1.',
    examples: [
      'CategoricalDistribution([0.2, 0.5, 0.3])',
      'pdf(CategoricalDistribution([0.2, 0.5, 0.3]), 1)',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.categorical, [
      VectorValue(args.vector('probabilities')),
    ]),
  ),
  Command(
    name: 'RademacherDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(),
    doc: 'Creates a Rademacher distribution over {-1, 1} with equal probability 1/2.',
    examples: [
      'RademacherDistribution()',
      'variance(RademacherDistribution())',
    ],
    run: (_, _) => _makeDistribution(DistributionKind.rademacher, const []),
  ),

  // ---------------------------------------------------------------------------
  // Multivariate distributions (5)
  // ---------------------------------------------------------------------------
  Command(
    name: 'MultivariateNormalDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('mean', type: ParamType.vector),
        ParamSpec.positional('covariance', type: ParamType.matrix),
      ],
    ),
    doc: 'Creates a Multivariate Normal distribution N(mean, covariance).',
    examples: [
      'MultivariateNormalDistribution([0, 0], [[1, 0.5], [0.5, 1]])',
      'pdf(MultivariateNormalDistribution([0, 0], [[1, 0], [0, 1]]), [x, y])',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.multivariateNormal, [
      VectorValue(args.vector('mean')),
      MatrixValue(args.matrix('covariance')),
    ]),
  ),
  Command(
    name: 'MultivariateStudentDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('location', type: ParamType.vector),
        ParamSpec.positional('shape', type: ParamType.matrix),
        ParamSpec.positional('dof', type: ParamType.expr),
      ],
    ),
    doc: "Creates a Multivariate Student's t-distribution with location, SPD shape matrix, and dof > 0.",
    examples: [
      'MultivariateStudentDistribution([0, 0], [[1, 0], [0, 1]], 5)',
      'pdf(MultivariateStudentDistribution([0, 0], [[1, 0], [0, 1]], 5), [0, 0])',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.multivariateStudent, [
      VectorValue(args.vector('location')),
      MatrixValue(args.matrix('shape')),
      ExprValue(args.expr('dof')),
    ]),
  ),
  Command(
    name: 'DirichletDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('alpha', type: ParamType.vector)],
    ),
    doc: 'Creates a Dirichlet distribution on the simplex with concentration vector alpha > 0.',
    examples: [
      'DirichletDistribution([2, 3, 5])',
      'mean(DirichletDistribution([2, 3, 5]))',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.dirichlet, [
      VectorValue(args.vector('alpha')),
    ]),
  ),
  Command(
    name: 'MultinomialDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('trials', type: ParamType.expr),
        ParamSpec.positional('probabilities', type: ParamType.vector),
      ],
    ),
    doc: 'Creates a Multinomial distribution over count vectors summing to trials.',
    examples: [
      'MultinomialDistribution(10, [0.2, 0.5, 0.3])',
      'pdf(MultinomialDistribution(10, [0.2, 0.5, 0.3]), [2, 5, 3])',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.multinomial, [
      ExprValue(args.expr('trials')),
      VectorValue(args.vector('probabilities')),
    ]),
  ),
  Command(
    name: 'WishartDistribution',
    category: CommandCategory.distributions,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('scale', type: ParamType.matrix),
        ParamSpec.positional('dof', type: ParamType.expr),
      ],
    ),
    doc: 'Creates a Wishart distribution W_p(scale, dof) over symmetric positive-definite matrices.',
    examples: [
      'WishartDistribution([[1, 0], [0, 1]], 5)',
      'mean(WishartDistribution([[1, 0], [0, 1]], 5))',
    ],
    run: (args, _) => _makeDistribution(DistributionKind.wishart, [
      MatrixValue(args.matrix('scale')),
      ExprValue(args.expr('dof')),
    ]),
  ),
];

/// Canonical names of distribution families supported by `fit(...)`.
const List<String> fittableDistributionNames = [
  'NormalDistribution',
  'UniformDistribution',
  'ExponentialDistribution',
  'GammaDistribution',
  'InverseGammaDistribution',
  'BetaDistribution',
  'ChiSquaredDistribution',
  'StudentDistribution',
  'FDistribution',
  'LogNormalDistribution',
  'WeibullDistribution',
  'CauchyDistribution',
  'LaplaceDistribution',
  'LogisticDistribution',
  'ParetoDistribution',
  'DegenerateDistribution',
  'BernoulliDistribution',
  'BinomialDistribution',
  'PoissonDistribution',
  'GeometricDistribution',
  'NegativeBinomialDistribution',
  'DiscreteUniformDistribution',
  'CategoricalDistribution',
  'RademacherDistribution',
  'DirichletDistribution',
  'MultivariateNormalDistribution',
];

// -----------------------------------------------------------------------------
// Shared helpers used by stats.dart and plot.dart
// -----------------------------------------------------------------------------

/// Computes the expected value / mean of [dist].
CalcValue evalDistributionMean(DistributionValue dist, EvaluatorContext ctx) {
  final sym = _symbolicMean(dist);
  if (sym != null && (_hasSymbolicParams(dist) || dist.isExact)) {
    return _simplifyCalcValue(sym, ctx);
  }
  final concrete = _instantiateDistribution(dist);
  return switch (concrete) {
    final Distribution<num> d => ExprValue(_doubleToExpr(d.mean)),
    final MultivariateDistribution<num> d => VectorValue(
      Vector<Expr>.generate(
        d.mean.length,
        (i) => _doubleToExpr(d.mean[i]),
        type: exprDataType,
      ),
    ),
    final WishartDistribution d => MatrixValue(_doubleMatrixToExpr(d.mean)),
    _ => throw ArgumentBindingException(
      'Cannot compute mean for ${dist.displayName}',
    ),
  };
}

/// Computes the median of [dist].
CalcValue evalDistributionMedian(DistributionValue dist, EvaluatorContext ctx) {
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'median() is only defined for univariate distributions (got ${dist.displayName})',
    );
  }
  final sym = _symbolicMedian(dist);
  if (sym != null && (_hasSymbolicParams(dist) || dist.isExact)) {
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }
  final concrete = _instantiateUnivariate(dist);
  return ExprValue(_doubleToExpr(concrete.median));
}

/// Computes the variance of [dist].
CalcValue evalDistributionVariance(
  DistributionValue dist,
  EvaluatorContext ctx,
) {
  if (dist.distribution == DistributionKind.wishart) {
    final w = _instantiateWishart(dist);
    return MatrixValue(_doubleMatrixToExpr(w.variance));
  }
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'Use cov() for multivariate distribution ${dist.displayName}',
    );
  }
  final sym = _symbolicVariance(dist);
  if (sym != null && (_hasSymbolicParams(dist) || dist.isExact)) {
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }
  final concrete = _instantiateUnivariate(dist);
  return ExprValue(_doubleToExpr(concrete.variance));
}

/// Computes the standard deviation of [dist].
CalcValue evalDistributionStd(DistributionValue dist, EvaluatorContext ctx) {
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'std() is only defined for univariate distributions (got ${dist.displayName})',
    );
  }
  final sym = _symbolicVariance(dist);
  if (sym != null && (_hasSymbolicParams(dist) || dist.isExact)) {
    return ExprValue(_sqrt(sym).simplify(assumptions: ctx.assumptions));
  }
  final concrete = _instantiateUnivariate(dist);
  return ExprValue(_doubleToExpr(concrete.standardDeviation));
}

/// Computes the quantile (inverse CDF) of [dist] at probability [p].
CalcValue evalDistributionQuantile(
  DistributionValue dist,
  Expr p,
  EvaluatorContext ctx,
) {
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'quantile() is only defined for univariate distributions (got ${dist.displayName})',
    );
  }
  final hasSym = _hasSymbolicParams(dist) || p.freeVariables.isNotEmpty;
  final pNum = hasSym
      ? exprToDouble(p)
      : _requireRealDouble(p, 'quantile() probability p');
  if (pNum != null && (pNum < 0.0 || pNum > 1.0)) {
    throw ArgumentBindingException('Probability p must be in [0, 1] (got $p)');
  }
  final sym = _symbolicQuantile(dist, p);
  final useSymbolic =
      sym != null &&
      (hasSym ||
          (dist.isExact && !_isRealExpr(p) && pNum != 0.0 && pNum != 1.0));
  if (useSymbolic) {
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }
  if (hasSym) {
    throw ArgumentBindingException(
      'No symbolic closed-form quantile for ${dist.displayName}; supply numeric parameters and probability.',
    );
  }
  final concrete = _instantiateUnivariate(dist);
  final pv = pNum!;
  return switch (concrete) {
    final ContinuousDistribution d => ExprValue(
      _doubleToExpr(d.inverseCumulativeProbability(pv)),
    ),
    final DiscreteDistribution d => ExprValue(
      IntegerNumber.of(d.inverseCumulativeProbability(pv)),
    ),
    _ => throw ArgumentBindingException(
      'Cannot compute quantile for ${dist.displayName}',
    ),
  };
}

/// Computes the covariance matrix of a multivariate [dist].
CalcValue evalDistributionCov(DistributionValue dist, EvaluatorContext ctx) {
  if (dist.distribution == DistributionKind.multivariateNormal) {
    final sigma = dist.params[1] as MatrixValue;
    if (_hasSymbolicParams(dist) || dist.isExact) return sigma;
  }
  if (dist.distribution == DistributionKind.multivariateStudent) {
    final shape = (dist.params[1] as MatrixValue).matrix;
    final nu = (dist.params[2] as ExprValue).expr;
    final nuVal = exprToDouble(nu);
    if (_hasSymbolicParams(dist) ||
        (dist.isExact && nuVal != null && nuVal > 2)) {
      final factor = nu / (nu - IntegerNumber.two);
      final scaled = Matrix<Expr>.generate(
        shape.rowCount,
        shape.columnCount,
        (r, c) => (factor * shape.getUnchecked(r, c)).simplify(
          assumptions: ctx.assumptions,
        ),
        type: exprDataType,
      );
      return MatrixValue(scaled);
    }
  }
  final concrete = _instantiateDistribution(dist);
  if (concrete is MultivariateDistribution<num>) {
    return MatrixValue(_doubleMatrixToExpr(concrete.covariance));
  }
  throw ArgumentBindingException(
    'cov() expects a multivariate distribution or two sample vectors (got ${dist.displayName})',
  );
}

/// Returns the support range of a univariate distribution or a domain summary
/// for multivariate distributions.
CalcValue evalDistributionSupport(DistributionValue dist) {
  if (dist.family == DistributionFamily.multivariate) {
    return switch (dist.distribution) {
      DistributionKind.multivariateNormal ||
      DistributionKind.multivariateStudent => StringValue(
        'ℝ^${(dist.params[0] as VectorValue).vector.length}',
      ),
      DistributionKind.dirichlet => StringValue(
        'Δ^${(dist.params[0] as VectorValue).vector.length - 1} simplex',
      ),
      DistributionKind.multinomial => StringValue(
        'ℕ₀^${(dist.params[1] as VectorValue).vector.length} (sum = ${dist.params[0].toCanonicalText()})',
      ),
      DistributionKind.wishart => StringValue(
        'SPD(${(dist.params[0] as MatrixValue).matrix.rowCount}×${(dist.params[0] as MatrixValue).matrix.rowCount})',
      ),
      _ => StringValue(dist.displayName),
    };
  }
  final concrete = _instantiateUnivariate(dist);
  if (concrete is ContinuousDistribution) {
    Expr boundExpr(double v) {
      if (v.isInfinite) {
        return v.isNegative ? -Constant.infinity : Constant.infinity;
      }
      if (v == v.roundToDouble() && v.abs() < 1e12) {
        return IntegerNumber.of(v.round());
      }
      return RealNumber.fromDouble(v);
    }

    return RangeValue(
      boundExpr(concrete.lowerBound),
      boundExpr(concrete.upperBound),
    );
  }
  if (concrete is DiscreteDistribution) {
    final lo = concrete.lowerBound <= DataType.integer.safeMin
        ? -Constant.infinity
        : IntegerNumber.of(concrete.lowerBound);
    final hi = concrete.upperBound >= DataType.integer.safeMax
        ? Constant.infinity
        : IntegerNumber.of(concrete.upperBound);
    return RangeValue(lo, hi);
  }
  throw ArgumentBindingException(
    'Cannot determine support for ${dist.displayName}',
  );
}

/// Computes the inverse survival function (upper quantile `S⁻¹(p) = Q(1 - p)`)
/// of a univariate distribution [dist] at probability [p] ∈ \[0, 1\].
CalcValue evalDistributionInvSurvival(
  DistributionValue dist,
  Expr p,
  EvaluatorContext ctx,
) {
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'invsurvival() is only defined for univariate distributions (got ${dist.displayName})',
    );
  }
  final hasSym = _hasSymbolicParams(dist) || p.freeVariables.isNotEmpty;
  final pNum = hasSym
      ? exprToDouble(p)
      : _requireRealDouble(p, 'invsurvival() probability p');
  if (pNum != null && (pNum < 0.0 || pNum > 1.0)) {
    throw ArgumentBindingException('Probability p must be in [0, 1] (got $p)');
  }
  final sym = _symbolicQuantile(dist, IntegerNumber.one - p);
  final useSymbolic =
      sym != null &&
      (hasSym ||
          (dist.isExact && !_isRealExpr(p) && pNum != 0.0 && pNum != 1.0));
  if (useSymbolic) {
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }
  if (hasSym) {
    throw ArgumentBindingException(
      'No symbolic closed-form inverse survival for ${dist.displayName}; supply numeric parameters and probability.',
    );
  }
  final concrete = _instantiateUnivariate(dist);
  final pv = pNum!;
  return switch (concrete) {
    final ContinuousDistribution d => ExprValue(
      _doubleToExpr(d.inverseSurvival(pv)),
    ),
    final DiscreteDistribution d => ExprValue(
      IntegerNumber.of(d.inverseSurvival(pv)),
    ),
    _ => throw ArgumentBindingException(
      'Cannot compute inverse survival for ${dist.displayName}',
    ),
  };
}

/// Computes the Mahalanobis distance `sqrt((x - μ)ᵀ Σ⁻¹ (x - μ))` for a
/// multivariate Normal or Student-t distribution at vector [xVal].
CalcValue evalDistributionMahalanobis(DistributionValue dist, CalcValue xVal) {
  if (dist.distribution != DistributionKind.multivariateNormal &&
      dist.distribution != DistributionKind.multivariateStudent) {
    throw ArgumentBindingException(
      'mahalanobis() requires MultivariateNormalDistribution or MultivariateStudentDistribution (got ${dist.displayName})',
    );
  }
  final x = valueToDoubleList(xVal);
  final mu = valueToDoubleList(dist.params[0]);
  if (x.length != mu.length) {
    throw ArgumentBindingException(
      'mahalanobis() vector length (${x.length}) must match distribution dimension (${mu.length})',
    );
  }
  final sigmaExpr = (dist.params[1] as MatrixValue).matrix;
  final d = mu.length;
  final sigma = Matrix<double>.generate(d, d, (r, c) {
    final e = sigmaExpr.getUnchecked(r, c);
    return exprToDouble(e) ??
        (throw ArgumentBindingException(
          'mahalanobis() requires numeric covariance/scale matrix entries (got $e)',
        ));
  }, type: DataType.float64);
  final rhs = Matrix<double>.generate(
    d,
    1,
    (r, _) => x[r] - mu[r],
    type: DataType.float64,
  );
  final sol = sigma.solve(rhs);
  var quad = 0.0;
  for (var i = 0; i < d; i++) {
    quad += (x[i] - mu[i]) * sol.getUnchecked(i, 0);
  }
  if (!quad.isFinite || quad < -1e-9) {
    throw const ArgumentBindingException(
      'mahalanobis() requires a positive-definite covariance/scale matrix',
    );
  }
  return ExprValue(RealNumber.fromDouble(math.sqrt(math.max(0.0, quad))));
}

/// Builds a plottable 2D representation (either a support-guarded PDF [Expr]
/// for continuous distributions, or discrete PMF points `(xs, ys)` for
/// discrete distributions) together with an automatic viewing window.
({
  Expr? expr,
  List<double>? xs,
  List<double>? ys,
  double minX,
  double maxX,
  bool isDiscrete,
})
buildDistributionPlotSpec(
  DistributionValue dist,
  String variable, {
  ({double start, double end})? explicitRange,
}) {
  if (dist.family == DistributionFamily.multivariate) {
    throw const ArgumentBindingException(
      'plot() supports univariate distributions; for 2D multivariate densities use plot3d(pdf(dist, [x, y]), x, y) or heatmap(pdf(dist, [x, y]), x, y).',
    );
  }
  if (_hasSymbolicParams(dist)) {
    throw ArgumentBindingException(
      'Cannot plot ${dist.displayName} with symbolic parameters; supply numeric parameters first.',
    );
  }
  final concrete = _instantiateUnivariate(dist);
  final bounds = explicitRange ?? _defaultPlotBounds(concrete);

  if (concrete is DegenerateDistribution) {
    return (
      expr: null,
      xs: [concrete.k],
      ys: [1.0],
      minX: bounds.start,
      maxX: bounds.end,
      isDiscrete: true,
    );
  }

  if (concrete is DiscreteDistribution) {
    final rangeLo = bounds.start.floor();
    final rangeHi = bounds.end.ceil();
    var lo = math.max(concrete.lowerBound, rangeLo);
    var hi = math.min(concrete.upperBound, rangeHi);
    if (lo > hi) {
      lo = rangeLo;
      hi = math.max(rangeLo, rangeHi);
    }
    final span = hi - lo;
    final step = span > 200 ? (span / 200).ceil() : 1;
    final xs = <double>[];
    final ys = <double>[];
    for (var k = lo; k <= hi; k += step) {
      final p = concrete.probability(k);
      if (p.isFinite) {
        xs.add(k.toDouble());
        ys.add(p);
      }
    }
    return (
      expr: null,
      xs: xs,
      ys: ys,
      minX: lo.toDouble() - 0.5,
      maxX: hi.toDouble() + 0.5,
      isDiscrete: true,
    );
  }

  final xVar = Variable(variable);
  final rawPdf = _symbolicPdf(dist, xVar);
  if (rawPdf == null) {
    throw ArgumentBindingException(
      'Plotting ${dist.displayName} is not supported as a continuous curve.',
    );
  }
  final guarded = _guardContinuousSupport(dist, rawPdf, xVar);
  return (
    expr: guarded,
    xs: null,
    ys: null,
    minX: bounds.start,
    maxX: bounds.end,
    isDiscrete: false,
  );
}

/// Evaluates a univariate [dist] curve (`'pdf'`, `'cdf'`, `'survival'`,
/// `'logpdf'`, or `'hazard'`) numerically over [explicitRange] or its default
/// plotting window.
({
  List<double> xs,
  List<double> ys,
  double minX,
  double maxX,
  bool isDiscrete,
  String defaultMode,
})
sampleDistributionCurve(
  DistributionValue dist, {
  String curve = 'pdf',
  ({double start, double end})? explicitRange,
  int samples = 240,
}) {
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      '1D curve layer($curve) requires a univariate distribution (got ${dist.displayName})',
    );
  }
  if (_hasSymbolicParams(dist)) {
    throw ArgumentBindingException(
      'Cannot plot ${dist.displayName} with symbolic parameters; supply numeric parameters first.',
    );
  }
  final concrete = _instantiateUnivariate(dist);
  final bounds = explicitRange ?? _defaultPlotBounds(concrete);

  double evalAt(double x) {
    if (concrete is ContinuousDistribution) {
      return switch (curve) {
        'cdf' => concrete.cumulativeProbability(x),
        'survival' => concrete.survival(x),
        'logpdf' => concrete.logProbability(x),
        'hazard' => () {
          final s = concrete.survival(x);
          if (s <= 1e-15) return double.nan;
          return concrete.probability(x) / s;
        }(),
        _ => concrete.probability(x),
      };
    }
    if (concrete is DiscreteDistribution) {
      final k = x.round();
      return switch (curve) {
        'cdf' => concrete.cumulativeProbability(k),
        'survival' => concrete.survival(k),
        'logpdf' => concrete.logProbability(k),
        'hazard' => () {
          final s = concrete.survival(k);
          if (s <= 1e-15) return double.nan;
          return concrete.probability(k) / s;
        }(),
        _ => concrete.probability(k),
      };
    }
    return double.nan;
  }

  if (concrete is DegenerateDistribution) {
    final k = concrete.k;
    if (curve == 'cdf' || curve == 'survival') {
      final lo = bounds.start;
      final hi = bounds.end;
      final xs = <double>[lo, k - 1e-6, k, hi];
      final ys = curve == 'cdf'
          ? <double>[0.0, 0.0, 1.0, 1.0]
          : <double>[1.0, 1.0, 0.0, 0.0];
      return (
        xs: xs,
        ys: ys,
        minX: lo,
        maxX: hi,
        isDiscrete: false,
        defaultMode: 'step',
      );
    }
    return (
      xs: [k],
      ys: [if (curve == 'logpdf') 0.0 else 1.0],
      minX: bounds.start,
      maxX: bounds.end,
      isDiscrete: true,
      defaultMode: 'stem',
    );
  }

  if (concrete is DiscreteDistribution) {
    final rangeLo = bounds.start.floor();
    final rangeHi = bounds.end.ceil();
    var lo = math.max(concrete.lowerBound, rangeLo);
    var hi = math.min(concrete.upperBound, rangeHi);
    if (lo > hi) {
      lo = rangeLo;
      hi = math.max(rangeLo, rangeHi);
    }
    final span = hi - lo;
    final step = span > 200 ? (span / 200).ceil() : 1;
    final xs = <double>[];
    final ys = <double>[];
    for (var k = lo; k <= hi; k += step) {
      final y = evalAt(k.toDouble());
      xs.add(k.toDouble());
      ys.add(y.isFinite ? y : double.nan);
    }
    final isStep = curve == 'cdf' || curve == 'survival';
    return (
      xs: xs,
      ys: ys,
      minX: lo.toDouble() - 0.5,
      maxX: hi.toDouble() + 0.5,
      isDiscrete: true,
      defaultMode: isStep ? 'step' : 'stem',
    );
  }

  final n = samples.clamp(32, 800);
  final lo = bounds.start;
  final hi = bounds.end;
  final span = hi - lo;
  final xs = <double>[];
  final ys = <double>[];
  for (var i = 0; i <= n; i++) {
    final x = lo + span * (i / n);
    final y = evalAt(x);
    xs.add(x);
    ys.add(y.isFinite ? y : double.nan);
  }
  return (
    xs: xs,
    ys: ys,
    minX: lo,
    maxX: hi,
    isDiscrete: false,
    defaultMode: 'continuous',
  );
}

/// Builds a 2D scalar density field for any of the 5 multivariate
/// distributions (bivariate Normal/Student-t, 3D Dirichlet simplex,
/// 3-category Multinomial simplex, or 2×2 Wishart diagonal slice).
({
  double Function(double x, double y) fn,
  double minX,
  double maxX,
  double minY,
  double maxY,
  String xLabel,
  String yLabel,
  String zLabel,
})
buildMultivariateDistributionField(
  DistributionValue dist, {
  ({double start, double end})? xRange,
  ({double start, double end})? yRange,
}) {
  if (dist.family != DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'Expected a multivariate distribution (got ${dist.displayName})',
    );
  }
  if (_hasSymbolicParams(dist)) {
    throw ArgumentBindingException(
      'Cannot plot ${dist.displayName} with symbolic parameters; supply numeric parameters first.',
    );
  }
  final concrete = _instantiateDistribution(dist);

  if (concrete is MultivariateNormalDistribution ||
      concrete is MultivariateStudentDistribution) {
    final mv = concrete as MultivariateDistribution<double>;
    if (mv.dimensions != 2) {
      throw ArgumentBindingException(
        'Direct 2D/3D plotting requires a 2D ${dist.displayName} (got dimension ${mv.dimensions})',
      );
    }
    final m = mv.mean;
    final cov = mv.covariance;
    final fallbackLoc = concrete is MultivariateStudentDistribution
        ? concrete.location
        : null;
    final fallbackShape = concrete is MultivariateStudentDistribution
        ? concrete.shape
        : null;
    final c0 = cov.getUnchecked(0, 0);
    final c1 = cov.getUnchecked(1, 1);
    final s0 = c0.isFinite && c0 > 0
        ? math.sqrt(c0)
        : (fallbackShape != null && fallbackShape.getUnchecked(0, 0) > 0
              ? math.sqrt(fallbackShape.getUnchecked(0, 0))
              : 1.0);
    final s1 = c1.isFinite && c1 > 0
        ? math.sqrt(c1)
        : (fallbackShape != null && fallbackShape.getUnchecked(1, 1) > 0
              ? math.sqrt(fallbackShape.getUnchecked(1, 1))
              : 1.0);
    final m0 = m.getUnchecked(0).isFinite
        ? m.getUnchecked(0)
        : (fallbackLoc?.getUnchecked(0) ?? 0.0);
    final m1 = m.getUnchecked(1).isFinite
        ? m.getUnchecked(1)
        : (fallbackLoc?.getUnchecked(1) ?? 0.0);
    return (
      fn: (x, y) {
        final v = mv.probability(
          Vector<double>.fromList([x, y], type: DataType.float64),
        );
        return v.isFinite ? v : double.nan;
      },
      minX: xRange?.start ?? (m0 - 3.5 * s0),
      maxX: xRange?.end ?? (m0 + 3.5 * s0),
      minY: yRange?.start ?? (m1 - 3.5 * s1),
      maxY: yRange?.end ?? (m1 + 3.5 * s1),
      xLabel: 'x₁',
      yLabel: 'x₂',
      zLabel: 'f(x₁, x₂)',
    );
  }

  if (concrete is DirichletDistribution) {
    if (concrete.dimensions != 3) {
      throw ArgumentBindingException(
        'Direct 2-simplex plotting requires a 3-component DirichletDistribution (got dimension ${concrete.dimensions})',
      );
    }
    return (
      fn: (x, y) {
        final z = 1.0 - x - y;
        if (x <= 1e-4 || y <= 1e-4 || z <= 1e-4) return double.nan;
        final v = concrete.probability(
          Vector<double>.fromList([x, y, z], type: DataType.float64),
        );
        return v.isFinite ? v : double.nan;
      },
      minX: xRange?.start ?? 0.0,
      maxX: xRange?.end ?? 1.0,
      minY: yRange?.start ?? 0.0,
      maxY: yRange?.end ?? 1.0,
      xLabel: 'x₁',
      yLabel: 'x₂',
      zLabel: 'f(x₁, x₂, 1−x₁−x₂)',
    );
  }

  if (concrete is MultinomialDistribution) {
    if (concrete.dimensions != 3) {
      throw ArgumentBindingException(
        'Direct 2-simplex plotting requires a 3-category MultinomialDistribution (got dimension ${concrete.dimensions})',
      );
    }
    final n = concrete.trials;
    return (
      fn: (x, y) {
        final k1 = x.round();
        final k2 = y.round();
        final k3 = n - k1 - k2;
        if (k1 < 0 || k2 < 0 || k3 < 0) return double.nan;
        final v = concrete.probability(
          Vector<int>.fromList([k1, k2, k3], type: DataType.int32),
        );
        return v.isFinite ? v : double.nan;
      },
      minX: xRange?.start ?? 0.0,
      maxX: xRange?.end ?? n.toDouble(),
      minY: yRange?.start ?? 0.0,
      maxY: yRange?.end ?? n.toDouble(),
      xLabel: 'k₁',
      yLabel: 'k₂',
      zLabel: 'P(k₁, k₂, n−k₁−k₂)',
    );
  }

  if (concrete is WishartDistribution) {
    final scale = concrete.scale;
    if (scale.rowCount != 2) {
      throw ArgumentBindingException(
        'Direct 2D diagonal-slice plotting requires a 2×2 WishartDistribution (got ${scale.rowCount}×${scale.columnCount})',
      );
    }
    final v11 = scale.getUnchecked(0, 0);
    final v22 = scale.getUnchecked(1, 1);
    final v12 = scale.getUnchecked(0, 1);
    final rho = (v11 > 0 && v22 > 0)
        ? (v12 / math.sqrt(v11 * v22)).clamp(-0.95, 0.95)
        : 0.0;
    final meanMat = concrete.mean;
    final varMat = concrete.variance;
    final m11 = meanMat.getUnchecked(0, 0);
    final m22 = meanMat.getUnchecked(1, 1);
    final s11 = math.sqrt(math.max(1e-6, varMat.getUnchecked(0, 0)));
    final s22 = math.sqrt(math.max(1e-6, varMat.getUnchecked(1, 1)));
    return (
      fn: (w11, w22) {
        if (w11 <= 1e-4 || w22 <= 1e-4) return double.nan;
        final w12 = rho * math.sqrt(w11 * w22);
        final w = Matrix<double>.fromRows([
          [w11, w12],
          [w12, w22],
        ], type: DataType.float64);
        final v = concrete.probability(w);
        return v.isFinite ? v : double.nan;
      },
      minX: xRange?.start ?? 0.1,
      maxX: xRange?.end ?? math.max(2.0, m11 + 3.2 * s11),
      minY: yRange?.start ?? 0.1,
      maxY: yRange?.end ?? math.max(2.0, m22 + 3.2 * s22),
      xLabel: 'W₁₁',
      yLabel: 'W₂₂',
      zLabel: 'f(W)',
    );
  }

  throw ArgumentBindingException(
    'Direct multivariate plotting is not supported for ${dist.displayName}',
  );
}

// -----------------------------------------------------------------------------
// Evaluation of pdf, logpdf, cdf, survival, mode, skewness, kurtosis, sample, fit
// -----------------------------------------------------------------------------

/// Evaluates the probability density (PDF) or probability mass (PMF) of [dist]
/// at [xVal].
CalcValue evalDistributionPdf(
  DistributionValue dist,
  CalcValue xVal,
  EvaluatorContext ctx,
) {
  if (dist.family == DistributionFamily.multivariate) {
    return _evalMultivariatePdf(dist, xVal, ctx, isLog: false);
  }
  if (xVal is! ExprValue) {
    throw ArgumentBindingException(
      'pdf(${dist.displayName}, x) expects a scalar expression for x (got ${xVal.kind})',
    );
  }
  final x = xVal.expr;
  final hasSym = _hasSymbolicParams(dist) || x.freeVariables.isNotEmpty;
  if (hasSym) {
    final sym = _symbolicPdf(dist, x);
    if (sym == null) {
      throw ArgumentBindingException(
        'No symbolic PDF formula for ${dist.displayName}; supply numeric parameters and point x.',
      );
    }
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }

  final concrete = _instantiateUnivariate(dist);
  final xv = _requireRealDouble(
    x,
    'pdf(${dist.displayName}, x)',
    allowInfinite: true,
  );
  if (!ctx.env.settings.approxMode && dist.isExact && !_isRealExpr(x)) {
    if (!_isInsideSupport(concrete, xv)) {
      return ExprValue(IntegerNumber.zero);
    }
    final sym = _symbolicPdf(dist, x);
    if (sym != null && _canEvalSymbolicAt(concrete, xv)) {
      return ExprValue(sym.simplify(assumptions: ctx.assumptions));
    }
  }
  return ExprValue(_doubleToExpr(_evalUnivariateProb(concrete, xv)));
}

/// Evaluates the natural logarithm of the PDF or PMF of [dist] at [xVal].
CalcValue evalDistributionLogPdf(
  DistributionValue dist,
  CalcValue xVal,
  EvaluatorContext ctx,
) {
  if (dist.family == DistributionFamily.multivariate) {
    return _evalMultivariatePdf(dist, xVal, ctx, isLog: true);
  }
  if (xVal is! ExprValue) {
    throw ArgumentBindingException(
      'logpdf(${dist.displayName}, x) expects a scalar expression for x (got ${xVal.kind})',
    );
  }
  final x = xVal.expr;
  final hasSym = _hasSymbolicParams(dist) || x.freeVariables.isNotEmpty;
  if (hasSym) {
    final sym = _symbolicLogPdf(dist, x);
    if (sym == null) {
      throw ArgumentBindingException(
        'No symbolic log-PDF formula for ${dist.displayName}; supply numeric parameters and point x.',
      );
    }
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }

  final concrete = _instantiateUnivariate(dist);
  final xv = _requireRealDouble(
    x,
    'logpdf(${dist.displayName}, x)',
    allowInfinite: true,
  );
  if (!ctx.env.settings.approxMode && dist.isExact && !_isRealExpr(x)) {
    final sym = _symbolicLogPdf(dist, x);
    if (sym != null && _canEvalSymbolicAt(concrete, xv)) {
      return ExprValue(sym.simplify(assumptions: ctx.assumptions));
    }
  }
  return ExprValue(_doubleToExpr(_evalUnivariateLogProb(concrete, xv)));
}

/// Evaluates the cumulative distribution function `P(X <= x)` of [dist].
CalcValue evalDistributionCdf(
  DistributionValue dist,
  Expr x,
  EvaluatorContext ctx,
) {
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'cdf() is only defined for univariate distributions (got ${dist.displayName})',
    );
  }
  final hasSym = _hasSymbolicParams(dist) || x.freeVariables.isNotEmpty;
  if (hasSym) {
    final sym = _symbolicCdf(dist, x);
    if (sym == null) {
      throw ArgumentBindingException(
        'No symbolic CDF formula for ${dist.displayName}; supply numeric parameters and point x.',
      );
    }
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }

  final concrete = _instantiateUnivariate(dist);
  final xv = _requireRealDouble(
    x,
    'cdf(${dist.displayName}, x)',
    allowInfinite: true,
  );
  if (!ctx.env.settings.approxMode && dist.isExact && !_isRealExpr(x)) {
    final sym = _symbolicCdf(dist, x);
    if (sym != null && _canEvalSymbolicAt(concrete, xv)) {
      return ExprValue(sym.simplify(assumptions: ctx.assumptions));
    }
  }
  return ExprValue(_doubleToExpr(_evalUnivariateCdf(concrete, xv)));
}

/// Evaluates the survival function `S(x) = P(X > x) = 1 - F(x)` of [dist].
CalcValue evalDistributionSurvival(
  DistributionValue dist,
  Expr x,
  EvaluatorContext ctx,
) {
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'survival() is only defined for univariate distributions (got ${dist.displayName})',
    );
  }
  final hasSym = _hasSymbolicParams(dist) || x.freeVariables.isNotEmpty;
  if (hasSym) {
    final sym = _symbolicSurvival(dist, x);
    if (sym == null) {
      throw ArgumentBindingException(
        'No symbolic survival formula for ${dist.displayName}; supply numeric parameters and point x.',
      );
    }
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }

  final concrete = _instantiateUnivariate(dist);
  final xv = _requireRealDouble(
    x,
    'survival(${dist.displayName}, x)',
    allowInfinite: true,
  );
  if (!ctx.env.settings.approxMode && dist.isExact && !_isRealExpr(x)) {
    final sym = _symbolicSurvival(dist, x);
    if (sym != null && _canEvalSymbolicAt(concrete, xv)) {
      return ExprValue(sym.simplify(assumptions: ctx.assumptions));
    }
  }
  return ExprValue(_doubleToExpr(_evalUnivariateSurvival(concrete, xv)));
}

/// Computes the mode (most likely value) of [dist].
CalcValue evalDistributionMode(DistributionValue dist, EvaluatorContext ctx) {
  if (dist.distribution == DistributionKind.wishart) {
    final w = _instantiateWishart(dist);
    return MatrixValue(_doubleMatrixToExpr(w.mode));
  }
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'mode() is not defined for ${dist.displayName}',
    );
  }
  final sym = _symbolicMode(dist);
  if (sym != null && (_hasSymbolicParams(dist) || dist.isExact)) {
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }
  final concrete = _instantiateUnivariate(dist);
  return ExprValue(_doubleToExpr(concrete.mode));
}

/// Computes the theoretical skewness of [dist].
CalcValue evalDistributionSkewness(
  DistributionValue dist,
  EvaluatorContext ctx,
) {
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'skewness() is only defined for univariate distributions (got ${dist.displayName})',
    );
  }
  final sym = _symbolicSkewness(dist);
  if (sym != null && (_hasSymbolicParams(dist) || dist.isExact)) {
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }
  final concrete = _instantiateUnivariate(dist);
  return ExprValue(_doubleToExpr(concrete.skewness));
}

/// Computes the theoretical excess kurtosis of [dist].
CalcValue evalDistributionKurtosis(
  DistributionValue dist,
  EvaluatorContext ctx,
) {
  if (dist.family == DistributionFamily.multivariate) {
    throw ArgumentBindingException(
      'kurtosis() is only defined for univariate distributions (got ${dist.displayName})',
    );
  }
  final sym = _symbolicKurtosis(dist);
  if (sym != null && (_hasSymbolicParams(dist) || dist.isExact)) {
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }
  final concrete = _instantiateUnivariate(dist);
  return ExprValue(_doubleToExpr(concrete.excessKurtosis));
}

/// Draws one or [count] pseudo-random samples from [dist].
CalcValue evalDistributionSample(
  DistributionValue dist, {
  int? count,
  int? seed,
}) {
  if (_hasSymbolicParams(dist)) {
    throw ArgumentBindingException(
      'Cannot sample from ${dist.displayName} with symbolic parameters; supply numeric parameters.',
    );
  }
  if (count != null && (count < 1 || count > 100000)) {
    throw ArgumentBindingException(
      'sample() count n must be between 1 and 100000 (got $count)',
    );
  }
  final rng = seed != null ? math.Random(seed) : null;
  final concrete = _instantiateDistribution(dist);

  if (concrete is ContinuousDistribution) {
    if (count == null) {
      return ExprValue(RealNumber.fromDouble(concrete.sample(random: rng)));
    }
    return VectorValue(
      Vector<Expr>.generate(
        count,
        (_) => RealNumber.fromDouble(concrete.sample(random: rng)),
        type: exprDataType,
      ),
    );
  }
  if (concrete is DiscreteDistribution) {
    if (count == null) {
      return ExprValue(IntegerNumber.of(concrete.sample(random: rng)));
    }
    return VectorValue(
      Vector<Expr>.generate(
        count,
        (_) => IntegerNumber.of(concrete.sample(random: rng)),
        type: exprDataType,
      ),
    );
  }
  if (concrete is MultivariateDistribution<double>) {
    VectorValue draw() {
      final s = concrete.sample(random: rng);
      return VectorValue(
        Vector<Expr>.generate(
          s.length,
          (i) => RealNumber.fromDouble(s[i]),
          type: exprDataType,
        ),
      );
    }

    if (count == null) return draw();
    return ListValue([for (var i = 0; i < count; i++) draw()]);
  }
  if (concrete is MultivariateDistribution<int>) {
    VectorValue draw() {
      final s = concrete.sample(random: rng);
      return VectorValue(
        Vector<Expr>.generate(
          s.length,
          (i) => IntegerNumber.of(s[i]),
          type: exprDataType,
        ),
      );
    }

    if (count == null) return draw();
    return ListValue([for (var i = 0; i < count; i++) draw()]);
  }
  if (concrete is WishartDistribution) {
    MatrixValue draw() =>
        MatrixValue(_doubleMatrixToExpr(concrete.sample(random: rng)));

    if (count == null) return draw();
    return ListValue([for (var i = 0; i < count; i++) draw()]);
  }
  throw ArgumentBindingException('Cannot sample from ${dist.displayName}');
}

/// Fits the named distribution [name] to sample data [dataVal].
CalcValue evalDistributionFit(
  String name,
  CalcValue dataVal, {
  int? n,
  double? r,
}) {
  List<double> doubles() => valueToDoubleList(dataVal);
  List<int> ints() => [
    for (final v in doubles())
      if (v == v.truncateToDouble())
        v.toInt()
      else
        throw ArgumentBindingException(
          '$name fit requires integer samples (got $v)',
        ),
  ];
  List<Vector<double>> vectors() => switch (dataVal) {
    MatrixValue(:final matrix) => [
      for (var row = 0; row < matrix.rowCount; row++)
        Vector<double>.generate(matrix.columnCount, (col) {
          final e = matrix.getUnchecked(row, col);
          return exprToDouble(e) ??
              (throw ArgumentBindingException(
                'fit($name) matrix entries must be real numbers (got $e)',
              ));
        }, type: DataType.float64),
    ],
    ListValue(:final elements) => [
      for (final el in elements)
        Vector<double>.fromList(valueToDoubleList(el), type: DataType.float64),
    ],
    _ => throw ArgumentBindingException(
      'fit($name) expects a matrix (rows = samples) or list of vectors',
    ),
  };

  ExprValue numVal(double v) => ExprValue(RealNumber.fromDouble(v));
  ExprValue intVal(int v) => ExprValue(IntegerNumber.of(v));

  return switch (name) {
    'NormalDistribution' => () {
      final d = NormalDistribution.fit(doubles());
      return DistributionValue(DistributionKind.normal, [
        numVal(d.mean),
        numVal(d.standardDeviation),
      ]);
    }(),
    'UniformDistribution' => () {
      final d = UniformDistribution.fit(doubles());
      return DistributionValue(DistributionKind.uniform, [
        numVal(d.min),
        numVal(d.max),
      ]);
    }(),
    'ExponentialDistribution' => () {
      final d = ExponentialDistribution.fit(doubles());
      return DistributionValue(DistributionKind.exponential, [numVal(d.rate)]);
    }(),
    'GammaDistribution' => () {
      final d = GammaDistribution.fit(doubles());
      return DistributionValue(DistributionKind.gamma, [
        numVal(d.shape),
        numVal(d.scale),
      ]);
    }(),
    'InverseGammaDistribution' => () {
      final d = InverseGammaDistribution.fit(doubles());
      return DistributionValue(DistributionKind.inverseGamma, [
        numVal(d.shape),
        numVal(d.scale),
      ]);
    }(),
    'BetaDistribution' => () {
      final d = BetaDistribution.fit(doubles());
      return DistributionValue(DistributionKind.beta, [
        numVal(d.alpha),
        numVal(d.beta),
      ]);
    }(),
    'ChiSquaredDistribution' => () {
      final d = ChiSquaredDistribution.fit(doubles());
      return DistributionValue(DistributionKind.chiSquared, [
        numVal(d.degreesOfFreedom),
      ]);
    }(),
    'StudentDistribution' => () {
      final d = StudentDistribution.fit(doubles());
      return DistributionValue(DistributionKind.student, [
        numVal(d.degreesOfFreedom),
      ]);
    }(),
    'FDistribution' => () {
      final d = FDistribution.fit(doubles());
      return DistributionValue(DistributionKind.f, [
        numVal(d.d1),
        numVal(d.d2),
      ]);
    }(),
    'LogNormalDistribution' => () {
      final d = LogNormalDistribution.fit(doubles());
      return DistributionValue(DistributionKind.logNormal, [
        numVal(d.mu),
        numVal(d.sigma),
      ]);
    }(),
    'WeibullDistribution' => () {
      final d = WeibullDistribution.fit(doubles());
      return DistributionValue(DistributionKind.weibull, [
        numVal(d.shape),
        numVal(d.scale),
      ]);
    }(),
    'CauchyDistribution' => () {
      final d = CauchyDistribution.fit(doubles());
      return DistributionValue(DistributionKind.cauchy, [
        numVal(d.location),
        numVal(d.scale),
      ]);
    }(),
    'LaplaceDistribution' => () {
      final d = LaplaceDistribution.fit(doubles());
      return DistributionValue(DistributionKind.laplace, [
        numVal(d.location),
        numVal(d.scale),
      ]);
    }(),
    'LogisticDistribution' => () {
      final d = LogisticDistribution.fit(doubles());
      return DistributionValue(DistributionKind.logistic, [
        numVal(d.location),
        numVal(d.scale),
      ]);
    }(),
    'ParetoDistribution' => () {
      final d = ParetoDistribution.fit(doubles());
      return DistributionValue(DistributionKind.pareto, [
        numVal(d.shape),
        numVal(d.scale),
      ]);
    }(),
    'DegenerateDistribution' => () {
      final d = DegenerateDistribution.fit(doubles());
      return DistributionValue(DistributionKind.degenerate, [numVal(d.k)]);
    }(),
    'BernoulliDistribution' => () {
      final d = BernoulliDistribution.fit(doubles());
      return DistributionValue(DistributionKind.bernoulli, [numVal(d.p)]);
    }(),
    'BinomialDistribution' => () {
      final d = BinomialDistribution.fit(ints(), n: n);
      return DistributionValue(DistributionKind.binomial, [
        intVal(d.n),
        numVal(d.p),
      ]);
    }(),
    'PoissonDistribution' => () {
      final d = PoissonDistribution.fit(doubles());
      return DistributionValue(DistributionKind.poisson, [numVal(d.rate)]);
    }(),
    'GeometricDistribution' => () {
      final d = GeometricDistribution.fit(doubles());
      return DistributionValue(DistributionKind.geometric, [numVal(d.p)]);
    }(),
    'NegativeBinomialDistribution' => () {
      final d = NegativeBinomialDistribution.fit(doubles(), r: r);
      return DistributionValue(DistributionKind.negativeBinomial, [
        numVal(d.r),
        numVal(d.p),
      ]);
    }(),
    'DiscreteUniformDistribution' => () {
      final d = DiscreteUniformDistribution.fit(ints());
      return DistributionValue(DistributionKind.discreteUniform, [
        intVal(d.min),
        intVal(d.max),
      ]);
    }(),
    'CategoricalDistribution' => () {
      final d = CategoricalDistribution.fit(ints());
      final probs = Vector<Expr>.generate(
        d.probabilities.length,
        (i) => RealNumber.fromDouble(d.probabilities[i]),
        type: exprDataType,
      );
      return DistributionValue(DistributionKind.categorical, [
        VectorValue(probs),
      ]);
    }(),
    'RademacherDistribution' => () {
      RademacherDistribution.fit(doubles());
      return const DistributionValue(DistributionKind.rademacher, []);
    }(),
    'DirichletDistribution' => () {
      final d = DirichletDistribution.fit(vectors());
      final alpha = Vector<Expr>.generate(
        d.alpha.length,
        (i) => RealNumber.fromDouble(d.alpha[i]),
        type: exprDataType,
      );
      return DistributionValue(DistributionKind.dirichlet, [
        VectorValue(alpha),
      ]);
    }(),
    'MultivariateNormalDistribution' => () {
      final d = MultivariateNormalDistribution.fit(vectors());
      final meanVec = Vector<Expr>.generate(
        d.mean.length,
        (i) => RealNumber.fromDouble(d.mean[i]),
        type: exprDataType,
      );
      return DistributionValue(DistributionKind.multivariateNormal, [
        VectorValue(meanVec),
        MatrixValue(_doubleMatrixToExpr(d.covariance)),
      ]);
    }(),
    _ => throw ArgumentBindingException("Unsupported fit target '$name'"),
  };
}

// -----------------------------------------------------------------------------
// Constructor validation, instantiation & multivariate PDF helper
// -----------------------------------------------------------------------------

DistributionValue _makeDistribution(
  DistributionKind kind,
  List<CalcValue> params,
) {
  final distVal = DistributionValue(kind, params);
  if (!_hasSymbolicParams(distVal)) {
    // Validate domain constraints eagerly on concrete numeric parameters.
    _instantiateDistribution(distVal);
  }
  return distVal;
}

bool _hasSymbolicParams(DistributionValue dist) {
  for (final p in dist.params) {
    switch (p) {
      case ExprValue(:final expr):
        if (expr.freeVariables.isNotEmpty) return true;
      case VectorValue(:final vector):
        for (var i = 0; i < vector.length; i++) {
          if (vector.getUnchecked(i).freeVariables.isNotEmpty) return true;
        }
      case MatrixValue(:final matrix):
        for (var r = 0; r < matrix.rowCount; r++) {
          for (var c = 0; c < matrix.columnCount; c++) {
            if (matrix.getUnchecked(r, c).freeVariables.isNotEmpty) return true;
          }
        }
      default:
        break;
    }
  }
  return false;
}

bool _isRealExpr(Expr expr) => expr.anyNode((n) => n is RealNumber);

double _paramDouble(DistributionValue d, int idx) {
  final e = (d.params[idx] as ExprValue).expr;
  return exprToDouble(e) ??
      (throw ArgumentBindingException(
        '${d.displayName} parameter ${idx + 1} must be a real number (got $e)',
      ));
}

int _paramInt(DistributionValue d, int idx) {
  final v = _paramDouble(d, idx);
  if (!v.isFinite || v != v.truncateToDouble()) {
    throw ArgumentBindingException(
      '${d.displayName} parameter ${idx + 1} must be an integer (got $v)',
    );
  }
  return v.toInt();
}

Vector<double> _paramDoubleVector(DistributionValue d, int idx) {
  final vec = (d.params[idx] as VectorValue).vector;
  return Vector<double>.generate(vec.length, (i) {
    final e = vec.getUnchecked(i);
    return exprToDouble(e) ??
        (throw ArgumentBindingException(
          '${d.displayName} vector entries must be real numbers (got $e)',
        ));
  }, type: DataType.float64);
}

Matrix<double> _paramDoubleMatrix(DistributionValue d, int idx) {
  final mat = (d.params[idx] as MatrixValue).matrix;
  return Matrix<double>.generate(mat.rowCount, mat.columnCount, (r, c) {
    final e = mat.getUnchecked(r, c);
    return exprToDouble(e) ??
        (throw ArgumentBindingException(
          '${d.displayName} matrix entries must be real numbers (got $e)',
        ));
  }, type: DataType.float64);
}

Object _instantiateDistribution(
  DistributionValue d,
) => switch (d.distribution) {
  DistributionKind.normal => NormalDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.uniform => UniformDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.exponential => ExponentialDistribution(_paramDouble(d, 0)),
  DistributionKind.gamma => GammaDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.inverseGamma => InverseGammaDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.beta => BetaDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.chiSquared => ChiSquaredDistribution(_paramDouble(d, 0)),
  DistributionKind.student => StudentDistribution(_paramDouble(d, 0)),
  DistributionKind.f => FDistribution(_paramDouble(d, 0), _paramDouble(d, 1)),
  DistributionKind.logNormal => LogNormalDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.weibull => WeibullDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.cauchy => CauchyDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.laplace => LaplaceDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.logistic => LogisticDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.pareto => ParetoDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.degenerate => DegenerateDistribution(_paramDouble(d, 0)),
  DistributionKind.bernoulli => BernoulliDistribution(_paramDouble(d, 0)),
  DistributionKind.binomial => BinomialDistribution(
    _paramInt(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.poisson => PoissonDistribution(_paramDouble(d, 0)),
  DistributionKind.geometric => GeometricDistribution(_paramDouble(d, 0)),
  DistributionKind.negativeBinomial => NegativeBinomialDistribution(
    _paramDouble(d, 0),
    _paramDouble(d, 1),
  ),
  DistributionKind.hypergeometric => HypergeometricDistribution(
    _paramInt(d, 0),
    _paramInt(d, 1),
    _paramInt(d, 2),
  ),
  DistributionKind.discreteUniform => DiscreteUniformDistribution(
    _paramInt(d, 0),
    _paramInt(d, 1),
  ),
  DistributionKind.categorical => CategoricalDistribution([
    for (var i = 0; i < _paramDoubleVector(d, 0).length; i++)
      _paramDoubleVector(d, 0)[i],
  ]),
  DistributionKind.rademacher => const RademacherDistribution(),
  DistributionKind.multivariateNormal => MultivariateNormalDistribution(
    _paramDoubleVector(d, 0),
    _paramDoubleMatrix(d, 1),
  ),
  DistributionKind.multivariateStudent => MultivariateStudentDistribution(
    _paramDoubleVector(d, 0),
    _paramDoubleMatrix(d, 1),
    _paramDouble(d, 2),
  ),
  DistributionKind.dirichlet => DirichletDistribution(_paramDoubleVector(d, 0)),
  DistributionKind.multinomial => MultinomialDistribution(
    _paramInt(d, 0),
    _paramDoubleVector(d, 1),
  ),
  DistributionKind.wishart => WishartDistribution(
    _paramDoubleMatrix(d, 0),
    _paramDouble(d, 1),
  ),
};

Distribution<num> _instantiateUnivariate(DistributionValue d) =>
    _instantiateDistribution(d) as Distribution<num>;

WishartDistribution _instantiateWishart(DistributionValue d) =>
    _instantiateDistribution(d) as WishartDistribution;

CalcValue _evalMultivariatePdf(
  DistributionValue dist,
  CalcValue xVal,
  EvaluatorContext ctx, {
  required bool isLog,
}) {
  if (dist.distribution == DistributionKind.wishart) {
    if (xVal is! MatrixValue) {
      throw ArgumentBindingException(
        '${isLog ? 'logpdf' : 'pdf'}(WishartDistribution, X) expects a matrix X (got ${xVal.kind})',
      );
    }
    final w = _instantiateWishart(dist);
    final mat = _exprMatrixToDouble(xVal.matrix, 'X');
    final res = isLog ? w.logProbability(mat) : w.probability(mat);
    return ExprValue(_doubleToExpr(res));
  }

  final exprs = valueToExprList(xVal);
  final hasSym =
      _hasSymbolicParams(dist) || exprs.any((e) => e.freeVariables.isNotEmpty);

  if (hasSym) {
    final sym = isLog
        ? _symbolicMultivariateLogPdf(dist, exprs, ctx)
        : _symbolicMultivariatePdf(dist, exprs, ctx);
    if (sym == null) {
      throw ArgumentBindingException(
        'No symbolic ${isLog ? 'log-PDF' : 'PDF'} formula for ${dist.displayName}; supply numeric parameters and point.',
      );
    }
    return ExprValue(sym.simplify(assumptions: ctx.assumptions));
  }

  final concrete = _instantiateDistribution(dist);
  final opName = isLog ? 'logpdf' : 'pdf';
  if (concrete is MultivariateDistribution<double>) {
    final vec = Vector<double>.fromList([
      for (final e in exprs)
        _requireRealDouble(e, '$opName(${dist.displayName}, x)'),
    ], type: DataType.float64);
    final res = isLog
        ? concrete.logProbability(vec)
        : concrete.probability(vec);
    return ExprValue(_doubleToExpr(res));
  }
  if (concrete is MultivariateDistribution<int>) {
    final ints = <int>[];
    for (final e in exprs) {
      final v = _requireRealDouble(e, '$opName(${dist.displayName}, x)');
      if (v != v.truncateToDouble()) {
        return ExprValue(isLog ? -Constant.infinity : IntegerNumber.zero);
      }
      ints.add(v.toInt());
    }
    final vec = Vector<int>.fromList(ints, type: DataType.int64);
    final res = isLog
        ? concrete.logProbability(vec)
        : concrete.probability(vec);
    return ExprValue(_doubleToExpr(res));
  }
  throw ArgumentBindingException(
    'Unsupported distribution ${dist.displayName}',
  );
}

// -----------------------------------------------------------------------------
// Symbolic closed-form formulas (enabling diff, integrate, limit, series, solve)
// -----------------------------------------------------------------------------

Expr _p(DistributionValue d, int idx) => (d.params[idx] as ExprValue).expr;
Expr _pow(Expr base, Expr exponent) => Pow.of(base, exponent);
Expr _exp(Expr exponent) => Pow.of(Constant.e, exponent);
Expr _sqrt(Expr value) => Pow.of(value, FractionNumber.half);

Expr? _symbolicPdf(DistributionValue d, Expr x) {
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  const half = FractionNumber.half;
  const pi = Constant.pi;
  return switch (d.distribution) {
    DistributionKind.normal => () {
      final mu = _p(d, 0);
      final sigma = _p(d, 1);
      final z = (x - mu) / sigma;
      return _exp(-half * _pow(z, two)) / (sigma * _sqrt(two) * _sqrt(pi));
    }(),
    DistributionKind.uniform => one / (_p(d, 1) - _p(d, 0)),
    DistributionKind.exponential => () {
      final rate = _p(d, 0);
      return rate * _exp(-rate * x);
    }(),
    DistributionKind.gamma => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      return _pow(x, a - one) * _exp(-x / b) / (Fn.gamma(a) * _pow(b, a));
    }(),
    DistributionKind.inverseGamma => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      return _pow(b, a) / Fn.gamma(a) * _pow(x, -a - one) * _exp(-b / x);
    }(),
    DistributionKind.beta => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      return _pow(x, a - one) * _pow(one - x, b - one) / Fn.beta(a, b);
    }(),
    DistributionKind.chiSquared => () {
      final k = _p(d, 0);
      final k2 = k / two;
      return _pow(x, k2 - one) *
          _exp(-x / two) /
          (_pow(two, k2) * Fn.gamma(k2));
    }(),
    DistributionKind.student => () {
      final nu = _p(d, 0);
      final halfNu = nu / two;
      final halfNu1 = (nu + one) / two;
      return Fn.gamma(halfNu1) /
          (_sqrt(nu * pi) * Fn.gamma(halfNu)) *
          _pow(one + _pow(x, two) / nu, -halfNu1);
    }(),
    DistributionKind.f => () {
      final d1 = _p(d, 0);
      final d2 = _p(d, 1);
      return _sqrt(
            _pow(d1 * x, d1) * _pow(d2, d2) / _pow(d1 * x + d2, d1 + d2),
          ) /
          (x * Fn.beta(d1 / two, d2 / two));
    }(),
    DistributionKind.logNormal => () {
      final mu = _p(d, 0);
      final sigma = _p(d, 1);
      final z = (Fn.ln(x) - mu) / sigma;
      return _exp(-half * _pow(z, two)) / (x * sigma * _sqrt(two * pi));
    }(),
    DistributionKind.weibull => () {
      final k = _p(d, 0);
      final l = _p(d, 1);
      return (k / l) * _pow(x / l, k - one) * _exp(-_pow(x / l, k));
    }(),
    DistributionKind.cauchy => () {
      final x0 = _p(d, 0);
      final g = _p(d, 1);
      return one / (pi * g * (one + _pow((x - x0) / g, two)));
    }(),
    DistributionKind.laplace => () {
      final mu = _p(d, 0);
      final b = _p(d, 1);
      return _exp(-Fn.abs(x - mu) / b) / (two * b);
    }(),
    DistributionKind.logistic => () {
      final mu = _p(d, 0);
      final s = _p(d, 1);
      final e = _exp(-(x - mu) / s);
      return e / (s * _pow(one + e, two));
    }(),
    DistributionKind.pareto => () {
      final a = _p(d, 0);
      final xm = _p(d, 1);
      return a * _pow(xm, a) / _pow(x, a + one);
    }(),
    DistributionKind.bernoulli => () {
      final p = _p(d, 0);
      return _pow(p, x) * _pow(one - p, one - x);
    }(),
    DistributionKind.binomial => () {
      final n = _p(d, 0);
      final p = _p(d, 1);
      return Fn.binomial(n, x) * _pow(p, x) * _pow(one - p, n - x);
    }(),
    DistributionKind.poisson => () {
      final rate = _p(d, 0);
      return _pow(rate, x) * _exp(-rate) / Fn.factorial(x);
    }(),
    DistributionKind.geometric => () {
      final p = _p(d, 0);
      return _pow(one - p, x) * p;
    }(),
    DistributionKind.negativeBinomial => () {
      final r = _p(d, 0);
      final p = _p(d, 1);
      return Fn.gamma(x + r) /
          (Fn.gamma(r) * Fn.factorial(x)) *
          _pow(one - p, r) *
          _pow(p, x);
    }(),
    DistributionKind.hypergeometric => () {
      final pop = _p(d, 0);
      final succ = _p(d, 1);
      final draws = _p(d, 2);
      return Fn.binomial(succ, x) *
          Fn.binomial(pop - succ, draws - x) /
          Fn.binomial(pop, draws);
    }(),
    DistributionKind.discreteUniform => one / (_p(d, 1) - _p(d, 0) + one),
    DistributionKind.rademacher => half,
    _ => null,
  };
}

Expr? _symbolicLogPdf(DistributionValue d, Expr x) {
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  const half = FractionNumber.half;
  const pi = Constant.pi;
  return switch (d.distribution) {
    DistributionKind.normal => () {
      final mu = _p(d, 0);
      final sigma = _p(d, 1);
      final z = (x - mu) / sigma;
      return -half * _pow(z, two) - Fn.ln(sigma) - half * Fn.ln(two * pi);
    }(),
    DistributionKind.uniform => -Fn.ln(_p(d, 1) - _p(d, 0)),
    DistributionKind.exponential => () {
      final rate = _p(d, 0);
      return Fn.ln(rate) - rate * x;
    }(),
    DistributionKind.gamma => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      return (a - one) * Fn.ln(x) - x / b - Fn.logGamma(a) - a * Fn.ln(b);
    }(),
    DistributionKind.inverseGamma => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      return a * Fn.ln(b) - Fn.logGamma(a) - (a + one) * Fn.ln(x) - b / x;
    }(),
    DistributionKind.laplace => () {
      final mu = _p(d, 0);
      final b = _p(d, 1);
      return -Fn.ln(two * b) - Fn.abs(x - mu) / b;
    }(),
    DistributionKind.pareto => () {
      final a = _p(d, 0);
      final xm = _p(d, 1);
      return Fn.ln(a) + a * Fn.ln(xm) - (a + one) * Fn.ln(x);
    }(),
    _ => () {
      final pdf = _symbolicPdf(d, x);
      return pdf == null ? null : Fn.ln(pdf);
    }(),
  };
}

Expr? _symbolicMultivariatePdf(
  DistributionValue d,
  List<Expr> xs,
  EvaluatorContext ctx,
) {
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  const half = FractionNumber.half;
  const pi = Constant.pi;

  switch (d.distribution) {
    case DistributionKind.multivariateNormal:
      final mu = (d.params[0] as VectorValue).vector;
      final sigma = (d.params[1] as MatrixValue).matrix;
      final p = mu.length;
      if (xs.length != p) {
        throw ArgumentBindingException(
          'Expected point vector of length $p (got ${xs.length})',
        );
      }
      final inv = sigma.inverse(assumptions: ctx.assumptions);
      if (inv == null) {
        throw const ArgumentBindingException(
          'Covariance matrix is singular and cannot be inverted.',
        );
      }
      final det = sigma.determinant(assumptions: ctx.assumptions);
      final quad = _quadraticForm(xs, mu, inv);
      return _pow(two * pi, -IntegerNumber.of(p) * half) *
          _pow(det, -half) *
          _exp(-half * quad);

    case DistributionKind.multivariateStudent:
      final loc = (d.params[0] as VectorValue).vector;
      final shape = (d.params[1] as MatrixValue).matrix;
      final nu = _p(d, 2);
      final p = loc.length;
      if (xs.length != p) {
        throw ArgumentBindingException(
          'Expected point vector of length $p (got ${xs.length})',
        );
      }
      final inv = shape.inverse(assumptions: ctx.assumptions);
      if (inv == null) {
        throw const ArgumentBindingException(
          'Shape matrix is singular and cannot be inverted.',
        );
      }
      final det = shape.determinant(assumptions: ctx.assumptions);
      final quad = _quadraticForm(xs, loc, inv);
      final pExpr = IntegerNumber.of(p);
      return Fn.gamma((nu + pExpr) / two) /
          (Fn.gamma(nu / two) * _pow(nu * pi, pExpr * half) * _sqrt(det)) *
          _pow(one + quad / nu, -(nu + pExpr) / two);

    case DistributionKind.dirichlet:
      final alpha = (d.params[0] as VectorValue).vector;
      final k = alpha.length;
      if (xs.length != k) {
        throw ArgumentBindingException(
          'Expected point vector of length $k (got ${xs.length})',
        );
      }
      var alphaSum = IntegerNumber.zero as Expr;
      var gammaProd = one as Expr;
      var xProd = one as Expr;
      for (var i = 0; i < k; i++) {
        final ai = alpha.getUnchecked(i);
        alphaSum = alphaSum + ai;
        gammaProd = gammaProd * Fn.gamma(ai);
        xProd = xProd * _pow(xs[i], ai - one);
      }
      return Fn.gamma(alphaSum) / gammaProd * xProd;

    default:
      return null;
  }
}

Expr? _symbolicMultivariateLogPdf(
  DistributionValue d,
  List<Expr> xs,
  EvaluatorContext ctx,
) {
  final pdf = _symbolicMultivariatePdf(d, xs, ctx);
  return pdf == null ? null : Fn.ln(pdf);
}

Expr _quadraticForm(List<Expr> xs, Vector<Expr> mu, Matrix<Expr> inv) {
  final p = xs.length;
  final diff = [for (var i = 0; i < p; i++) xs[i] - mu.getUnchecked(i)];
  final terms = <Expr>[];
  for (var i = 0; i < p; i++) {
    for (var j = 0; j < p; j++) {
      final entry = inv.getUnchecked(i, j);
      if (entry == IntegerNumber.zero) continue;
      terms.add(entry * diff[i] * diff[j]);
    }
  }
  return terms.isEmpty ? IntegerNumber.zero : Add.of(terms);
}

Expr? _symbolicCdf(DistributionValue d, Expr x) {
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  const half = FractionNumber.half;
  const pi = Constant.pi;
  return switch (d.distribution) {
    DistributionKind.normal => () {
      final mu = _p(d, 0);
      final sigma = _p(d, 1);
      return half * (one + Fn.erf((x - mu) / (sigma * _sqrt(two))));
    }(),
    DistributionKind.uniform => (x - _p(d, 0)) / (_p(d, 1) - _p(d, 0)),
    DistributionKind.exponential => one - _exp(-_p(d, 0) * x),
    DistributionKind.gamma => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      return Fn.lowerGamma(a, x / b) / Fn.gamma(a);
    }(),
    DistributionKind.inverseGamma => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      return Fn.upperGamma(a, b / x) / Fn.gamma(a);
    }(),
    DistributionKind.chiSquared => () {
      final k = _p(d, 0);
      return Fn.lowerGamma(k / two, x / two) / Fn.gamma(k / two);
    }(),
    DistributionKind.logNormal => () {
      final mu = _p(d, 0);
      final sigma = _p(d, 1);
      return half * (one + Fn.erf((Fn.ln(x) - mu) / (sigma * _sqrt(two))));
    }(),
    DistributionKind.weibull => one - _exp(-_pow(x / _p(d, 1), _p(d, 0))),
    DistributionKind.cauchy => half + Fn.atan((x - _p(d, 0)) / _p(d, 1)) / pi,
    DistributionKind.laplace => () {
      final mu = _p(d, 0);
      final b = _p(d, 1);
      return Piecewise([
        (
          relation: Relational(RelationalOp.lessThan, x, mu),
          expr: half * _exp((x - mu) / b),
        ),
      ], otherwise: one - half * _exp(-(x - mu) / b));
    }(),
    DistributionKind.logistic => one / (one + _exp(-(x - _p(d, 0)) / _p(d, 1))),
    DistributionKind.pareto => one - _pow(_p(d, 1) / x, _p(d, 0)),
    DistributionKind.degenerate => Piecewise([
      (
        relation: Relational(RelationalOp.lessThan, x, _p(d, 0)),
        expr: IntegerNumber.zero,
      ),
    ], otherwise: one),
    DistributionKind.geometric => one - _pow(one - _p(d, 0), x + one),
    _ => null,
  };
}

Expr? _symbolicSurvival(DistributionValue d, Expr x) {
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  const half = FractionNumber.half;
  return switch (d.distribution) {
    DistributionKind.normal => () {
      final mu = _p(d, 0);
      final sigma = _p(d, 1);
      return half * Fn.erfc((x - mu) / (sigma * _sqrt(two)));
    }(),
    DistributionKind.exponential => _exp(-_p(d, 0) * x),
    DistributionKind.gamma => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      return Fn.upperGamma(a, x / b) / Fn.gamma(a);
    }(),
    DistributionKind.inverseGamma => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      return Fn.lowerGamma(a, b / x) / Fn.gamma(a);
    }(),
    DistributionKind.chiSquared => () {
      final k = _p(d, 0);
      return Fn.upperGamma(k / two, x / two) / Fn.gamma(k / two);
    }(),
    DistributionKind.logNormal => () {
      final mu = _p(d, 0);
      final sigma = _p(d, 1);
      return half * Fn.erfc((Fn.ln(x) - mu) / (sigma * _sqrt(two)));
    }(),
    DistributionKind.weibull => _exp(-_pow(x / _p(d, 1), _p(d, 0))),
    DistributionKind.logistic => one / (one + _exp((x - _p(d, 0)) / _p(d, 1))),
    DistributionKind.pareto => _pow(_p(d, 1) / x, _p(d, 0)),
    DistributionKind.degenerate => Piecewise([
      (relation: Relational(RelationalOp.lessThan, x, _p(d, 0)), expr: one),
    ], otherwise: IntegerNumber.zero),
    DistributionKind.geometric => _pow(one - _p(d, 0), x + one),
    _ => () {
      final cdf = _symbolicCdf(d, x);
      return cdf == null ? null : one - cdf;
    }(),
  };
}

Expr? _symbolicQuantile(DistributionValue d, Expr p) {
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  const half = FractionNumber.half;
  return switch (d.distribution) {
    DistributionKind.uniform => _p(d, 0) + p * (_p(d, 1) - _p(d, 0)),
    DistributionKind.exponential => -Fn.ln(one - p) / _p(d, 0),
    DistributionKind.weibull =>
      _p(d, 1) * _pow(-Fn.ln(one - p), one / _p(d, 0)),
    DistributionKind.cauchy =>
      _p(d, 0) + _p(d, 1) * Fn.tan(Constant.pi * (p - half)),
    DistributionKind.laplace => () {
      final mu = _p(d, 0);
      final b = _p(d, 1);
      return Piecewise([
        (
          relation: Relational(RelationalOp.lessThan, p, half),
          expr: mu + b * Fn.ln(two * p),
        ),
      ], otherwise: mu - b * Fn.ln(two * (one - p)));
    }(),
    DistributionKind.logistic => _p(d, 0) + _p(d, 1) * Fn.ln(p / (one - p)),
    DistributionKind.pareto => _p(d, 1) * _pow(one - p, -one / _p(d, 0)),
    DistributionKind.degenerate => _p(d, 0),
    _ => null,
  };
}

CalcValue? _symbolicMean(DistributionValue d) {
  final zero = IntegerNumber.zero;
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  const half = FractionNumber.half;

  Expr? scalar() => switch (d.distribution) {
    DistributionKind.normal => _p(d, 0),
    DistributionKind.uniform => (_p(d, 0) + _p(d, 1)) / two,
    DistributionKind.exponential => one / _p(d, 0),
    DistributionKind.gamma => _p(d, 0) * _p(d, 1),
    DistributionKind.inverseGamma => () {
      final a = _p(d, 0);
      final av = exprToDouble(a);
      if (av != null && av <= 1.0) return Constant.undefined;
      return _p(d, 1) / (a - one);
    }(),
    DistributionKind.beta => _p(d, 0) / (_p(d, 0) + _p(d, 1)),
    DistributionKind.chiSquared => _p(d, 0),
    DistributionKind.student => () {
      final nu = exprToDouble(_p(d, 0));
      if (nu != null && nu <= 1.0) return Constant.undefined;
      return zero;
    }(),
    DistributionKind.f => () {
      final d2 = _p(d, 1);
      final d2v = exprToDouble(d2);
      if (d2v != null && d2v <= 2.0) return Constant.undefined;
      return d2 / (d2 - two);
    }(),
    DistributionKind.logNormal => _exp(_p(d, 0) + half * _pow(_p(d, 1), two)),
    DistributionKind.weibull => _p(d, 1) * Fn.gamma(one + one / _p(d, 0)),
    DistributionKind.cauchy => Constant.undefined,
    DistributionKind.laplace => _p(d, 0),
    DistributionKind.logistic => _p(d, 0),
    DistributionKind.pareto => () {
      final a = _p(d, 0);
      final av = exprToDouble(a);
      if (av != null && av <= 1.0) return Constant.infinity;
      return a * _p(d, 1) / (a - one);
    }(),
    DistributionKind.degenerate => _p(d, 0),
    DistributionKind.bernoulli => _p(d, 0),
    DistributionKind.binomial => _p(d, 0) * _p(d, 1),
    DistributionKind.poisson => _p(d, 0),
    DistributionKind.geometric => (one - _p(d, 0)) / _p(d, 0),
    DistributionKind.negativeBinomial => _p(d, 1) * _p(d, 0) / (one - _p(d, 1)),
    DistributionKind.hypergeometric => _p(d, 2) * _p(d, 1) / _p(d, 0),
    DistributionKind.discreteUniform => (_p(d, 0) + _p(d, 1)) / two,
    DistributionKind.rademacher => zero,
    _ => null,
  };

  if (d.distribution == DistributionKind.multivariateNormal) {
    return d.params[0];
  }
  if (d.distribution == DistributionKind.multivariateStudent) {
    final nu = exprToDouble(_p(d, 2));
    if (nu != null && nu <= 1.0) return null;
    return d.params[0];
  }
  if (d.distribution == DistributionKind.dirichlet) {
    final alpha = (d.params[0] as VectorValue).vector;
    var sum = zero as Expr;
    for (var i = 0; i < alpha.length; i++) {
      sum = sum + alpha.getUnchecked(i);
    }
    return VectorValue(
      Vector<Expr>.generate(
        alpha.length,
        (i) => alpha.getUnchecked(i) / sum,
        type: exprDataType,
      ),
    );
  }
  if (d.distribution == DistributionKind.multinomial) {
    final trials = _p(d, 0);
    final probs = (d.params[1] as VectorValue).vector;
    return VectorValue(
      Vector<Expr>.generate(
        probs.length,
        (i) => trials * probs.getUnchecked(i),
        type: exprDataType,
      ),
    );
  }
  if (d.distribution == DistributionKind.wishart) {
    final scale = (d.params[0] as MatrixValue).matrix;
    final dof = _p(d, 1);
    return MatrixValue(
      Matrix<Expr>.generate(
        scale.rowCount,
        scale.columnCount,
        (r, c) => dof * scale.getUnchecked(r, c),
        type: exprDataType,
      ),
    );
  }

  final s = scalar();
  return s == null ? null : ExprValue(s);
}

Expr? _symbolicMedian(DistributionValue d) {
  final zero = IntegerNumber.zero;
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  return switch (d.distribution) {
    DistributionKind.normal => _p(d, 0),
    DistributionKind.uniform => (_p(d, 0) + _p(d, 1)) / two,
    DistributionKind.exponential => Fn.ln(two) / _p(d, 0),
    DistributionKind.student => zero,
    DistributionKind.logNormal => _exp(_p(d, 0)),
    DistributionKind.weibull => _p(d, 1) * _pow(Fn.ln(two), one / _p(d, 0)),
    DistributionKind.cauchy => _p(d, 0),
    DistributionKind.laplace => _p(d, 0),
    DistributionKind.logistic => _p(d, 0),
    DistributionKind.pareto => _p(d, 1) * _pow(two, one / _p(d, 0)),
    DistributionKind.degenerate => _p(d, 0),
    DistributionKind.rademacher => zero,
    _ => null,
  };
}

Expr? _symbolicMode(DistributionValue d) {
  final zero = IntegerNumber.zero;
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  return switch (d.distribution) {
    DistributionKind.normal => _p(d, 0),
    DistributionKind.uniform => Constant.undefined,
    DistributionKind.exponential => zero,
    DistributionKind.gamma => () {
      final a = _p(d, 0);
      final av = exprToDouble(a);
      if (av != null && av <= 1.0) return zero;
      return (a - one) * _p(d, 1);
    }(),
    DistributionKind.inverseGamma => _p(d, 1) / (_p(d, 0) + one),
    DistributionKind.beta => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      final av = exprToDouble(a);
      final bv = exprToDouble(b);
      if ((av != null && av <= 1.0) || (bv != null && bv <= 1.0)) return null;
      return (a - one) / (a + b - two);
    }(),
    DistributionKind.chiSquared => () {
      final k = _p(d, 0);
      final kv = exprToDouble(k);
      if (kv != null && kv < 2.0) return zero;
      return k - two;
    }(),
    DistributionKind.student => zero,
    DistributionKind.logNormal => _exp(_p(d, 0) - _pow(_p(d, 1), two)),
    DistributionKind.cauchy => _p(d, 0),
    DistributionKind.laplace => _p(d, 0),
    DistributionKind.logistic => _p(d, 0),
    DistributionKind.pareto => _p(d, 1),
    DistributionKind.degenerate => _p(d, 0),
    DistributionKind.geometric => zero,
    DistributionKind.rademacher => Constant.undefined,
    _ => null,
  };
}

Expr? _symbolicVariance(DistributionValue d) {
  final zero = IntegerNumber.zero;
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  return switch (d.distribution) {
    DistributionKind.normal => _pow(_p(d, 1), two),
    DistributionKind.uniform =>
      _pow(_p(d, 1) - _p(d, 0), two) / IntegerNumber.of(12),
    DistributionKind.exponential => one / _pow(_p(d, 0), two),
    DistributionKind.gamma => _p(d, 0) * _pow(_p(d, 1), two),
    DistributionKind.inverseGamma => () {
      final a = _p(d, 0);
      final av = exprToDouble(a);
      if (av != null && av <= 2.0) return Constant.undefined;
      return _pow(_p(d, 1), two) / (_pow(a - one, two) * (a - two));
    }(),
    DistributionKind.beta => () {
      final a = _p(d, 0);
      final b = _p(d, 1);
      final ab = a + b;
      return (a * b) / (_pow(ab, two) * (ab + one));
    }(),
    DistributionKind.chiSquared => two * _p(d, 0),
    DistributionKind.student => () {
      final nu = _p(d, 0);
      final nuv = exprToDouble(nu);
      if (nuv != null) {
        if (nuv <= 1.0) return Constant.undefined;
        if (nuv <= 2.0) return Constant.infinity;
      }
      return nu / (nu - two);
    }(),
    DistributionKind.logNormal => () {
      final mu = _p(d, 0);
      final s2 = _pow(_p(d, 1), two);
      return (_exp(s2) - one) * _exp(two * mu + s2);
    }(),
    DistributionKind.cauchy => Constant.undefined,
    DistributionKind.laplace => two * _pow(_p(d, 1), two),
    DistributionKind.logistic =>
      _pow(Constant.pi, two) * _pow(_p(d, 1), two) / IntegerNumber.of(3),
    DistributionKind.pareto => () {
      final a = _p(d, 0);
      final av = exprToDouble(a);
      if (av != null) {
        if (av <= 1.0) return Constant.undefined;
        if (av <= 2.0) return Constant.infinity;
      }
      return a * _pow(_p(d, 1), two) / (_pow(a - one, two) * (a - two));
    }(),
    DistributionKind.degenerate => zero,
    DistributionKind.bernoulli => _p(d, 0) * (one - _p(d, 0)),
    DistributionKind.binomial => _p(d, 0) * _p(d, 1) * (one - _p(d, 1)),
    DistributionKind.poisson => _p(d, 0),
    DistributionKind.geometric => (one - _p(d, 0)) / _pow(_p(d, 0), two),
    DistributionKind.negativeBinomial =>
      _p(d, 1) * _p(d, 0) / _pow(one - _p(d, 1), two),
    DistributionKind.hypergeometric => () {
      final pop = _p(d, 0);
      final popVal = exprToDouble(pop);
      if (popVal != null && popVal <= 1.0) return zero;
      final succ = _p(d, 1);
      final draws = _p(d, 2);
      return draws *
          (succ / pop) *
          (one - succ / pop) *
          ((pop - draws) / (pop - one));
    }(),
    DistributionKind.discreteUniform => () {
      final n = _p(d, 1) - _p(d, 0) + one;
      return (_pow(n, two) - one) / IntegerNumber.of(12);
    }(),
    DistributionKind.rademacher => one,
    _ => null,
  };
}

Expr? _symbolicSkewness(DistributionValue d) {
  final zero = IntegerNumber.zero;
  final one = IntegerNumber.one;
  final two = IntegerNumber.two;
  return switch (d.distribution) {
    DistributionKind.normal => zero,
    DistributionKind.uniform => zero,
    DistributionKind.exponential => two,
    DistributionKind.gamma => two / _sqrt(_p(d, 0)),
    DistributionKind.chiSquared => _sqrt(IntegerNumber.of(8) / _p(d, 0)),
    DistributionKind.student => () {
      final nuv = exprToDouble(_p(d, 0));
      if (nuv != null && nuv <= 3.0) return Constant.undefined;
      return zero;
    }(),
    DistributionKind.cauchy => Constant.undefined,
    DistributionKind.laplace => zero,
    DistributionKind.logistic => zero,
    DistributionKind.degenerate => Constant.undefined,
    DistributionKind.poisson => one / _sqrt(_p(d, 0)),
    DistributionKind.geometric => () {
      final p = _p(d, 0);
      final pv = exprToDouble(p);
      if (pv != null && pv >= 1.0) return Constant.undefined;
      return (two - p) / _sqrt(one - p);
    }(),
    DistributionKind.discreteUniform => zero,
    DistributionKind.rademacher => zero,
    _ => null,
  };
}

Expr? _symbolicKurtosis(DistributionValue d) {
  final zero = IntegerNumber.zero;
  final one = IntegerNumber.one;
  return switch (d.distribution) {
    DistributionKind.normal => zero,
    DistributionKind.uniform => IntegerNumber.of(-6) / IntegerNumber.of(5),
    DistributionKind.exponential => IntegerNumber.of(6),
    DistributionKind.gamma => IntegerNumber.of(6) / _p(d, 0),
    DistributionKind.chiSquared => IntegerNumber.of(12) / _p(d, 0),
    DistributionKind.student => () {
      final nu = _p(d, 0);
      final nuv = exprToDouble(nu);
      if (nuv != null) {
        if (nuv <= 2.0) return Constant.undefined;
        if (nuv <= 4.0) return Constant.infinity;
      }
      return IntegerNumber.of(6) / (nu - IntegerNumber.of(4));
    }(),
    DistributionKind.cauchy => Constant.undefined,
    DistributionKind.laplace => IntegerNumber.of(3),
    DistributionKind.logistic => IntegerNumber.of(6) / IntegerNumber.of(5),
    DistributionKind.degenerate => Constant.undefined,
    DistributionKind.poisson => one / _p(d, 0),
    DistributionKind.rademacher => IntegerNumber.of(-2),
    _ => null,
  };
}

// -----------------------------------------------------------------------------
// Numeric evaluation & plotting support helpers
// -----------------------------------------------------------------------------

double _requireRealDouble(
  Expr expr,
  String context, {
  bool allowInfinite = false,
}) =>
    exprToDouble(expr, allowInfinite: allowInfinite) ??
    (throw ArgumentBindingException(
      '$context expects a real number (got $expr)',
    ));

bool _isInsideSupport(Distribution<num> d, double x) {
  if (!x.isFinite) return false;
  if (d is RademacherDistribution) {
    return x == -1.0 || x == 1.0;
  }
  if (d is DiscreteDistribution) {
    if (x != x.truncateToDouble()) return false;
    final k = x.toInt();
    return k >= d.lowerBound && k <= d.upperBound;
  }
  final lo = d.lowerBound.toDouble();
  final hi = d.upperBound.toDouble();
  if (d.isLowerBoundOpen ? x <= lo : x < lo) return false;
  if (d.isUpperBoundOpen ? x >= hi : x > hi) return false;
  return true;
}

/// Whether the closed-form interior symbolic formula can be safely evaluated
/// at concrete point [x] without hitting removable boundary singularities
/// (`0/0`, `0^(-k)`, `ln(0)`, `1/0`).
bool _canEvalSymbolicAt(Distribution<num> d, double x) {
  if (!_isInsideSupport(d, x)) return false;
  if (d is ContinuousDistribution) {
    final lo = d.lowerBound.toDouble();
    final hi = d.upperBound.toDouble();
    if (x == lo || x == hi) {
      return d is UniformDistribution ||
          d is ExponentialDistribution ||
          d is ParetoDistribution;
    }
  }
  return true;
}

double _evalUnivariateProb(Distribution<num> d, double x) {
  if (d is ContinuousDistribution) return d.probability(x);
  if (d is DiscreteDistribution) {
    if (!x.isFinite || x != x.truncateToDouble()) return 0.0;
    return d.probability(x.toInt());
  }
  return double.nan;
}

double _evalUnivariateLogProb(Distribution<num> d, double x) {
  if (d is ContinuousDistribution) return d.logProbability(x);
  if (d is DiscreteDistribution) {
    if (!x.isFinite || x != x.truncateToDouble()) {
      return double.negativeInfinity;
    }
    return d.logProbability(x.toInt());
  }
  return double.nan;
}

double _evalUnivariateCdf(Distribution<num> d, double x) {
  if (d is ContinuousDistribution) return d.cumulativeProbability(x);
  if (d is DiscreteDistribution) {
    if (x.isNaN) return double.nan;
    if (x == double.negativeInfinity) return 0.0;
    if (x == double.infinity) return 1.0;
    return d.cumulativeProbability(x.floor());
  }
  return double.nan;
}

double _evalUnivariateSurvival(Distribution<num> d, double x) {
  if (d is ContinuousDistribution) return d.survival(x);
  if (d is DiscreteDistribution) {
    if (x.isNaN) return double.nan;
    if (x == double.negativeInfinity) return 1.0;
    if (x == double.infinity) return 0.0;
    return d.survival(x.floor());
  }
  return double.nan;
}

Expr _guardContinuousSupport(DistributionValue d, Expr pdfExpr, Expr xVar) {
  final branches = <PiecewiseBranch>[];
  switch (d.distribution) {
    case DistributionKind.uniform:
      branches
        ..add((
          relation: Relational(RelationalOp.lessThan, xVar, _p(d, 0)),
          expr: IntegerNumber.zero,
        ))
        ..add((
          relation: Relational(RelationalOp.greaterThan, xVar, _p(d, 1)),
          expr: IntegerNumber.zero,
        ));
    case DistributionKind.beta:
      branches
        ..add((
          relation: Relational(
            RelationalOp.lessEqual,
            xVar,
            IntegerNumber.zero,
          ),
          expr: IntegerNumber.zero,
        ))
        ..add((
          relation: Relational(
            RelationalOp.greaterEqual,
            xVar,
            IntegerNumber.one,
          ),
          expr: IntegerNumber.zero,
        ));
    case DistributionKind.exponential ||
        DistributionKind.gamma ||
        DistributionKind.inverseGamma ||
        DistributionKind.chiSquared ||
        DistributionKind.f ||
        DistributionKind.logNormal ||
        DistributionKind.weibull:
      branches.add((
        relation: Relational(RelationalOp.lessEqual, xVar, IntegerNumber.zero),
        expr: IntegerNumber.zero,
      ));
    case DistributionKind.pareto:
      branches.add((
        relation: Relational(RelationalOp.lessThan, xVar, _p(d, 1)),
        expr: IntegerNumber.zero,
      ));
    default:
      return pdfExpr;
  }
  return Piecewise(branches, otherwise: pdfExpr);
}

({double start, double end}) _defaultPlotBounds(Distribution<num> d) {
  if (d is UniformDistribution) {
    final pad = 0.2 * (d.max - d.min);
    return (start: d.min - pad, end: d.max + pad);
  }
  if (d is BetaDistribution) {
    return (start: 0.0, end: 1.0);
  }
  if (d is DegenerateDistribution) {
    return (start: d.k - 2.0, end: d.k + 2.0);
  }
  if (d is CauchyDistribution) {
    return (start: d.location - 6.0 * d.scale, end: d.location + 6.0 * d.scale);
  }
  if (d is ParetoDistribution) {
    final hi = d.inverseCumulativeProbability(0.98);
    final clampedHi = hi.isFinite
        ? math.min(hi, d.scale * 20.0)
        : d.scale * 10.0;
    return (start: math.max(0.0, d.scale * 0.5), end: clampedHi);
  }
  if (d is DiscreteDistribution) {
    final lo = d.lowerBound > -1000000
        ? d.lowerBound.toDouble()
        : d.inverseCumulativeProbability(0.001).toDouble();
    final hi = d.upperBound < 1000000
        ? d.upperBound.toDouble()
        : d.inverseCumulativeProbability(0.999).toDouble();
    return (start: lo, end: math.max(lo + 1.0, hi));
  }

  var qLo = d.inverseCumulativeProbability(0.002).toDouble();
  var qHi = d.inverseCumulativeProbability(0.998).toDouble();
  if (qLo.isFinite && qHi.isFinite && qHi > qLo) {
    // Clamp extreme heavy-tailed quantiles (e.g. Student-t(0.5), F(1, 1),
    // InverseGamma(0.1, 2)) against median ± 8·IQR so the bulk of the density
    // remains legible instead of collapsing to a 1-pixel spike.
    final q25 = d.inverseCumulativeProbability(0.25).toDouble();
    final q50 = d.inverseCumulativeProbability(0.5).toDouble();
    final q75 = d.inverseCumulativeProbability(0.75).toDouble();
    if (q25.isFinite && q50.isFinite && q75.isFinite && q75 > q25) {
      final iqr = q75 - q25;
      final maxTail = 8.0 * iqr;
      if (q50 - qLo > maxTail) qLo = q50 - maxTail;
      if (qHi - q50 > maxTail) qHi = q50 + maxTail;
    }
    final pad = 0.05 * (qHi - qLo);
    final lo = d.lowerBound.toDouble().isFinite
        ? math.max(d.lowerBound.toDouble(), qLo - pad)
        : qLo - pad;
    final hi = d.upperBound.toDouble().isFinite
        ? math.min(d.upperBound.toDouble(), qHi + pad)
        : qHi + pad;
    return (start: lo, end: hi);
  }
  return (start: -5.0, end: 5.0);
}

Expr _doubleToExpr(double v) {
  if (v.isNaN) return Constant.undefined;
  if (v == double.infinity) return Constant.infinity;
  if (v == double.negativeInfinity) return -Constant.infinity;
  return RealNumber.fromDouble(v);
}

Matrix<Expr> _doubleMatrixToExpr(Matrix<double> m) => Matrix<Expr>.generate(
  m.rowCount,
  m.columnCount,
  (r, c) => _doubleToExpr(m.getUnchecked(r, c)),
  type: exprDataType,
);

Matrix<double> _exprMatrixToDouble(Matrix<Expr> m, String name) =>
    Matrix<double>.generate(m.rowCount, m.columnCount, (r, c) {
      final e = m.getUnchecked(r, c);
      return exprToDouble(e) ??
          (throw ArgumentBindingException(
            '$name entries must be real numbers (got $e)',
          ));
    }, type: DataType.float64);

CalcValue _simplifyCalcValue(CalcValue value, EvaluatorContext ctx) =>
    switch (value) {
      ExprValue(:final expr) => ExprValue(
        expr.simplify(assumptions: ctx.assumptions),
      ),
      VectorValue(:final vector) => VectorValue(
        Vector<Expr>.generate(
          vector.length,
          (i) => vector.getUnchecked(i).simplify(assumptions: ctx.assumptions),
          type: exprDataType,
        ),
      ),
      MatrixValue(:final matrix) => MatrixValue(
        Matrix<Expr>.generate(
          matrix.rowCount,
          matrix.columnCount,
          (r, c) =>
              matrix.getUnchecked(r, c).simplify(assumptions: ctx.assumptions),
          type: exprDataType,
        ),
      ),
      _ => value,
    };
