---
title: Exploratory Data Analysis & Linear Regression
description: CSV DataFrame summaries and grouping, quantiles and interactive histograms, covariance and scatter plots, ordinary least squares, and Welch's t-test.
---

# Exploratory Data Analysis & Linear Regression

Statistical modeling turns raw measurements into quantitative summaries, distribution checks, regression fits, and hypothesis tests. Here we investigate a botanical morphology dataset recording petal `length` and `width` across three plant varieties (`alpha`, `beta`, `gamma`).

## Loading & Summarizing the Dataset

Parse CSV observations directly into a typed `DataFrame`, compute per-column summary statistics (`describe`), sort specimens by descending length (`sortBy`), and aggregate per-variety means (`groupBy`):

```math
df := fromCsv('species,length,width\nalpha,2.1,1.0\nalpha,2.4,1.2\nalpha,2.8,1.3\nbeta,3.9,2.0\nbeta,4.2,2.1\nbeta,4.6,2.4\ngamma,5.5,2.8\ngamma,6.0,3.1\ngamma,6.3,3.2')
```

```math
describe(df)
```

```math
sortBy(df, 'length', ascending: false)
```

```math
groupBy(df, 'species', aggregation: 'mean')
```

## Empirical Distribution & Interactive Histogram

Extract the `length` and `width` columns as numeric vectors to inspect location, spread, and quartile summaries:

```math
xs := df['length'];
ys := df['width']
```

| Metric | Length | Width |
| --- | --- | --- |
| Count ($n$) | {{length(xs)}} | {{length(ys)}} |
| Mean | {{mean(xs)}} | {{mean(ys)}} |
| Median | {{median(xs)}} | {{median(ys)}} |
| Std Deviation | {{standardDeviation(xs)}} | {{standardDeviation(ys)}} |
| 75th Percentile | {{quantile(xs, 0.75)}} | {{quantile(ys, 0.75)}} |

Adjust the bin count below to see how coarse vs. fine binning exposes the three variety clusters:

```math
bins := slider(3..9, initial: 5, step: 1, label: 'Histogram bins')
```

```math
plot(histogram(xs, bins: bins), title: 'Empirical Distribution of Specimen Lengths', height: 360)
```

## Covariance, Correlation & Scatter Plot

Measure the joint linear scaling between `length` and `width` using sample covariance (`covariance`) and Pearson correlation (`correlation`):

Sample covariance = {{covariance(xs, ys)}}, Pearson correlation $r$ = {{correlation(xs, ys)}} — petal width scales almost strictly linearly with length across all three varieties.

```math
plot(scatter(xs, ys), title: 'Specimen Length vs. Width', height: 400)
```

## Ordinary Least Squares Regression

Fit an ordinary least-squares linear model `width ≈ b₀ + b₁ · length` via `linearRegression`, returning `[intercept, slope]`, and overlay the fitted regression line directly on the observed specimens:

```math
ols := linearRegression([[2.1], [2.4], [2.8], [3.9], [4.2], [4.6], [5.5], [6.0], [6.3]], ys)
```

```math
plot(
  [
    scatter(xs, ys, label: 'Observed specimens'),
    curve(ols[0] + ols[1] * x, label: 'OLS fit', color: '#ef4444')
  ],
  x,
  x: 2..6.5,
  title: 'OLS Regression: width ≈ b₀ + b₁·length',
  height: 380
)
```

The fitted model gives intercept $b_0$ = {{ols[0]}} and slope $b_1$ = {{ols[1]}} — roughly half a unit of width per unit of length.

## Welch's Two-Sample t-Test

Test whether varieties `alpha` and `gamma` have statistically distinct mean lengths using Welch's two-sample `tTest`, which returns `[tStatistic, pValue]`:

```math
tTest([2.1, 2.4, 2.8], [5.5, 6.0, 6.3])
```

The tiny $p$-value ($p < 0.01$) decisively rejects equal means between `alpha` and `gamma`.
