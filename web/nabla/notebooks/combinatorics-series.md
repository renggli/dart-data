---
title: Combinatorics, Fibonacci & Closed-Form Sums
description: Interactive Pascal binomial identities, the golden ratio and Binet's exact Fibonacci formula, Faulhaber power sums, and telescoping products.
---

# Combinatorics, Fibonacci & Closed-Form Sums

Discrete mathematics uncovers exact closed forms behind counting problems, linear recurrences, and finite or infinite series — revealing how binomial triangles, the golden ratio, and power sums interlock algebraically.

## Binomial Coefficients & Pascal's Identity

The binomial coefficient $binomial(n, k) = \frac{n!}{k! (n - k)!}$ counts $k$-element subsets of an $n$-element set and obeys Pascal's additive recurrence:

$$
binomial(n, k) = binomial(n - 1, k - 1) + binomial(n - 1, k)
$$

Sweep row $n$ and column $k$ below to inspect $binomial(n, k)$ and verify Pascal's rule live:

```math
n := slider(4..14, initial: 12, step: 1, label: 'Row n');
k := slider(1..4, initial: 3, step: 1, label: 'Column k')
```

```math
binomial(n, k)
```

```math
binomial(n - 1, k - 1) + binomial(n - 1, k)
```

At row $n$ = {{n}} and column $k$ = {{k}}, $binomial(n, k)$ = {{binomial(n, k)}} matches the sum of its two parents above in Pascal's triangle.

## The Golden Ratio & Binet's Fibonacci Formula

The Fibonacci recurrence `F(m) = F(m - 1) + F(m - 2)` has characteristic equation $\phi^2 - \phi - 1 = 0$, whose positive root is the **golden ratio** $\phi = \frac{1 + \sqrt{5}}{2}$:

```math
solve(phi^2 - phi - 1 = 0, phi)
```

**Binet's formula** expresses every integer Fibonacci number directly in terms of irrational powers of $\phi$ and its conjugate $\psi = \frac{1 - \sqrt{5}}{2}$:

$$
F_m = \frac{\phi^m - \psi^m}{\sqrt{5}}
$$

Sweep the index $m$ below to watch the irrational $\sqrt{5}$ terms cancel completely into exact integers:

```math
m := slider(1..15, initial: 10, step: 1, label: 'Fibonacci index m')
```

```math
binet := simplify(expand((((1 + sqrt(5)) / 2)^m - ((1 - sqrt(5)) / 2)^m) / sqrt(5)))
```

For $m$ = {{m}}, Binet's formula simplifies exactly to $F_m$ = {{binet}}.

## Faulhaber Power Sums & Nicomachus's Theorem

Finite sums of integer powers collapse to exact polynomials in the upper limit $N$. Compute the sums of first, second, and third powers symbolically:

```math
sum1 := sum(j, j, 1..N)
```

```math
sum(j^2, j, 1..N)
```

```math
sum3 := sum(j^3, j, 1..N)
```

```math
nicomachus := simplify(expand(sum3 - sum1^2))
```

By **Nicomachus's theorem**, the sum of the first $N$ cubes $\sum_{j=1}^{N} j^3$ = {{sum3}} equals the exact square of the triangular sum $\sum_{j=1}^{N} j$ = {{sum1}}, namely {{sum1^2}}.

## Geometric Series & Telescoping Products

When consecutive terms cancel pairwise, finite sums and products collapse to boundary evaluations, while convergent geometric series sum to exact fractions:

```math
sum(1 / 2^j, j, 0..infinity)
```

```math
sum(j * (j + 1), j, 1..N)
```

```math
partialFractions(1 / (j * (j + 1)), j)
```

```math
teleSum := sum(1 / (j * (j + 1)), j, 1..N)
```

```math
product((j + 1) / j, j, 1..N)
```
