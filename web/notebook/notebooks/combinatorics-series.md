# Combinatorics, Fibonacci & Closed-Form Sums

Discrete mathematics uncovers exact closed forms behind counting problems, linear recurrences, and finite or infinite series — revealing how binomial triangles, the golden ratio, and power sums interlock algebraically.

## 1. Binomial Coefficients & Pascal's Identity

The binomial coefficient $binomial(n, k) = \frac{n!}{k! (n - k)!}$ counts $k$-element subsets of an $n$-element set and obeys Pascal's additive recurrence:

$$
binomial(n, k) = binomial(n - 1, k - 1) + binomial(n - 1, k)
$$

Sweep row $n$ and column $k$ directly above to inspect $binomial(n, k)$ and verify Pascal's rule live:

```math
n := slider(4..14, default: 12, step: 1, label: 'row n');
k := slider(1..4, default: 3, step: 1, label: 'column k');
```

```math
binVal := binomial(n, k)
```

```math
binomial(n - 1, k - 1) + binomial(n - 1, k)
```

```math
binomial(12, 5)
```

At row $n$ = {{n}} and column $k$ = {{k}}, $binomial(n, k)$ = {{binVal}}, matching the sum of its two parents above in Pascal's triangle; and $binomial(12, 5)$ = {{binomial(12, 5)}}.

## 2. The Golden Ratio & Binet's Fibonacci Formula

The Fibonacci recurrence `F(m) = F(m - 1) + F(m - 2)` has characteristic equation $phi^2 - phi - 1 = 0$, whose positive root is the **golden ratio** $phi = \frac{1 + \sqrt{5}}{2}$:

```math
phiRoots := solve(phi^2 - phi - 1 = 0, phi)
```

Miraculously, **Binet's formula** expresses every integer Fibonacci number directly in terms of irrational powers of $phi$ and its conjugate $psi = \frac{1 - \sqrt{5}}{2}$:

$$
F_m = \frac{\phi^m - \psi^m}{\sqrt{5}}
$$

Sweep the index $m$ directly above to watch the irrational $sqrt(5)$ terms cancel completely into exact integers:

```math
m := slider(1..15, default: 10, step: 1, label: 'Fibonacci index m')
```

```math
binet := simplify(expand((((1 + sqrt(5)) / 2)^m - ((1 - sqrt(5)) / 2)^m) / sqrt(5)))
```

For $m$ = {{m}}, Binet's formula simplifies exactly to $F_m$ = {{binet}}!

## 3. Faulhaber Power Sums & Nicomachus's Theorem

Finite sums of integer powers collapse to exact polynomials in the upper limit $N$. Compute the sums of first, second, and third powers symbolically:

```math
sum1 := sum(j, j, 1..N)
```

```math
sum2 := sum(j^2, j, 1..N)
```

```math
sum3 := sum(j^3, j, 1..N)
```

```math
nicomachus := simplify(expand(sum3 - sum1^2))
```

Notice **Nicomachus's theorem**: the sum of the first $N$ cubes $\sum_{j=1}^{N} j^3$ = {{sum3}} equals the exact square of the triangular sum $(\sum_{j=1}^{N} j)^2$ = {{sum1^2}}!

## 4. Geometric Series & Telescoping Products

When consecutive terms cancel pairwise, finite sums and products collapse to boundary evaluations, while convergent geometric series sum to exact fractions:

```math
geom := sum(1 / 2^j, j, 0..infinity)
```

```math
falling := sum(j * (j + 1), j, 1..N)
```

```math
apart(1 / (j * (j + 1)), j)
```

```math
teleSum := sum(1 / (j * (j + 1)), j, 1..N)
```

```math
teleProd := product((j + 1) / j, j, 1..N)
```

The infinite geometric series $\sum_{j=0}^{\infty} 2^{-j}$ sums to {{geom}}, $\sum_{j=1}^{N} j (j + 1)$ = {{falling}}, partial fractions split $\frac{1}{j (j + 1)}$ into telescoping differences summing to {{teleSum}}, and the telescoping product $\prod_{j=1}^{N} \frac{j + 1}{j}$ collapses cleanly to {{teleProd}}.
