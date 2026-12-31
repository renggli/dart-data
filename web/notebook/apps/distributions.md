---
title: Probability Distributions Explorer
mode: app
width: wide
sidebar: catalog
catalog:
  - title: Normal (Gaussian)
    group: Continuous
    formula: "N(μ, σ²)"
    description: Symmetric bell curve governed by mean and standard deviation
    controls: { fam: normal, p1: null, p2: null, p3: null, p4: null }
  - title: Beta
    group: Continuous
    formula: "Beta(α, β)"
    description: Bounded on [0, 1]; conjugate prior for binomial probabilities
    controls: { fam: beta, p1: null, p2: null, p3: null, p4: null }
  - title: Gamma
    group: Continuous
    formula: "Gamma(k, θ)"
    description: Two-parameter waiting-time family generalizing Exponential
    controls: { fam: gamma, p1: null, p2: null, p3: null, p4: null }
  - title: Exponential
    group: Continuous
    formula: "Exp(λ)"
    description: Memoryless waiting time between Poisson events
    controls: { fam: exponential, p1: null, p2: null, p3: null, p4: null }
  - title: Chi-Squared (χ²)
    group: Continuous
    formula: "χ²(k)"
    description: Sum of squares of k standard normal variables
    controls: { fam: chi_squared, p1: null, p2: null, p3: null, p4: null }
  - title: Student-t
    group: Continuous
    formula: "t(ν)"
    description: Heavy-tailed bell curve for small-sample mean inference
    controls: { fam: student_t, p1: null, p2: null, p3: null, p4: null }
  - title: F (Fisher-Snedecor)
    group: Continuous
    formula: "F(d₁, d₂)"
    description: Ratio of scaled chi-squared variables used in ANOVA
    controls: { fam: f, p1: null, p2: null, p3: null, p4: null }
  - title: Log-Normal
    group: Continuous
    formula: "LogNormal(μ, σ)"
    description: Positive right-skewed variable whose logarithm is normal
    controls: { fam: log_normal, p1: null, p2: null, p3: null, p4: null }
  - title: Weibull
    group: Continuous
    formula: "Weibull(k, λ)"
    description: Flexible reliability and time-to-failure distribution
    controls: { fam: weibull, p1: null, p2: null, p3: null, p4: null }
  - title: Inverse Gamma
    group: Continuous
    formula: "InvGamma(α, β)"
    description: Conjugate prior for unknown normal variance
    controls: { fam: inverse_gamma, p1: null, p2: null, p3: null, p4: null }
  - title: Cauchy (Lorentz)
    group: Continuous
    formula: "Cauchy(x₀, γ)"
    description: Heavy-tailed distribution with undefined mean and variance
    controls: { fam: cauchy, p1: null, p2: null, p3: null, p4: null }
  - title: Laplace
    group: Continuous
    formula: "Laplace(μ, b)"
    description: Sharp double-exponential peak around location μ
    controls: { fam: laplace, p1: null, p2: null, p3: null, p4: null }
  - title: Logistic
    group: Continuous
    formula: "Logistic(μ, s)"
    description: Symmetric S-curve CDF with heavier tails than Normal
    controls: { fam: logistic, p1: null, p2: null, p3: null, p4: null }
  - title: Pareto (80/20)
    group: Continuous
    formula: "Pareto(α, x₀)"
    description: Power-law tail modeling heavy wealth and size concentration
    controls: { fam: pareto, p1: null, p2: null, p3: null, p4: null }
  - title: Uniform (Continuous)
    group: Continuous
    formula: "U(a, b)"
    description: Constant density across the closed interval [a, b]
    controls: { fam: uniform_continuous, p1: null, p2: null, p3: null, p4: null }
  - title: Degenerate
    group: Continuous
    formula: "δ(k)"
    description: Deterministic point mass concentrated at k
    controls: { fam: degenerate, p1: null, p2: null, p3: null, p4: null }
  - title: Binomial
    group: Discrete
    formula: "Bin(n, p)"
    description: Successes in n independent Bernoulli trials
    controls: { fam: binomial, p1: null, p2: null, p3: null, p4: null }
  - title: Poisson
    group: Discrete
    formula: "Pois(λ)"
    description: Independent event counts in a fixed interval at rate λ
    controls: { fam: poisson, p1: null, p2: null, p3: null, p4: null }
  - title: Bernoulli
    group: Discrete
    formula: "Bern(p)"
    description: Single binary trial with success probability p
    controls: { fam: bernoulli, p1: null, p2: null, p3: null, p4: null }
  - title: Geometric
    group: Discrete
    formula: "Geom(p)"
    description: Number of failures before the first success
    controls: { fam: geometric, p1: null, p2: null, p3: null, p4: null }
  - title: Negative Binomial
    group: Discrete
    formula: "NB(r, p)"
    description: Overdispersed count of successes before r failures
    controls: { fam: negative_binomial, p1: null, p2: null, p3: null, p4: null }
  - title: Hypergeometric
    group: Discrete
    formula: "Hypergeom(N, K, n)"
    description: Successes in n draws without replacement from N items
    controls: { fam: hypergeometric, p1: null, p2: null, p3: null, p4: null }
  - title: Uniform (Discrete)
    group: Discrete
    formula: "U{a, …, b}"
    description: Equally probable integers from a through b
    controls: { fam: uniform_discrete, p1: null, p2: null, p3: null, p4: null }
  - title: Categorical
    group: Discrete
    formula: "Cat(p₀, p₁, p₂, p₃)"
    description: Four discrete categories with normalized weights
    controls: { fam: categorical, p1: null, p2: null, p3: null, p4: null }
  - title: Rademacher
    group: Discrete
    formula: "Rad(±1)"
    description: Equal probability 1/2 on −1 and +1
    controls: { fam: rademacher, p1: null, p2: null, p3: null, p4: null }
  - title: Multivariate Normal (2D)
    group: Multivariate
    formula: "N₂(μ, Σ)"
    description: Bivariate Gaussian with scales σ₁, σ₂ and correlation ρ
    controls: { fam: multivariate_normal, p1: null, p2: null, p3: null, p4: null }
  - title: Multivariate Student-t (2D)
    group: Multivariate
    formula: "t₂(μ, Σ, ν)"
    description: Heavy-tailed elliptical bivariate distribution with ν DOF
    controls: { fam: multivariate_student, p1: null, p2: null, p3: null, p4: null }
  - title: Dirichlet (3D Simplex)
    group: Multivariate
    formula: "Dir(α₁, α₂, α₃)"
    description: Continuous density over the 2-simplex x₁ + x₂ + x₃ = 1
    controls: { fam: dirichlet, p1: null, p2: null, p3: null, p4: null }
  - title: Multinomial (3-Category)
    group: Multivariate
    formula: "Mult(n, p₁, p₂, p₃)"
    description: Joint category counts over the 2-simplex with n trials
    controls: { fam: multinomial, p1: null, p2: null, p3: null, p4: null }
  - title: Wishart (2×2 SPD)
    group: Multivariate
    formula: "W₂(V, ν)"
    description: Matrix-variate prior over 2×2 SPD matrices sliced on (x₁₁, x₂₂)
    controls: { fam: wishart, p1: null, p2: null, p3: null, p4: null }
---

# Probability Distributions Explorer

Explore all **30** probability distributions — 16 continuous, 9 discrete, and 5 multivariate (including 2-simplex and 2×2 Wishart) — with per-family dynamic parameters, multi-layer interactive plots, quantile & Mahalanobis calculators, MLE fitting, and side-by-side comparison. Pick any family from the **Catalog** sidebar or selector below.

```math hide pin
fam := select(
  [
    'normal', 'beta', 'gamma', 'exponential', 'chi_squared', 'student_t', 'f',
    'log_normal', 'weibull', 'inverse_gamma', 'cauchy', 'laplace', 'logistic',
    'pareto', 'uniform_continuous', 'degenerate',
    'binomial', 'poisson', 'bernoulli', 'geometric', 'negative_binomial',
    'hypergeometric', 'uniform_discrete', 'categorical', 'rademacher',
    'multivariate_normal', 'multivariate_student', 'dirichlet', 'multinomial', 'wishart'
  ],
  labels: [
    'Normal (Gaussian)', 'Beta', 'Gamma', 'Exponential', 'Chi-Squared (χ²)',
    'Student-t', 'F (Fisher-Snedecor)', 'Log-Normal', 'Weibull', 'Inverse Gamma',
    'Cauchy (Lorentz)', 'Laplace', 'Logistic', 'Pareto (80/20)',
    'Uniform (Continuous)', 'Degenerate',
    'Binomial', 'Poisson', 'Bernoulli', 'Geometric', 'Negative Binomial',
    'Hypergeometric', 'Uniform (Discrete)', 'Categorical', 'Rademacher',
    'Multivariate Normal (2D)', 'Multivariate Student-t (2D)',
    'Dirichlet (3D Simplex)', 'Multinomial (3-Category)', 'Wishart (2×2 SPD)'
  ],
  groups: [
    'Continuous', 'Continuous', 'Continuous', 'Continuous', 'Continuous',
    'Continuous', 'Continuous', 'Continuous', 'Continuous', 'Continuous',
    'Continuous', 'Continuous', 'Continuous', 'Continuous', 'Continuous', 'Continuous',
    'Discrete', 'Discrete', 'Discrete', 'Discrete', 'Discrete',
    'Discrete', 'Discrete', 'Discrete', 'Discrete',
    'Multivariate', 'Multivariate', 'Multivariate', 'Multivariate', 'Multivariate'
  ],
  default: 0,
  label: 'Distribution'
)
```

:::tabs

:::tab Explore

```math hide
p1 := match(
  fam,
  'normal', slider(-10..10, default: 0, step: 0.1, label: 'Mean (μ)'),
  'beta', slider(0.1..10, default: 2, step: 0.1, label: 'Shape (α)'),
  'gamma', slider(0.1..10, default: 2, step: 0.1, label: 'Shape (k)'),
  'exponential', slider(0.1..10, default: 1, step: 0.1, label: 'Rate (λ)'),
  'chi_squared', slider(0.5..30, default: 3, step: 0.5, label: 'Deg. of Freedom (k)'),
  'student_t', slider(0.5..30, default: 3, step: 0.5, label: 'Deg. of Freedom (ν)'),
  'f', slider(1..30, default: 5, step: 1, label: 'Numerator DOF (d₁)'),
  'log_normal', slider(-3..3, default: 0, step: 0.1, label: 'Log Mean (μ)'),
  'weibull', slider(0.1..10, default: 2, step: 0.1, label: 'Shape (k)'),
  'inverse_gamma', slider(0.1..10, default: 3, step: 0.1, label: 'Shape (α)'),
  'cauchy', slider(-10..10, default: 0, step: 0.1, label: 'Location (x₀)'),
  'laplace', slider(-10..10, default: 0, step: 0.1, label: 'Location (μ)'),
  'logistic', slider(-10..10, default: 0, step: 0.1, label: 'Location (μ)'),
  'pareto', slider(0.5..10, default: 3, step: 0.1, label: 'Shape (α)'),
  'uniform_continuous', slider(-10..10, default: -2, step: 0.1, label: 'Min (a)'),
  'degenerate', slider(-10..10, default: 0, step: 0.1, label: 'Location (k)'),
  'binomial', slider(1..50, default: 10, step: 1, label: 'Trials (n)'),
  'poisson', slider(0.2..30, default: 4, step: 0.2, label: 'Event Rate (λ)'),
  'bernoulli', slider(0.05..0.95, default: 0.5, step: 0.05, label: 'Success Prob. (p)'),
  'geometric', slider(0.05..0.95, default: 0.5, step: 0.05, label: 'Success Prob. (p)'),
  'negative_binomial', slider(0.5..20, default: 5, step: 0.5, label: 'Failures Limit (r)'),
  'hypergeometric', slider(10..100, default: 50, step: 1, label: 'Population (N)'),
  'uniform_discrete', slider(-20..20, default: 1, step: 1, label: 'Min (a)'),
  'categorical', slider(0.1..5, default: 1, step: 0.1, label: 'Weight k = 0'),
  'rademacher', 0,
  'multivariate_normal', slider(0.2..4, default: 1, step: 0.1, label: 'Std Dev (σ₁)'),
  'multivariate_student', slider(0.2..4, default: 1, step: 0.1, label: 'Scale (σ₁)'),
  'dirichlet', slider(0.5..10, default: 2, step: 0.1, label: 'Concentration (α₁)'),
  'multinomial', slider(2..30, default: 10, step: 1, label: 'Trials (n)'),
  'wishart', slider(0.2..4, default: 1, step: 0.1, label: 'Scale (V₁₁)'),
  0
);
p2 := match(
  fam,
  'normal', slider(0.1..10, default: 1, step: 0.1, label: 'Std Dev (σ)'),
  'beta', slider(0.1..10, default: 5, step: 0.1, label: 'Shape (β)'),
  'gamma', slider(0.1..10, default: 2, step: 0.1, label: 'Scale (θ)'),
  'f', slider(1..30, default: 5, step: 1, label: 'Denominator DOF (d₂)'),
  'log_normal', slider(0.1..2.5, default: 0.5, step: 0.1, label: 'Log Std Dev (σ)'),
  'weibull', slider(0.1..10, default: 1.5, step: 0.1, label: 'Scale (λ)'),
  'inverse_gamma', slider(0.1..10, default: 2, step: 0.1, label: 'Scale (β)'),
  'cauchy', slider(0.1..10, default: 1, step: 0.1, label: 'Scale (γ)'),
  'laplace', slider(0.1..10, default: 1, step: 0.1, label: 'Scale (b)'),
  'logistic', slider(0.1..10, default: 1, step: 0.1, label: 'Scale (s)'),
  'pareto', slider(0.5..5, default: 1, step: 0.1, label: 'Scale (x₀)'),
  'uniform_continuous', slider(-9..15, default: 2, step: 0.1, label: 'Max (b)'),
  'binomial', slider(0.05..0.95, default: 0.5, step: 0.05, label: 'Success Prob. (p)'),
  'negative_binomial', slider(0.05..0.95, default: 0.5, step: 0.05, label: 'Success Prob. (p)'),
  'hypergeometric', slider(1..100, default: 20, step: 1, label: 'Success States (K)'),
  'uniform_discrete', slider(-19..40, default: 6, step: 1, label: 'Max (b)'),
  'categorical', slider(0.1..5, default: 2, step: 0.1, label: 'Weight k = 1'),
  'multivariate_normal', slider(0.2..4, default: 1, step: 0.1, label: 'Std Dev (σ₂)'),
  'multivariate_student', slider(0.2..4, default: 1, step: 0.1, label: 'Scale (σ₂)'),
  'dirichlet', slider(0.5..10, default: 3, step: 0.1, label: 'Concentration (α₂)'),
  'multinomial', slider(0.05..0.85, default: 0.35, step: 0.05, label: 'Prob. (p₁)'),
  'wishart', slider(0.2..4, default: 1, step: 0.1, label: 'Scale (V₂₂)'),
  0
);
p3 := match(
  fam,
  'hypergeometric', slider(1..100, default: 10, step: 1, label: 'Draws (n)'),
  'categorical', slider(0.1..5, default: 3, step: 0.1, label: 'Weight k = 2'),
  'multivariate_normal', slider(-0.9..0.9, default: 0.5, step: 0.05, label: 'Correlation (ρ)'),
  'multivariate_student', slider(-0.9..0.9, default: 0.5, step: 0.05, label: 'Correlation (ρ)'),
  'dirichlet', slider(0.5..10, default: 5, step: 0.1, label: 'Concentration (α₃)'),
  'multinomial', slider(0.05..0.85, default: 0.35, step: 0.05, label: 'Prob. (p₂)'),
  'wishart', slider(-0.85..0.85, default: 0.3, step: 0.05, label: 'Correlation (ρ)'),
  0
);
p4 := match(
  fam,
  'categorical', slider(0.1..5, default: 1.5, step: 0.1, label: 'Weight k = 3'),
  'multivariate_normal', slider(-4..4, default: 0, step: 0.2, label: 'Mean (μ₁)'),
  'multivariate_student', slider(1..30, default: 5, step: 0.5, label: 'Deg. of Freedom (ν)'),
  'wishart', slider(3..20, default: 6, step: 0.5, label: 'Deg. of Freedom (ν)'),
  0
);
if(fam == 'rademacher', 'No parameters — symmetric on {-1, 1}', 0)
```

```math hide
pProb := slider(0.05..0.95, default: 0.5, step: 0.05, label: 'Quantile prob. p');
nSamples := slider(50..1000, default: 300, step: 50, label: 'Sample size n');
seed := button('Resample', initial: 42)
```

```math silent
isMulti := fam == 'multivariate_normal' or fam == 'multivariate_student' or fam == 'dirichlet' or fam == 'multinomial' or fam == 'wishart';
isDiscrete := fam == 'binomial' or fam == 'poisson' or fam == 'bernoulli' or fam == 'geometric' or fam == 'negative_binomial' or fam == 'hypergeometric' or fam == 'uniform_discrete' or fam == 'categorical' or fam == 'rademacher';
catSum := max(0.4, p1 + p2 + p3 + p4);
mSum := p2 + p3;
mScale := if(mSum > 0.95, 0.95 / mSum, 1);
mp1 := p2 * mScale;
mp2 := p3 * mScale;
mp3 := max(0.02, 1 - mp1 - mp2);
hypN := max(2, round(p1));
hypK := min(max(1, round(p2)), hypN);
hypDraws := min(max(1, round(p3)), hypN);
uHi := max(p1 + 0.5, p2);
duLo := round(p1);
duHi := max(duLo, round(p2));
cov12 := p3 * p1 * p2;
wish12 := p3 * sqrt(p1 * p2);
d := match(
  fam,
  'normal', NormalDistribution(p1, p2),
  'beta', BetaDistribution(p1, p2),
  'gamma', GammaDistribution(p1, p2),
  'exponential', ExponentialDistribution(p1),
  'chi_squared', ChiSquaredDistribution(p1),
  'student_t', StudentDistribution(p1),
  'f', FDistribution(p1, p2),
  'log_normal', LogNormalDistribution(p1, p2),
  'weibull', WeibullDistribution(p1, p2),
  'inverse_gamma', InverseGammaDistribution(p1, p2),
  'cauchy', CauchyDistribution(p1, p2),
  'laplace', LaplaceDistribution(p1, p2),
  'logistic', LogisticDistribution(p1, p2),
  'pareto', ParetoDistribution(p1, p2),
  'uniform_continuous', UniformDistribution(p1, uHi),
  'degenerate', DegenerateDistribution(p1),
  'binomial', BinomialDistribution(max(1, round(p1)), p2),
  'poisson', PoissonDistribution(p1),
  'bernoulli', BernoulliDistribution(p1),
  'geometric', GeometricDistribution(p1),
  'negative_binomial', NegativeBinomialDistribution(p1, p2),
  'hypergeometric', HypergeometricDistribution(hypN, hypK, hypDraws),
  'uniform_discrete', DiscreteUniformDistribution(duLo, duHi),
  'categorical', CategoricalDistribution([p1 / catSum, p2 / catSum, p3 / catSum, p4 / catSum]),
  'rademacher', RademacherDistribution(),
  'multivariate_normal', MultivariateNormalDistribution([p4, 0], [[p1^2, cov12], [cov12, p2^2]]),
  'multivariate_student', MultivariateStudentDistribution([0, 0], [[p1^2, cov12], [cov12, p2^2]], p4),
  'dirichlet', DirichletDistribution([p1, p2, p3]),
  'multinomial', MultinomialDistribution(max(2, round(p1)), [mp1, mp2, mp3]),
  'wishart', WishartDistribution([[p1, wish12], [wish12, p2]], p4),
  NormalDistribution(0, 1)
);
draws := sample(d, nSamples, seed: seed);
dSupport := support(d);
dMean := try(mean(d), '—');
dMedian := try(median(d), '—');
dMode := try(mode(d), '—');
dVar := try(if(isMulti, cov(d), variance(d)), '—');
dStd := try(std(d), '—');
dSkew := try(skewness(d), '—');
dKurt := try(kurtosis(d), '—');
symPdf := if(isMulti, try(pdf(d, [x, y]), 'Evaluated numerically on domain'), try(pdf(d, if(isDiscrete, k, x)), 'Numeric density'));
xQ := if(isMulti, '—', try(quantile(d, pProb), '—'));
xUpper := if(isMulti, '—', try(invsurvival(d, pProb), '—'));
cdfQ := if(isMulti, '—', try(cdf(d, xQ), '—'));
survQ := if(isMulti, '—', try(survival(d, xQ), '—'));
pdfQ := if(isMulti, '—', try(pdf(d, xQ), '—'));
logPdfQ := if(isMulti, '—', try(logpdf(d, xQ), '—'));
hazardQ := if(isMulti, '—', try(if(survQ > 0, pdfQ / survQ, '—'), '—'));
oddsQ := pProb / (1 - pProb);
mvProbe := match(
  fam,
  'multivariate_normal', [p4 + p1, p2],
  'multivariate_student', [p1, p2],
  'dirichlet', [0.3, 0.3, 0.4],
  'multinomial', [floor(max(2, round(p1)) / 3), floor(max(2, round(p1)) / 3), max(2, round(p1)) - 2 * floor(max(2, round(p1)) / 3)],
  'wishart', [[p1 * p4, wish12 * p4], [wish12 * p4, p2 * p4]],
  [0, 0]
);
mvPdf := if(isMulti, try(pdf(d, mvProbe), '—'), '—');
mvLogPdf := if(isMulti, try(logpdf(d, mvProbe), '—'), '—');
mvMahal := if(fam == 'multivariate_normal' or fam == 'multivariate_student', try(mahalanobis(d, mvProbe), '—'), '—');
empMean := try(mean(draws), '—');
empMedian := if(isMulti, '—', try(median(draws), '—'));
empStd := try(std(draws), '—');
empSkew := if(isMulti, '—', try(skewness(draws), '—'));
empKurt := if(isMulti, '—', try(kurtosis(draws), '—'));
empCov := if(isMulti and fam != 'wishart', try(cov(draws), '—'), '—')
```

```math hide
if(
  isMulti,
  heatmap(d, grid: 28, title: '2D Density Heatmap / Simplex Projection', height: 400),
  plot(
    [
      layer(draws, mode: 'histogram', density: true, bins: 24, label: 'Empirical Sample', color: '#94a3b8'),
      layer(d, label: if(isDiscrete, 'PMF', 'PDF'), fill: true, color: '#3b82f6'),
      layer(d, curve: 'cdf', label: 'CDF', axis: 'right', dashed: true, color: '#10b981'),
      layer(d, curve: 'survival', label: 'Survival', axis: 'right', dashed: true, visible: false, color: '#f59e0b'),
      vline(dMean, label: 'Mean', color: '#ef4444'),
      markers([[xQ, pdfQ]], label: 'Quantile Q(p)', color: '#8b5cf6')
    ],
    title: 'Distribution Profile (Click Legend to Toggle Layers)',
    ylabel: if(isDiscrete, 'Probability Mass', 'Density'),
    y2label: 'Cumulative / Survival',
    height: 410
  )
)
```

```math hide
if(
  isMulti,
  plot3d(d, grid: 28, title: '3D Joint Density Surface', height: 380),
  plot(
    [
      layer(d, curve: 'cdf', label: 'CDF F(x)', color: '#10b981', fill: true),
      layer(d, curve: 'survival', label: 'Survival S(x)', dashed: true, color: '#f59e0b'),
      vline(xQ, label: 'Q(p)', color: '#8b5cf6'),
      hline(pProb, label: 'p', color: '#64748b')
    ],
    title: 'Cumulative & Survival Functions',
    ylabel: 'Probability',
    height: 300
  )
)
```

:::grid 2

:::card Mathematical Properties

| Property | Value |
| --- | --- |
| Distribution | {{d}} |
| Support | {{dSupport}} |
| Mean | {{dMean}} |
| Median | {{dMedian}} |
| Mode | {{dMode}} |
| Variance / Covariance | {{dVar}} |
| Std Deviation | {{dStd}} |
| Skewness | {{dSkew}} |
| Excess Kurtosis | {{dKurt}} |

Symbolic / Analytic Form: {{symPdf}}

:::

:::card Quantile, Tail & Point Evaluator

| Quantity | Value |
| --- | --- |
| Quantile $Q(p)$ | {{xQ}} |
| Inverse Survival $S^{-1}(p)$ | {{xUpper}} |
| Cumulative $F(Q(p))$ | {{cdfQ}} |
| Survival $S(Q(p))$ | {{survQ}} |
| Density / Mass $f(Q(p))$ | {{pdfQ}} |
| Log-Density $\ln f(Q(p))$ | {{logPdfQ}} |
| Hazard Rate $h(Q(p))$ | {{hazardQ}} |
| Odds $p / (1 - p)$ | {{oddsQ}} |
| Multivariate Probe Density | {{mvPdf}} |
| Multivariate Log-Density | {{mvLogPdf}} |
| Mahalanobis Distance | {{mvMahal}} |

:::

:::

:::card Random Sampling & Empirical Summary

| Statistic | Theoretical | Empirical ($n$ = {{nSamples}}, seed {{seed}}) |
| --- | --- | --- |
| Mean | {{dMean}} | {{empMean}} |
| Median | {{dMedian}} | {{empMedian}} |
| Std Deviation | {{dStd}} | {{empStd}} |
| Skewness | {{dSkew}} | {{empSkew}} |
| Excess Kurtosis | {{dKurt}} | {{empKurt}} |
| Sample Covariance (Multivariate) | {{dVar}} | {{empCov}} |

:::

:::

:::tab Fit (MLE)

Generate or edit a sample and fit any supported probability family via Maximum Likelihood Estimation (MLE) or Method of Moments.

```math hide
fitFamily := select(
  ['NormalDistribution', 'GammaDistribution', 'ExponentialDistribution', 'WeibullDistribution', 'LogNormalDistribution', 'LaplaceDistribution', 'LogisticDistribution', 'BetaDistribution', 'PoissonDistribution'],
  labels: ['Normal', 'Gamma', 'Exponential', 'Weibull', 'Log-Normal', 'Laplace', 'Logistic', 'Beta', 'Poisson'],
  default: 0,
  label: 'Fit target family'
);
fitN := slider(50..600, default: 250, step: 50, label: 'Sample size');
fitSeed := button('New Sample', initial: 7)
```

```math silent
trueFitDist := match(
  fitFamily,
  'NormalDistribution', NormalDistribution(2.5, 1.2),
  'GammaDistribution', GammaDistribution(3, 1.5),
  'ExponentialDistribution', ExponentialDistribution(1.5),
  'WeibullDistribution', WeibullDistribution(2.2, 1.8),
  'LogNormalDistribution', LogNormalDistribution(0.4, 0.5),
  'LaplaceDistribution', LaplaceDistribution(1, 1.2),
  'LogisticDistribution', LogisticDistribution(0.5, 1.1),
  'BetaDistribution', BetaDistribution(2.5, 4),
  'PoissonDistribution', PoissonDistribution(5),
  NormalDistribution(0, 1)
);
fitSample := sample(trueFitDist, fitN, seed: fitSeed);
fitted := fit(fitFamily, fitSample)
```

```math hide
plot(
  [
    layer(fitSample, mode: 'histogram', density: true, bins: 22, label: 'Observed Sample', color: '#94a3b8'),
    layer(fitted, label: 'MLE Fit', fill: true, color: '#3b82f6'),
    layer(trueFitDist, label: 'True Generator', dashed: true, color: '#10b981')
  ],
  title: 'MLE Fit vs Observed Sample Density',
  ylabel: 'Density',
  height: 380
)
```

:::grid 2

:::card True vs Fitted Model

| Model | Distribution | Mean | Std Dev |
| --- | --- | --- | --- |
| True Generator | {{trueFitDist}} | {{mean(trueFitDist)}} | {{std(trueFitDist)}} |
| Fitted (MLE) | {{fitted}} | {{mean(fitted)}} | {{std(fitted)}} |
| Sample ($n$ = {{fitN}}) | Empirical | {{mean(fitSample)}} | {{std(fitSample)}} |

:::

:::card Fitted Tail & Quantiles

| Quantile | True | Fitted (MLE) |
| --- | --- | --- |
| 5th Percentile $Q(0.05)$ | {{quantile(trueFitDist, 0.05)}} | {{quantile(fitted, 0.05)}} |
| Median $Q(0.50)$ | {{quantile(trueFitDist, 0.5)}} | {{quantile(fitted, 0.5)}} |
| 95th Percentile $Q(0.95)$ | {{quantile(trueFitDist, 0.95)}} | {{quantile(fitted, 0.95)}} |

:::

:::

:::

:::tab Compare

Overlay two univariate distributions side-by-side to compare shape, tail decay, and cumulative probabilities.

```math hide
cmpA := select(
  ['normal', 'student', 'laplace', 'logistic', 'gamma', 'weibull', 'lognormal'],
  labels: ['Normal(μ, σ)', 'Student-t(ν)', 'Laplace(μ, b)', 'Logistic(μ, s)', 'Gamma(k, θ)', 'Weibull(k, λ)', 'Log-Normal(μ, σ)'],
  default: 0,
  label: 'Distribution A'
);
cmpB := select(
  ['student', 'laplace', 'logistic', 'normal', 'gamma', 'weibull', 'lognormal'],
  labels: ['Student-t(ν)', 'Laplace(μ, b)', 'Logistic(μ, s)', 'Normal(μ, σ)', 'Gamma(k, θ)', 'Weibull(k, λ)', 'Log-Normal(μ, σ)'],
  default: 0,
  label: 'Distribution B'
);
cmpP1 := slider(0.5..6, default: 2, step: 0.25, label: 'Parameter 1');
cmpP2 := slider(0.5..4, default: 1, step: 0.25, label: 'Parameter 2')
```

```math silent
distA := match(
  cmpA,
  'normal', NormalDistribution(0, cmpP2),
  'student', StudentDistribution(cmpP1),
  'laplace', LaplaceDistribution(0, cmpP2),
  'logistic', LogisticDistribution(0, cmpP2),
  'gamma', GammaDistribution(cmpP1, cmpP2),
  'weibull', WeibullDistribution(cmpP1, cmpP2),
  'lognormal', LogNormalDistribution(0, cmpP2),
  NormalDistribution(0, 1)
);
distB := match(
  cmpB,
  'student', StudentDistribution(cmpP1),
  'laplace', LaplaceDistribution(0, cmpP2),
  'logistic', LogisticDistribution(0, cmpP2),
  'normal', NormalDistribution(0, cmpP2),
  'gamma', GammaDistribution(cmpP1, cmpP2),
  'weibull', WeibullDistribution(cmpP1, cmpP2),
  'lognormal', LogNormalDistribution(0, cmpP2),
  StudentDistribution(3)
)
```

```math hide
plot(
  [
    layer(distA, label: 'A: PDF', fill: true, color: '#3b82f6'),
    layer(distB, label: 'B: PDF', fill: true, color: '#ef4444'),
    layer(distA, curve: 'cdf', label: 'A: CDF', axis: 'right', dashed: true, color: '#2563eb', visible: false),
    layer(distB, curve: 'cdf', label: 'B: CDF', axis: 'right', dashed: true, color: '#dc2626', visible: false)
  ],
  title: 'Side-by-Side Distribution Comparison',
  ylabel: 'Density',
  y2label: 'Cumulative',
  height: 390
)
```

:::card Moments Comparison

| Metric | Distribution A | Distribution B |
| --- | --- | --- |
| Family | {{distA}} | {{distB}} |
| Support | {{support(distA)}} | {{support(distB)}} |
| Mean | {{try(mean(distA), '—')}} | {{try(mean(distB), '—')}} |
| Median | {{try(median(distA), '—')}} | {{try(median(distB), '—')}} |
| Std Deviation | {{try(std(distA), '—')}} | {{try(std(distB), '—')}} |
| Skewness | {{try(skewness(distA), '—')}} | {{try(skewness(distB), '—')}} |
| Excess Kurtosis | {{try(kurtosis(distA), '—')}} | {{try(kurtosis(distB), '—')}} |
| 95th Percentile | {{try(quantile(distA, 0.95), '—')}} | {{try(quantile(distB, 0.95), '—')}} |

:::

:::

:::
