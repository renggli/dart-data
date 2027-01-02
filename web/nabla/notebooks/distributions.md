---
title: Probability Distributions Explorer
description: Interactive explorer for 30 continuous, discrete, and multivariate probability distributions with point/quantile evaluation, sampling, and fitting.
mode: presentation
width: wide
---

# Probability Distributions Explorer

Explore all **30** probability distributions — 16 continuous, 9 discrete, and 5 multivariate — with live parameters, interactive plots, analytic forms, point and quantile calculators, random sampling, and fitting.

Quick jump: [Distribution](#distribution) · [Properties](#properties-and-analytic-forms) · [Evaluator](#point-and-quantile-evaluator) · [Sampling & Fitting](#sampling-and-fitting)

```math hide-code pin
fam := select(
  [
    'NormalDistribution', 'BetaDistribution', 'GammaDistribution',
    'ExponentialDistribution', 'ChiSquaredDistribution', 'StudentDistribution',
    'FDistribution', 'LogNormalDistribution', 'WeibullDistribution',
    'InverseGammaDistribution', 'CauchyDistribution', 'LaplaceDistribution',
    'LogisticDistribution', 'ParetoDistribution', 'UniformDistribution',
    'DegenerateDistribution',
    'BinomialDistribution', 'PoissonDistribution', 'BernoulliDistribution',
    'GeometricDistribution', 'NegativeBinomialDistribution',
    'HypergeometricDistribution', 'DiscreteUniformDistribution',
    'CategoricalDistribution', 'RademacherDistribution',
    'MultivariateNormalDistribution', 'MultivariateStudentDistribution',
    'DirichletDistribution', 'MultinomialDistribution', 'WishartDistribution'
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
  initial: 0,
  label: 'Distribution'
)
```

```math hide-code hide-output
isMulti := fam == 'MultivariateNormalDistribution' or fam == 'MultivariateStudentDistribution' or fam == 'DirichletDistribution' or fam == 'MultinomialDistribution' or fam == 'WishartDistribution';
isDiscrete := fam == 'BinomialDistribution' or fam == 'PoissonDistribution' or fam == 'BernoulliDistribution' or fam == 'GeometricDistribution' or fam == 'NegativeBinomialDistribution' or fam == 'HypergeometricDistribution' or fam == 'DiscreteUniformDistribution' or fam == 'CategoricalDistribution' or fam == 'RademacherDistribution'
```

## Distribution

```math hide-code
p1 := match(
  fam,
  'NormalDistribution', slider(-10..10, initial: 0, step: 0.1, label: 'Mean (μ)'),
  'BetaDistribution', slider(0.1..10, initial: 2, step: 0.1, label: 'Shape (α)'),
  'GammaDistribution', slider(0.1..10, initial: 2, step: 0.1, label: 'Shape (k)'),
  'ExponentialDistribution', slider(0.1..10, initial: 1, step: 0.1, label: 'Rate (λ)'),
  'ChiSquaredDistribution', slider(0.5..30, initial: 3, step: 0.5, label: 'Degrees of freedom (k)'),
  'StudentDistribution', slider(0.5..30, initial: 3, step: 0.5, label: 'Degrees of freedom (ν)'),
  'FDistribution', slider(1..30, initial: 5, step: 1, label: 'Numerator df (d₁)'),
  'LogNormalDistribution', slider(-3..3, initial: 0, step: 0.1, label: 'Log mean (μ)'),
  'WeibullDistribution', slider(0.1..10, initial: 2, step: 0.1, label: 'Shape (k)'),
  'InverseGammaDistribution', slider(0.1..10, initial: 3, step: 0.1, label: 'Shape (α)'),
  'CauchyDistribution', slider(-10..10, initial: 0, step: 0.1, label: 'Location (x₀)'),
  'LaplaceDistribution', slider(-10..10, initial: 0, step: 0.1, label: 'Location (μ)'),
  'LogisticDistribution', slider(-10..10, initial: 0, step: 0.1, label: 'Location (μ)'),
  'ParetoDistribution', slider(0.5..10, initial: 3, step: 0.1, label: 'Shape (α)'),
  'UniformDistribution', slider(-10..10, initial: -2, step: 0.1, label: 'Min (a)'),
  'DegenerateDistribution', slider(-10..10, initial: 0, step: 0.1, label: 'Location (k)'),
  'BinomialDistribution', slider(1..50, initial: 10, step: 1, label: 'Trials (n)'),
  'PoissonDistribution', slider(0.2..30, initial: 4, step: 0.2, label: 'Rate (λ)'),
  'BernoulliDistribution', slider(0.05..0.95, initial: 0.5, step: 0.05, label: 'Probability (p)'),
  'GeometricDistribution', slider(0.05..0.95, initial: 0.5, step: 0.05, label: 'Probability (p)'),
  'NegativeBinomialDistribution', slider(0.5..20, initial: 5, step: 0.5, label: 'Failures (r)'),
  'HypergeometricDistribution', slider(10..100, initial: 50, step: 1, label: 'Population (N)'),
  'DiscreteUniformDistribution', slider(-20..20, initial: 1, step: 1, label: 'Min (a)'),
  'CategoricalDistribution', slider(0.1..5, initial: 1, step: 0.1, label: 'Weight k = 0'),
  'MultivariateNormalDistribution', slider(0.2..4, initial: 1, step: 0.1, label: 'Std dev (σ₁)'),
  'MultivariateStudentDistribution', slider(0.2..4, initial: 1, step: 0.1, label: 'Scale (σ₁)'),
  'DirichletDistribution', slider(0.5..10, initial: 2, step: 0.1, label: 'Concentration (α₁)'),
  'MultinomialDistribution', slider(2..30, initial: 10, step: 1, label: 'Trials (n)'),
  'WishartDistribution', slider(0.2..4, initial: 1, step: 0.1, label: 'Scale (V₁₁)'),
  0
);
p2 := match(
  fam,
  'NormalDistribution', slider(0.1..10, initial: 1, step: 0.1, label: 'Std dev (σ)'),
  'BetaDistribution', slider(0.1..10, initial: 5, step: 0.1, label: 'Shape (β)'),
  'GammaDistribution', slider(0.1..10, initial: 2, step: 0.1, label: 'Scale (θ)'),
  'FDistribution', slider(1..30, initial: 5, step: 1, label: 'Denominator df (d₂)'),
  'LogNormalDistribution', slider(0.1..2.5, initial: 0.5, step: 0.1, label: 'Log std dev (σ)'),
  'WeibullDistribution', slider(0.1..10, initial: 1.5, step: 0.1, label: 'Scale (λ)'),
  'InverseGammaDistribution', slider(0.1..10, initial: 2, step: 0.1, label: 'Scale (β)'),
  'CauchyDistribution', slider(0.1..10, initial: 1, step: 0.1, label: 'Scale (γ)'),
  'LaplaceDistribution', slider(0.1..10, initial: 1, step: 0.1, label: 'Scale (b)'),
  'LogisticDistribution', slider(0.1..10, initial: 1, step: 0.1, label: 'Scale (s)'),
  'ParetoDistribution', slider(0.5..5, initial: 1, step: 0.1, label: 'Scale (x₀)'),
  'UniformDistribution', slider(-9..15, initial: 2, step: 0.1, label: 'Max (b)'),
  'BinomialDistribution', slider(0.05..0.95, initial: 0.5, step: 0.05, label: 'Probability (p)'),
  'NegativeBinomialDistribution', slider(0.05..0.95, initial: 0.5, step: 0.05, label: 'Probability (p)'),
  'HypergeometricDistribution', slider(1..100, initial: 20, step: 1, label: 'Successes (K)'),
  'DiscreteUniformDistribution', slider(-19..40, initial: 6, step: 1, label: 'Max (b)'),
  'CategoricalDistribution', slider(0.1..5, initial: 2, step: 0.1, label: 'Weight k = 1'),
  'MultivariateNormalDistribution', slider(0.2..4, initial: 1, step: 0.1, label: 'Std dev (σ₂)'),
  'MultivariateStudentDistribution', slider(0.2..4, initial: 1, step: 0.1, label: 'Scale (σ₂)'),
  'DirichletDistribution', slider(0.5..10, initial: 3, step: 0.1, label: 'Concentration (α₂)'),
  'MultinomialDistribution', slider(0.05..0.85, initial: 0.35, step: 0.05, label: 'Probability (p₁)'),
  'WishartDistribution', slider(0.2..4, initial: 1, step: 0.1, label: 'Scale (V₂₂)'),
  0
);
p3 := match(
  fam,
  'HypergeometricDistribution', slider(1..100, initial: 10, step: 1, label: 'Draws (n)'),
  'CategoricalDistribution', slider(0.1..5, initial: 3, step: 0.1, label: 'Weight k = 2'),
  'MultivariateNormalDistribution', slider(-0.9..0.9, initial: 0.5, step: 0.05, label: 'Correlation (ρ)'),
  'MultivariateStudentDistribution', slider(-0.9..0.9, initial: 0.5, step: 0.05, label: 'Correlation (ρ)'),
  'DirichletDistribution', slider(0.5..10, initial: 5, step: 0.1, label: 'Concentration (α₃)'),
  'MultinomialDistribution', slider(0.05..0.85, initial: 0.35, step: 0.05, label: 'Probability (p₂)'),
  'WishartDistribution', slider(-0.85..0.85, initial: 0.3, step: 0.05, label: 'Correlation (ρ)'),
  0
);
p4 := match(
  fam,
  'CategoricalDistribution', slider(0.1..5, initial: 1.5, step: 0.1, label: 'Weight k = 3'),
  'MultivariateNormalDistribution', slider(-4..4, initial: 0, step: 0.2, label: 'Mean (μ₁)'),
  'MultivariateStudentDistribution', slider(1..30, initial: 5, step: 0.5, label: 'Degrees of freedom (ν)'),
  'WishartDistribution', slider(3..20, initial: 6, step: 0.5, label: 'Degrees of freedom (ν)'),
  0
);
plotView := if(
  isMulti,
  select(['heatmap', 'surface'], labels: ['2D Heatmap', '3D Surface'], style: 'segmented', initial: 0, label: 'View'),
  if(
    fam == 'DegenerateDistribution',
    0,
    if(
      isDiscrete,
      select(['profile', 'logPdf'], labels: ['PMF & CDF', 'Log-PMF'], style: 'segmented', initial: 0, label: 'View'),
      select(['profile', 'hazard', 'logPdf'], labels: ['PDF & CDF', 'Hazard', 'Log-Density'], style: 'segmented', initial: 0, label: 'View')
    )
  )
)
```

```math hide-code hide-output
catSum := max(0.4, p1 + p2 + p3 + p4);
mScale := if(p2 + p3 > 0.95, 0.95 / (p2 + p3), 1);
mp1 := p2 * mScale;
mp2 := p3 * mScale;
hypN := max(2, round(p1));
duLo := round(p1);
cov12 := p3 * p1 * p2;
wish12 := p3 * sqrt(p1 * p2);
d := match(
  fam,
  'NormalDistribution', NormalDistribution(p1, p2),
  'BetaDistribution', BetaDistribution(p1, p2),
  'GammaDistribution', GammaDistribution(p1, p2),
  'ExponentialDistribution', ExponentialDistribution(p1),
  'ChiSquaredDistribution', ChiSquaredDistribution(p1),
  'StudentDistribution', StudentDistribution(p1),
  'FDistribution', FDistribution(p1, p2),
  'LogNormalDistribution', LogNormalDistribution(p1, p2),
  'WeibullDistribution', WeibullDistribution(p1, p2),
  'InverseGammaDistribution', InverseGammaDistribution(p1, p2),
  'CauchyDistribution', CauchyDistribution(p1, p2),
  'LaplaceDistribution', LaplaceDistribution(p1, p2),
  'LogisticDistribution', LogisticDistribution(p1, p2),
  'ParetoDistribution', ParetoDistribution(p1, p2),
  'UniformDistribution', UniformDistribution(p1, max(p1 + 0.5, p2)),
  'DegenerateDistribution', DegenerateDistribution(p1),
  'BinomialDistribution', BinomialDistribution(max(1, round(p1)), p2),
  'PoissonDistribution', PoissonDistribution(p1),
  'BernoulliDistribution', BernoulliDistribution(p1),
  'GeometricDistribution', GeometricDistribution(p1),
  'NegativeBinomialDistribution', NegativeBinomialDistribution(p1, p2),
  'HypergeometricDistribution', HypergeometricDistribution(hypN, min(max(1, round(p2)), hypN), min(max(1, round(p3)), hypN)),
  'DiscreteUniformDistribution', DiscreteUniformDistribution(duLo, max(duLo, round(p2))),
  'CategoricalDistribution', CategoricalDistribution([p1 / catSum, p2 / catSum, p3 / catSum, p4 / catSum]),
  'RademacherDistribution', RademacherDistribution(),
  'MultivariateNormalDistribution', MultivariateNormalDistribution([p4, 0], [[p1^2, cov12], [cov12, p2^2]]),
  'MultivariateStudentDistribution', MultivariateStudentDistribution([0, 0], [[p1^2, cov12], [cov12, p2^2]], p4),
  'DirichletDistribution', DirichletDistribution([p1, p2, p3]),
  'MultinomialDistribution', MultinomialDistribution(max(2, round(p1)), [mp1, mp2, max(0.02, 1 - mp1 - mp2)]),
  'WishartDistribution', WishartDistribution([[p1, wish12], [wish12, p2]], p4),
  NormalDistribution(0, 1)
)
```

```math hide-code
if(
  isMulti,
  if(
    plotView == 'surface',
    plot3D(surface(d, grid: 28), title: '3D Joint Density Surface', height: 410),
    plot(scalarField(d, grid: 28), title: '2D Density Heatmap / Simplex Projection', height: 410)
  ),
  match(
    plotView,
    'hazard', plot(
      [
        curve(d, curve: 'hazard', label: 'Hazard h(x)', color: '#ec4899'),
        vertical(try(mean(d), '—'), label: 'Mean', color: '#ef4444')
      ],
      title: 'Hazard Rate h(x) = f(x) / S(x)',
      yLabel: 'Hazard Rate',
      height: 410
    ),
    'logPdf', plot(
      [
        curve(d, curve: 'logPdf', label: if(isDiscrete, 'Log-PMF', 'Log-Density'), color: '#64748b'),
        vertical(try(mean(d), '—'), label: 'Mean', color: '#ef4444')
      ],
      title: if(isDiscrete, 'Log-Probability Mass ln(P(X = k))', 'Log-Density ln(f(x))'),
      yLabel: if(isDiscrete, 'ln P(X = k)', 'ln f(x)'),
      height: 410
    ),
    plot(
      [
        curve(d, label: if(isDiscrete or fam == 'DegenerateDistribution', 'PMF', 'PDF'), fill: true, color: '#3b82f6'),
        curve(d, curve: 'cdf', label: 'CDF', axis: 'right', dashed: true, color: '#10b981'),
        curve(d, curve: 'survival', label: 'Survival', axis: 'right', dashed: true, visible: false, color: '#f59e0b'),
        vertical(try(mean(d), '—'), label: 'Mean', color: '#ef4444')
      ],
      title: 'Distribution Profile (Click Legend to Toggle Layers)',
      yLabel: if(isDiscrete or fam == 'DegenerateDistribution', 'Probability Mass', 'Density'),
      y2Label: 'Cumulative / Survival',
      height: 410
    )
  )
)
```

## Properties and Analytic Forms

| Property | Value |
| --- | --- |
| Distribution | {{d}} |
| Support | {{support(d)}} |
| Mean | {{try(mean(d), '—')}} |
| Median | {{try(median(d), '—')}} |
| Mode | {{try(mode(d), '—')}} |
| Variance / Covariance | {{try(if(isMulti and fam != 'WishartDistribution', covariance(d), variance(d)), '—')}} |
| Std Deviation | {{try(standardDeviation(d), '—')}} |
| Skewness | {{try(skewness(d), '—')}} |
| Excess Kurtosis | {{try(kurtosis(d), '—')}} |

| Analytic Form | Expression |
| --- | --- |
| Density / Mass $f(x)$ | {{match(fam, 'DirichletDistribution', try(pdf(d, [x, y, z]), '—'), 'MultivariateNormalDistribution', try(pdf(d, [x, y]), '—'), 'MultivariateStudentDistribution', try(pdf(d, [x, y]), '—'), if(isMulti, '—', try(pdf(d, if(isDiscrete, k, x)), '—')))}} |
| Cumulative $F(x)$ | {{if(isMulti, '—', try(cdf(d, if(isDiscrete, k, x)), '—'))}} |
| Survival $S(x)$ | {{if(isMulti, '—', try(survival(d, if(isDiscrete, k, x)), '—'))}} |
| Quantile $Q(p)$ | {{if(isMulti, '—', try(quantile(d, p), '—'))}} |

## Point and Quantile Evaluator

```math hide-code
xEval := input(
  match(
    fam,
    'BetaDistribution', 0.5,
    'GammaDistribution', 2,
    'ChiSquaredDistribution', 3,
    'FDistribution', 2,
    'ParetoDistribution', 2,
    'UniformDistribution', 0,
    'DegenerateDistribution', 0,
    'BernoulliDistribution', 0,
    'BinomialDistribution', 5,
    'PoissonDistribution', 4,
    'NegativeBinomialDistribution', 5,
    'HypergeometricDistribution', 4,
    'DiscreteUniformDistribution', 3,
    'RademacherDistribution', -1,
    'MultivariateNormalDistribution', [1, 1],
    'MultivariateStudentDistribution', [1, 1],
    'DirichletDistribution', [0.3, 0.3, 0.4],
    'MultinomialDistribution', [3, 3, 4],
    'WishartDistribution', [[6, 1.8], [1.8, 6]],
    1
  ),
  label: if(isMulti, 'Probe point x', 'Point x')
);
pProb := if(isMulti, 0.95, slider(0.01..0.99, initial: 0.95, step: 0.01, label: 'Probability p'))
```

| Point Quantity (at $x$ = {{xEval}}) | Exact | Numeric |
| --- | --- | --- |
| Density / Mass $f(x)$ | {{try(pdf(d, xEval), '—')}} | {{try(approximate(pdf(d, xEval)), '—')}} |
| Log-Density $\ln(f(x))$ | {{try(logPdf(d, xEval), '—')}} | {{try(approximate(logPdf(d, xEval)), '—')}} |
| Cumulative $F(x) = P(X \le x)$ | {{if(isMulti, '—', try(cdf(d, xEval), '—'))}} | {{if(isMulti, '—', try(approximate(cdf(d, xEval)), '—'))}} |
| Survival $S(x) = P(X > x)$ | {{if(isMulti, '—', try(survival(d, xEval), '—'))}} | {{if(isMulti, '—', try(approximate(survival(d, xEval)), '—'))}} |
| Hazard Rate $h(x)$ | {{if(isMulti, '—', if(isDiscrete or fam == 'DegenerateDistribution', try(if(pdf(d, xEval) + survival(d, xEval) > 0, pdf(d, xEval) / (pdf(d, xEval) + survival(d, xEval)), '—'), '—'), try(if(survival(d, xEval) > 0, pdf(d, xEval) / survival(d, xEval), '—'), '—')))}} | {{if(isMulti, '—', if(isDiscrete or fam == 'DegenerateDistribution', try(if(pdf(d, xEval) + survival(d, xEval) > 0, approximate(pdf(d, xEval) / (pdf(d, xEval) + survival(d, xEval))), '—'), '—'), try(if(survival(d, xEval) > 0, approximate(pdf(d, xEval) / survival(d, xEval)), '—'), '—')))}} |
| Mahalanobis Distance | {{if(fam == 'MultivariateNormalDistribution' or fam == 'MultivariateStudentDistribution', try(mahalanobis(d, xEval), '—'), '—')}} | {{if(fam == 'MultivariateNormalDistribution' or fam == 'MultivariateStudentDistribution', try(approximate(mahalanobis(d, xEval)), '—'), '—')}} |

| Tail / Quantile (at $p$ = {{pProb}}) | Value |
| --- | --- |
| Quantile $Q(p)$ | {{if(isMulti, '—', try(quantile(d, pProb), '—'))}} |
| Upper Quantile $Q(1 - p)$ | {{if(isMulti, '—', try(inverseSurvival(d, pProb), '—'))}} |
| Central Interval $[Q(\frac{1-p}{2}), Q(\frac{1+p}{2})]$ | {{if(isMulti, '—', try(quantile(d, (1 - pProb) / 2)..quantile(d, (1 + pProb) / 2), '—'))}} |
| Odds $p / (1 - p)$ | {{if(isMulti, '—', pProb / (1 - pProb))}} |

## Sampling and Fitting

Draw a sample from the selected distribution and fit its parameters to the observed data.

```math hide-code
nSamples := slider(100..10000, initial: 1000, step: 100, label: 'Sample size n');
seed := slider(1..100, initial: 42, step: 1, label: 'Random seed')
```

```math hide-code hide-output
canFit := fam != 'HypergeometricDistribution' and fam != 'MultivariateStudentDistribution' and fam != 'MultinomialDistribution' and fam != 'WishartDistribution';
draws := sample(d, nSamples, seed: seed);
fitted := if(
  not canFit,
  'Not supported for this family',
  try(
    match(
      fam,
      'BinomialDistribution', fit('BinomialDistribution', draws, trials: max(1, round(p1))),
      'NegativeBinomialDistribution', fit('NegativeBinomialDistribution', draws, failures: p1),
      fit(fam, draws)
    ),
    '—'
  )
)
```

```math hide-code
if(
  isMulti,
  match(
    fam,
    'DirichletDistribution', plot(scatter(draws), xLabel: 'x₁', yLabel: 'x₂', title: 'Observed 2-Simplex Sample Draws (x₁, x₂)', height: 390),
    'MultinomialDistribution', plot(scalarField(draws), x: 0..max(2, round(p1)), y: 0..max(2, round(p1)), xLabel: 'k₁', yLabel: 'k₂', title: 'Observed 3-Category Sample Frequencies (k₁, k₂)', height: 390),
    'WishartDistribution', plot(scatter(draws), xLabel: 'W₁₁', yLabel: 'W₂₂', title: 'Observed Diagonal Sample Draws (W₁₁, W₂₂)', height: 390),
    plot(scatter(draws), xLabel: 'x₁', yLabel: 'x₂', title: 'Observed 2D Sample Draws (x₁, x₂)', height: 390)
  ),
  try(
    plot(
      [
        histogram(draws, density: true, bins: 24, label: 'Observed Sample', color: '#94a3b8'),
        curve(fitted, label: 'Fitted', fill: true, color: '#3b82f6'),
        curve(d, label: 'True Generator', dashed: true, color: '#10b981')
      ],
      title: 'Observed Sample vs Fit',
      yLabel: if(isDiscrete or fam == 'DegenerateDistribution', 'Probability Mass', 'Density'),
      height: 390
    ),
    plot(
      [
        histogram(draws, density: true, bins: 24, label: 'Observed Sample', color: '#94a3b8'),
        curve(d, label: 'True Generator', dashed: true, color: '#10b981')
      ],
      title: 'Observed Sample vs True Distribution (Fitting Unavailable)',
      yLabel: if(isDiscrete or fam == 'DegenerateDistribution', 'Probability Mass', 'Density'),
      height: 390
    )
  )
)
```

```math hide-code
if(
  isMulti and canFit,
  try(
    if(
      plotView == 'surface',
      plot3D(surface(fitted, grid: 28), title: 'Fitted 3D Joint Density Surface', height: 390),
      plot(scalarField(fitted, grid: 28), title: 'Fitted 2D Density Heatmap / Simplex Projection', height: 390)
    ),
    'Fitted distribution could not be plotted for this sample.'
  ),
  ''
)
```

| Metric | Theoretical | Sample ($n$ = {{nSamples}}) | Fitted |
| --- | --- | --- | --- |
| Distribution | {{d}} | Empirical (seed {{seed}}) | {{fitted}} |
| Mean | {{try(mean(d), '—')}} | {{try(mean(draws), '—')}} | {{try(mean(fitted), '—')}} |
| Median | {{try(median(d), '—')}} | {{if(isMulti, '—', try(median(draws), '—'))}} | {{if(isMulti, '—', try(median(fitted), '—'))}} |
| Std Deviation | {{try(standardDeviation(d), '—')}} | {{try(standardDeviation(draws), '—')}} | {{try(standardDeviation(fitted), '—')}} |
| Variance / Covariance | {{try(if(isMulti and fam != 'WishartDistribution', covariance(d), variance(d)), '—')}} | {{if(isMulti and fam != 'WishartDistribution', try(covariance(draws), '—'), try(variance(draws), '—'))}} | {{try(if(isMulti and fam != 'WishartDistribution', covariance(fitted), variance(fitted)), '—')}} |
| Skewness | {{try(skewness(d), '—')}} | {{if(isMulti, '—', try(skewness(draws), '—'))}} | {{if(isMulti, '—', try(skewness(fitted), '—'))}} |
| Excess Kurtosis | {{try(kurtosis(d), '—')}} | {{if(isMulti, '—', try(kurtosis(draws), '—'))}} | {{if(isMulti, '—', try(kurtosis(fitted), '—'))}} |
| 5th Percentile $Q(0.05)$ | {{if(isMulti, '—', try(quantile(d, 0.05), '—'))}} | {{if(isMulti, '—', try(quantile(draws, 0.05), '—'))}} | {{if(isMulti, '—', try(quantile(fitted, 0.05), '—'))}} |
| 95th Percentile $Q(0.95)$ | {{if(isMulti, '—', try(quantile(d, 0.95), '—'))}} | {{if(isMulti, '—', try(quantile(draws, 0.95), '—'))}} | {{if(isMulti, '—', try(quantile(fitted, 0.95), '—'))}} |
