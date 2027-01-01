---
title: Probability Distributions Explorer
description: Interactive explorer for 30 continuous, discrete, and multivariate probability distributions with MLE fitting and comparison.
mode: presentation
width: wide
---

# Probability Distributions Explorer

Explore all **30** probability distributions — 16 continuous, 9 discrete, and 5 multivariate (including 2-simplex and 2×2 Wishart) — with per-family dynamic parameters, multi-layer interactive plots, quantile & Mahalanobis calculators, MLE fitting, and side-by-side comparison. Jump to [Explore](#explore), [Fit (MLE)](#fit-mle), or [Compare](#compare).

```math hide-code pin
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

## Explore

```math hide-code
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

```math hide-code
pProb := slider(0.05..0.95, default: 0.5, step: 0.05, label: 'Quantile prob. p');
nSamples := slider(100..10000, default: 1000, step: 100, label: 'Sample size n');
seed := slider(1..100, default: 42, step: 1, label: 'Random seed')
```

```math hide-code hide-output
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

```math hide-code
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

```math hide-code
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

### Mathematical Properties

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

### Quantile, Tail & Point Evaluator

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

### Random Sampling & Empirical Summary

| Statistic | Theoretical | Empirical ($n$ = {{nSamples}}, seed {{seed}}) |
| --- | --- | --- |
| Mean | {{dMean}} | {{empMean}} |
| Median | {{dMedian}} | {{empMedian}} |
| Std Deviation | {{dStd}} | {{empStd}} |
| Skewness | {{dSkew}} | {{empSkew}} |
| Excess Kurtosis | {{dKurt}} | {{empKurt}} |
| Sample Covariance (Multivariate) | {{dVar}} | {{empCov}} |

## Fit (MLE)

Generate or edit a sample and fit any supported probability family via Maximum Likelihood Estimation (MLE) or Method of Moments.

```math hide-code pin
fitFamily := select(
  ['NormalDistribution', 'GammaDistribution', 'ExponentialDistribution', 'WeibullDistribution', 'LogNormalDistribution', 'LaplaceDistribution', 'LogisticDistribution', 'BetaDistribution', 'PoissonDistribution'],
  labels: ['Normal', 'Gamma', 'Exponential', 'Weibull', 'Log-Normal', 'Laplace', 'Logistic', 'Beta', 'Poisson'],
  default: 0,
  label: 'Fit target family'
);
fitN := slider(100..10000, default: 1000, step: 100, label: 'Sample size');
fitSeed := slider(1..100, default: 7, step: 1, label: 'Random seed')
```

```math hide-code hide-output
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

```math hide-code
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

### True vs Fitted Model

| Model | Distribution | Mean | Std Dev |
| --- | --- | --- | --- |
| True Generator | {{trueFitDist}} | {{mean(trueFitDist)}} | {{std(trueFitDist)}} |
| Fitted (MLE) | {{fitted}} | {{mean(fitted)}} | {{std(fitted)}} |
| Sample ($n$ = {{fitN}}) | Empirical | {{mean(fitSample)}} | {{std(fitSample)}} |

### Fitted Tail & Quantiles

| Quantile | True | Fitted (MLE) |
| --- | --- | --- |
| 5th Percentile $Q(0.05)$ | {{quantile(trueFitDist, 0.05)}} | {{quantile(fitted, 0.05)}} |
| Median $Q(0.50)$ | {{quantile(trueFitDist, 0.5)}} | {{quantile(fitted, 0.5)}} |
| 95th Percentile $Q(0.95)$ | {{quantile(trueFitDist, 0.95)}} | {{quantile(fitted, 0.95)}} |

## Compare

Overlay two univariate distributions side-by-side to compare shape, tail decay, and cumulative probabilities.

```math hide-code pin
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

```math hide-code hide-output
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

```math hide-code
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

### Moments Comparison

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
