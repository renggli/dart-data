# Probability Distributions Explorer

Interactive notebook prototype covering the continuous, discrete, multivariate, simplex, and matrix-variate distributions from `web/distributions/`. Jump to [Continuous Distributions](#continuous-distributions), [Discrete Distributions](#discrete-distributions), [Multivariate Distributions](#multivariate-distributions), or [Simplex & Matrix-Variate](#simplex-and-matrix-variate).

> **Prototype notes:** Because notebook controls are statically declared per cell, the sliders below are shared across distribution families rather than dynamically swapping per family, and sampling regenerates a vector for a given `n` and `seed` instead of appending incrementally (`+1`, `+10`, `+100`).

## Continuous Distributions

Adjust the shared parameters and pick a family from the dropdown. All moments, symbolic densities, plots, quantile calculations, and samples update live.

```math
p1 := slider(0.5..8, default: 2, step: 0.25, label: 'parameter 1 (α / μ / λ)');
p2 := slider(0.5..8, default: 5, step: 0.25, label: 'parameter 2 (β / σ)')
```

```math
d := select([BetaDistribution(p1, p2), GammaDistribution(p1, p2), NormalDistribution(p1, p2), LogNormalDistribution(p1, p2), WeibullDistribution(p1, p2), InverseGammaDistribution(p1, p2), LogisticDistribution(p1, p2), LaplaceDistribution(p1, p2), ExponentialDistribution(p1), ChiSquaredDistribution(p1), StudentDistribution(p1), FDistribution(p1, p2), ParetoDistribution(p1, 1), UniformDistribution(0, p2), CauchyDistribution(p1, p2)], default: 0, label: 'distribution')
```

### Mathematical Properties

| Property | Value |
| --- | --- |
| Mean | {{mean(d)}} |
| Median | {{median(d)}} |
| Mode | {{mode(d)}} |
| Variance | {{variance(d)}} |
| Std Deviation | {{std(d)}} |
| Skewness | {{skewness(d)}} |
| Kurtosis (Exc) | {{kurtosis(d)}} |

Symbolic probability density function:

```math
pdf(d, x)
```

```math
plot(d, title: 'Probability Density Function', height: 380)
```

### Quantile & Probability Calculator

Move `p` to evaluate the inverse CDF $Q(p)$ along with the upper quantile, cumulative/survival probabilities, density, log-density, hazard rate, and odds.

```math
p := slider(0.05..0.95, default: 0.5, step: 0.05, label: 'probability p')
```

```math
xQ := quantile(d, p);
xUpper := quantile(d, 1 - p);
cdfQ := cdf(d, xQ);
survQ := survival(d, xQ);
pdfQ := pdf(d, xQ);
logPdfQ := logpdf(d, xQ);
hazardQ := pdfQ / survQ;
oddsQ := p / (1 - p)
```

| Quantity | Value |
| --- | --- |
| Quantile $Q(p)$ | {{xQ}} |
| Upper Quantile $Q(1 - p)$ | {{xUpper}} |
| Cumulative $P(X \le x)$ | {{cdfQ}} |
| Survival $P(X > x)$ | {{survQ}} |
| Density $f(x)$ | {{pdfQ}} |
| Log-Density $\ln(f(x))$ | {{logPdfQ}} |
| Hazard Rate $h(x)$ | {{hazardQ}} |
| Odds $p / (1 - p)$ | {{oddsQ}} |

### Random Sampling & Empirical Summary

```math
nSamples := slider(50..1000, default: 300, step: 50, label: 'sample size n');
seed := slider(1..50, default: 42, step: 1, label: 'seed')
```

```math
draws := sample(d, nSamples, seed: seed)
```

| Statistic | Theoretical | Empirical ($n$ = {{nSamples}}) |
| --- | --- | --- |
| Mean | {{mean(d)}} | {{mean(draws)}} |
| Median | {{median(d)}} | {{median(draws)}} |
| Std Deviation | {{std(d)}} | {{std(draws)}} |
| Skewness | {{skewness(d)}} | {{skewness(draws)}} |
| Kurtosis (Exc) | {{kurtosis(d)}} | {{kurtosis(draws)}} |

```math
histogram(draws, bins: 20, title: 'Sample Histogram', height: 340)
```

## Discrete Distributions

Shared integer count `n` and probability `p` controls across the discrete families.

```math
nDisc := slider(2..30, default: 12, step: 1, label: 'trials / upper bound n');
pDisc := slider(0.1..0.9, default: 0.4, step: 0.05, label: 'probability p')
```

```math
disc := select([BinomialDistribution(nDisc, pDisc), PoissonDistribution(nDisc * pDisc), GeometricDistribution(pDisc), NegativeBinomialDistribution(5, pDisc), DiscreteUniformDistribution(0, nDisc), BernoulliDistribution(pDisc), RademacherDistribution()], default: 0, label: 'discrete distribution')
```

| Property | Value |
| --- | --- |
| Mean | {{mean(disc)}} |
| Median | {{median(disc)}} |
| Mode | {{mode(disc)}} |
| Variance | {{variance(disc)}} |
| Std Deviation | {{std(disc)}} |
| Skewness | {{skewness(disc)}} |
| Kurtosis (Exc) | {{kurtosis(disc)}} |

Symbolic probability mass function:

```math
pdf(disc, k)
```

```math
plot(disc, title: 'Probability Mass Function', height: 360)
```

### Discrete Quantile & Sampling

```math
kQ := quantile(disc, p);
cdfK := cdf(disc, kQ);
survK := survival(disc, kQ);
pmfK := pdf(disc, kQ);
logPmfK := logpdf(disc, kQ)
```

| Quantity | Value |
| --- | --- |
| Quantile $Q(p)$ | {{kQ}} |
| Cumulative $P(X \le k)$ | {{cdfK}} |
| Survival $P(X > k)$ | {{survK}} |
| Mass $P(X = k)$ | {{pmfK}} |
| Log-Mass $\ln(P(X = k))$ | {{logPmfK}} |

```math
drawsD := sample(disc, 300, seed: 7)
```

```math
histogram(drawsD, bins: 15, title: 'Discrete Sample Histogram (n = 300)', height: 320)
```

## Multivariate Distributions

Explore bivariate Normal and Student-$t$ joint densities with live correlation $rho$, marginal standard deviations, and evaluation point ($x_1$, $x_2$).

```math
rho := slider(-0.85..0.85, default: 0.5, step: 0.05, label: 'correlation ρ');
sx := slider(0.5..2.5, default: 1, step: 0.25, label: 'std σ₁');
sy := slider(0.5..2.5, default: 1, step: 0.25, label: 'std σ₂');
x1 := slider(-3..3, default: 0, step: 0.25, label: 'x₁');
x2 := slider(-3..3, default: 0, step: 0.25, label: 'x₂')
```

```math
mv := select([MultivariateNormalDistribution([0, 0], [[sx^2, rho * sx * sy], [rho * sx * sy, sy^2]]), MultivariateStudentDistribution([0, 0], [[sx^2, rho * sx * sy], [rho * sx * sy, sy^2]], 5)], default: 0, label: 'bivariate distribution')
```

| Property | Value |
| --- | --- |
| Mean Vector $mu$ | {{mean(mv)}} |
| Covariance Matrix $Sigma$ | {{cov(mv)}} |
| Determinant det($Sigma$) | {{det(cov(mv))}} |
| Joint Density $f(x_1, x_2)$ | {{pdf(mv, [x1, x2])}} |
| Log-Density $ln(f(x_1, x_2))$ | {{logpdf(mv, [x1, x2])}} |

```math
heatmap(pdf(mv, [x, y]), x, y, x: -3.5..3.5, y: -3.5..3.5, title: '2D Joint Density Heatmap', height: 380)
```

```math
plot3d(pdf(mv, [x, y]), x, y, x: -3.5..3.5, y: -3.5..3.5, title: '3D Joint Density Surface', height: 400)
```

## Simplex & Matrix-Variate

The remaining multivariate families (`DirichletDistribution`, `MultinomialDistribution`, `WishartDistribution`) support moments, covariance, and sampling directly, though the notebook does not yet have dedicated 2-simplex projections or a Wishart 2D diagonal-slice adapter.

```math
dir := DirichletDistribution([2, 3, 5]);
multi := MultinomialDistribution(10, [0.2, 0.3, 0.5]);
wish := WishartDistribution([[2, 0.5], [0.5, 1]], 6)
```

| Distribution | Mean | Covariance | Sample |
| --- | --- | --- | --- |
| Dirichlet([2, 3, 5]) | {{mean(dir)}} | {{cov(dir)}} | {{sample(dir, 1, seed: 11)}} |
| Multinomial(10, [0.2, 0.3, 0.5]) | {{mean(multi)}} | {{cov(multi)}} | {{sample(multi, 1, seed: 11)}} |
| Wishart($V$, 6) | {{mean(wish)}} | {{variance(wish)}} | {{sample(wish, 1, seed: 11)}} |
