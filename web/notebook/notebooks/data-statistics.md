# Exploratory Data Analysis & Linear Regression

Statistical modeling turns raw measurements into quantitative summaries, distribution checks, regression fits, and hypothesis tests. Here we investigate a botanical morphology dataset recording petal `length` and `width` across three plant varieties (`alpha`, `beta`, `gamma`).

## 1. Loading & Summarizing the Dataset

Parse CSV observations directly into a typed `DataFrame`, preview the first and last rows (`head`, `tail`), compute per-column summary statistics (`describe`), sort specimens by descending length (`sortby`), and aggregate per-variety means (`groupby`):

```math
df := fromcsv('species,length,width\nalpha,2.1,1.0\nalpha,2.4,1.2\nalpha,2.8,1.3\nbeta,3.9,2.0\nbeta,4.2,2.1\nbeta,4.6,2.4\ngamma,5.5,2.8\ngamma,6.0,3.1\ngamma,6.3,3.2')
```

```math
head(df, 4)
```

```math
tail(df, 3)
```

```math
describe(df)
```

```math
sortby(df, 'length', descending: true)
```

```math
groupby(df, 'species', agg: 'mean')
```

## 2. Empirical Distribution & Interactive Histogram

Extract the `length` and `width` columns as numeric vectors and compute location, spread, and quartile statistics:

```math
xs := df['length']
```

```math
ys := df['width']
```

```math
nObs := length(xs)
```

```math
meanLen := mean(xs)
```

```math
medLen := median(xs)
```

```math
stdLen := std(xs)
```

```math
q75 := quantile(xs, 0.75)
```

Across {{nObs}} specimens (starting at $x_0$ = {{xs[0]}}), length has mean {{meanLen}}, median {{medLen}}, standard deviation {{stdLen}}, and 75th percentile {{q75}}. Adjust the bin count directly above the histogram to see how coarse vs. fine binning exposes the three variety clusters:

```math
bins := slider(3..9, default: 5, step: 1, label: 'histogram bins')
```

```math
histogram(xs, bins: bins, title: 'Empirical Distribution of Specimen Lengths', height: 360)
```

## 3. Covariance, Correlation & Scatter Plot

Measure the joint linear scaling between `length` and `width` using sample covariance (`cov`) and Pearson correlation (`corr`), and inspect the raw pairs directly:

```math
covXY := cov(xs, ys)
```

```math
corrXY := corr(xs, ys)
```

```math
scatter(xs, ys, title: 'Specimen Length vs. Width', height: 400)
```

With covariance {{covXY}} and Pearson correlation $r$ = {{corrXY}}, petal width scales almost strictly linearly with length across all three varieties.

## 4. Ordinary Least Squares Regression

Fit an ordinary least-squares linear model `width ≈ b₀ + b₁ · length` via `ols`, returning `[intercept, slope]`, and plot the fitted regression line over the observed length range:

```math
fit := ols([[2.1], [2.4], [2.8], [3.9], [4.2], [4.6], [5.5], [6.0], [6.3]], ys)
```

```math
b0 := fit[0]
```

```math
b1 := fit[1]
```

```math
plot(b0 + b1 * x, x, x: 2..6.5, title: 'Fitted OLS Regression Line: width ≈ b₀ + b₁·length', height: 360)
```

The fitted model predicts an intercept $b_0$ = {{b0}} and slope $b_1$ = {{b1}} — roughly half a unit of width per unit of length.

## 5. Welch's Two-Sample t-Test

Finally, test whether varieties `alpha` and `gamma` have statistically distinct mean lengths using Welch's two-sample `ttest`, which returns `[tStatistic, pValue]`:

```math
testRes := ttest([2.1, 2.4, 2.8], [5.5, 6.0, 6.3])
```

With test result {{testRes}}, the tiny $p$-value ($p < 0.01$) decisively rejects equal means between `alpha` and `gamma`.
