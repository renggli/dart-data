# DataFrames, Regression & Distributions

Explore a compact botanical morphology study measuring `length` and `width` across three plant varieties (`alpha`, `beta`, `gamma`). Each step demonstrates columnar `DataFrame` workflows alongside classical statistical inference.

## Loading & Inspecting the Dataset

Parse raw CSV text directly into a typed `DataFrame`, preview its first rows, compute per-column summary statistics, sort by `length`, and aggregate group means:

```math
df := fromcsv('species,length,width\nalpha,2.1,1.0\nalpha,2.4,1.2\nalpha,2.8,1.3\nbeta,3.9,2.0\nbeta,4.2,2.1\nbeta,4.6,2.4\ngamma,5.5,2.8\ngamma,6.0,3.1\ngamma,6.3,3.2')
```

```math
head(df, 4)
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

## Column Indexing, Correlation & Hypothesis Testing

Extract numeric vectors by column name and inspect elements with 0-based indexing. Then measure the linear association between `length` and `width`:

```math
xs := df['length']
```

```math
ys := df['width']
```

```math
length(xs)
```

```math
xs[0]
```

```math
mean(xs)
```

```math
std(xs)
```

```math
corr(xs, ys)
```

Across {{r[8]}} specimens, the mean length is {{r[10]}}, the sample standard deviation is {{r[11]}}, and the Pearson correlation between length and width is {{r[12]}} — indicating a remarkably tight linear scaling.

Next, test whether `alpha` and `gamma` have significantly different mean lengths using Welch's two-sample `ttest` (returning `[tStatistic, pValue]`), and fit an ordinary least-squares (`ols`) model `width ≈ b_0 + b_1 * length`:

```math
ttest([2.1, 2.4, 2.8], [5.5, 6.0, 6.3])
```

```math
ols([[2.1], [2.4], [2.8], [3.9], [4.2], [4.6], [5.5], [6.0], [6.3]], ys)
```

## Scatter & Distribution Plots

Visualize the linear relationship directly and inspect the empirical distribution of specimen lengths:

```math
scatter(xs, ys, title: 'Length vs. Width Measurements')
```

```math
histogram(xs, bins: 5, title: 'Length Distribution')
```
