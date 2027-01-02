---
title: Probability Distributions & Symbolic Calculus
description: Continuous, discrete, and multivariate probability distributions integrated with symbolic differentiation, integration, limits, Taylor series, plotting, sampling, and fitting.
---

# Probability Distributions & Symbolic Calculus

Probability distributions are first-class values in the notebook. Every continuous, discrete, and multivariate distribution supports exact symbolic densities (`pdf`, `cdf`, `survival`), calculus (`derivative`, `integrate`, `limit`, `taylor`), plotting (`plot`, `plot3D`), Monte Carlo sampling (`sample`), and parameter fitting (`fit`).

Quick jump: [Interactive Normal](#interactive-normal-distribution) · [Symbolic Calculus](#calculus-on-symbolic-densities) · [Discrete Distributions](#discrete-distributions) · [Sampling & Fitting](#monte-carlo-sampling-and-parameter-fitting) · [Bivariate Gaussian](#bivariate-gaussian-surface)

## Interactive Normal Distribution

Adjust the location $\mu$ and scale $\sigma$ to explore how the Gaussian density and cumulative distribution respond in real time:

```math
mu := slider(-3..3, initial: 0, step: 0.5, label: 'Mean μ');
sigma := slider(0.5..3, initial: 1, step: 0.25, label: 'Std dev σ')
```

```math
dist := NormalDistribution(mu, sigma)
```

With $\mu$ = {{mu}} and $\sigma$ = {{sigma}}, the variance is {{variance(dist)}}, the 97.5% quantile is {{quantile(dist, 0.975)}}, and the survival probability at $x = 2$ is {{survival(dist, 2)}}.

```math
plot(
  [
    vertical(mu - sigma..mu + sigma, color: '#3b82f6', opacity: 0.12, label: '±1σ band'),
    curve(dist, label: 'PDF', fill: true, color: '#3b82f6'),
    curve(dist, curve: 'cdf', label: 'CDF', axis: 'right', dashed: true, color: '#10b981'),
    vertical(mu, label: 'Mean μ', color: '#ef4444')
  ],
  x: -6..6,
  yLabel: 'Density',
  y2Label: 'Cumulative',
  title: 'Normal PDF and CDF',
  height: 380
)
```

## Calculus on Symbolic Densities

Because `pdf` and `cdf` return standard symbolic expressions, `integrate`, `derivative`, `limit`, `solve`, and `taylor` operate directly on them:

```math
symNorm := NormalDistribution(0, 1);
integrate(pdf(symNorm, x), x, -infinity..infinity)
```

Differentiating the cumulative distribution recovers the Gaussian density:

```math
derivative(cdf(symNorm, x), x)
```

Its upper tail approaches $\lim_{x \to \infty} F(x)$ = {{limit(cdf(symNorm, x), x, infinity)}}, and its 6th-order Maclaurin expansion around $x = 0$ is:

```math
taylor(pdf(symNorm, x), x, order: 6)
```

For parametric distributions like `GammaDistribution(3, 2)`, integration verifies the theoretical mean $\alpha \beta$:

```math
gam := GammaDistribution(3, 2);
integrate(x * pdf(gam, x), x, 0..infinity)
```

The integral matches `mean(gam)` = {{mean(gam)}}, and the mode sits at {{mode(gam)}}.

```math
plot(
  [
    curve(GammaDistribution(1, 1), label: 'Gamma(1, 1)', color: '#3b82f6'),
    curve(GammaDistribution(2, 1), label: 'Gamma(2, 1)', color: '#10b981'),
    curve(GammaDistribution(5, 1), label: 'Gamma(5, 1)', color: '#f59e0b')
  ],
  x: 0..14,
  yLabel: 'Density',
  title: 'Gamma Family (β = 1)',
  height: 380
)
```

## Discrete Distributions

Discrete distributions compute exact symbolic PMFs and moments alongside numerical CDFs, quantiles, and stem PMF plots:

```math
nTrials := slider(5..25, initial: 12, step: 1, label: 'Trials n');
pProb := slider(0.1..0.9, initial: 0.4, step: 0.1, label: 'Probability p')
```

```math
binom := BinomialDistribution(nTrials, pProb)
```

With $n$ = {{nTrials}} and $p$ = {{pProb}}, the expected successes are {{mean(binom)}} with standard deviation {{standardDeviation(binom)}}.

```math
plot(binom, yLabel: 'Probability Mass', title: 'Binomial PMF', height: 380)
```

## Monte Carlo Sampling and Parameter Fitting

Draw reproducible samples with `sample(dist, n, seed: ...)` and recover the parameters via maximum likelihood estimation with `fit(...)`:

```math
samples := sample(NormalDistribution(2, 1.5), 400, seed: 42);
fitted := fit('NormalDistribution', samples)
```

The fitted model is {{fitted}} with empirical sample mean {{mean(samples)}} and sample standard deviation {{standardDeviation(samples)}}.

```math
plot(
  [
    histogram(samples, bins: 18, density: true, label: 'Sample (n = 400)', color: '#94a3b8'),
    curve(fitted, label: 'Fitted', fill: true, color: '#3b82f6'),
    curve(NormalDistribution(2, 1.5), label: 'True N(2, 1.5)', dashed: true, color: '#10b981')
  ],
  yLabel: 'Density',
  title: 'Sampled Normal Histogram vs. Fit',
  height: 380
)
```

## Bivariate Gaussian Surface

Passing a symbolic vector `[x, y]` to `pdf` on a `MultivariateNormalDistribution` yields the exact 2D joint density expression for `plot3D`, `scalarField`, and `gradient`:

```math
rho := slider(-0.8..0.8, initial: 0.5, step: 0.2, label: 'Correlation ρ')
```

```math
mvn := MultivariateNormalDistribution([0, 0], [[1, rho], [rho, 1]]);
mvnPdf := pdf(mvn, [x, y])
```

```math
plot3D(mvnPdf, x: -3..3, y: -3..3, title: 'Bivariate Normal Density', height: 420)
```
