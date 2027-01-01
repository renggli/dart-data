# Probability Distributions & Symbolic Calculus

Probability distributions are first-class values in the notebook. Every continuous, discrete, and multivariate distribution supports exact symbolic densities (`pdf`, `cdf`, `survival`), calculus (`diff`, `integrate`, `limit`, `taylor`), plotting (`plot`, `plot3d`), Monte Carlo sampling (`sample`), and parameter fitting (`fit`). Jump ahead to [Discrete Distributions](#discrete-distributions) or [Bivariate Gaussian Surface](#bivariate-gaussian-surface).

## Interactive Normal Distribution

Adjust the location $mu$ and scale $sigma$ to explore how the Gaussian density and cumulative distribution respond in real time.

```math
mu := slider(-3..3, default: 0, step: 0.5, label: 'mean μ');
sigma := slider(0.5..3, default: 1, step: 0.25, label: 'std σ');
```

```math
dist := NormalDistribution(mu, sigma)
```

With current parameters $mu$ = {{mu}} and $sigma$ = {{sigma}}, the variance is {{variance(dist)}}, the 97.5% quantile is {{quantile(dist, 0.975)}}, and the survival probability at $x = 2$ is {{survival(dist, 2)}}.

```math
plot([pdf(dist, x), cdf(dist, x)], x, x: -6..6, y: 0..1.1, title: 'Normal PDF and CDF', height: 380)
```

## Calculus on Symbolic Densities

Because `pdf` and `cdf` return standard symbolic expressions, `integrate`, `diff`, `limit`, `solve`, and `taylor` operate directly on them.

```math
symNorm := NormalDistribution(0, 1);
totalProb := integrate(pdf(symNorm, x), x, -infinity..infinity)
```

The standard normal density integrates to {{totalProb}} over (-∞, ∞), and differentiating its cumulative distribution recovers the Gaussian density:

```math
diff(cdf(symNorm, x), x)
```

Its upper tail approaches {{limit(cdf(symNorm, x), x, infinity)}} as x → ∞, and its 6th-order Maclaurin expansion around $x = 0$ is:

```math
taylor(pdf(symNorm, x), x, order: 6)
```

For parametric distributions like `GammaDistribution(3, 2)`, differentiation finds the exact mode and integration verifies the theoretical mean $alpha * beta$:

```math
gam := GammaDistribution(3, 2);
gamMean := integrate(x * pdf(gam, x), x, 0..infinity)
```

Here the integral $\int_0^\infty x f(x) \, dx$ = {{gamMean}} matches `mean(gam)` = {{mean(gam)}}, and the mode sits at {{mode(gam)}}.

```math
plot([GammaDistribution(1, 1), GammaDistribution(2, 1), GammaDistribution(5, 1)], x: 0..14, title: 'Gamma Family (β = 1)', height: 380)
```

## Discrete Distributions

Discrete distributions compute exact symbolic PMFs and moments alongside numerical CDFs, quantiles, and PMF plots.

```math
nTrials := slider(5..25, default: 12, step: 1, label: 'trials n');
pProb := slider(0.1..0.9, default: 0.4, step: 0.1, label: 'prob p');
```

```math
binom := BinomialDistribution(nTrials, pProb)
```

With $n$ = {{nTrials}} and $p$ = {{pProb}}, the expected successes are {{mean(binom)}} with standard deviation {{std(binom)}}.

```math
plot(binom, title: 'Binomial PMF', height: 380)
```

## Monte Carlo Sampling & Parameter Fitting

Draw reproducible samples with `sample(dist, n, seed: ...)` and recover the parameters via maximum likelihood estimation with `fit(...)`:

```math
samples := sample(NormalDistribution(2, 1.5), 400, seed: 42);
fitted := fit('NormalDistribution', samples)
```

The fitted model is {{fitted}} with empirical sample mean {{mean(samples)}} and sample standard deviation {{std(samples)}}.

```math
histogram(samples, bins: 18, title: 'Sampled Normal Histogram (n = 400)', height: 360)
```

## Bivariate Gaussian Surface

Passing a symbolic vector `[x, y]` to `pdf` on a `MultivariateNormalDistribution` yields the exact 2D joint density expression for `plot3d`, `heatmap`, and `gradient`.

```math
rho := slider(-0.8..0.8, default: 0.5, step: 0.2, label: 'correlation ρ');
```

```math
mvn := MultivariateNormalDistribution([0, 0], [[1, rho], [rho, 1]])
```

```math
plot3d(pdf(mvn, [x, y]), x, y, x: -3..3, y: -3..3, title: 'Bivariate Normal Density', height: 420)
```
