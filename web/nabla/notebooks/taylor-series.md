---
title: Taylor Polynomials & Asymptotic Limits
description: Interactive Maclaurin approximations, semi-log truncation error decay, complex-pole radius of convergence, series products, and indeterminate limits.
---

# Taylor Polynomials & Asymptotic Limits

Smooth functions behave locally like polynomials whose coefficients match their derivatives at a single expansion point $x_0$:

$$
T_N(x) = \sum_{k=0}^{N} \frac{c_k}{k!} (x - x_0)^k
$$

where $c_k$ is the $k$-th derivative evaluated at $x_0$. Taylor approximations turn transcendental curves into explicit polynomials, quantify local truncation error, and decode indeterminate limits by exposing the leading nonzero term.

## Interactive Maclaurin Polynomial Explorer

Enter any smooth expression $f(x)$ and sweep the polynomial degree $N$ (`taylor(..., order: N + 1)` retains terms through $x^N$) to compare $f(x)$, the quadratic approximation $T_2(x)$, and $T_N(x)$:

```math
f := input(cos(x), label: 'Function f(x)');
deg := slider(4..10, default: 6, step: 2, label: 'Polynomial degree N')
```

```math
poly := taylor(f, x, order: deg + 1)
```

```math
plot(
  [
    layer(f, label: 'f(x)', color: '#3b82f6'),
    layer(taylor(f, x, order: 3), label: 'T₂(x)', dashed: true, color: '#94a3b8'),
    layer(poly, label: 'Tₙ(x)', color: '#ef4444')
  ],
  x,
  x: -3.2..3.2,
  y: -2..2,
  title: 'Maclaurin Approximations: f(x), T₂(x) & Tₙ(x)',
  height: 400
)
```

## Truncation Error on a Semi-Log Scale

Near $x = 0$, the remainder of a degree-$N$ Taylor polynomial shrinks like `O(|x|^(N + 1))`. Viewing the absolute error $abs(\cos(x) - T_N(x))$ on a semi-log vertical axis (`yScale: 'log'`) against the quadratic baseline makes the order-by-order collapse visible across decades:

```math
errDeg := slider(4..10, default: 6, step: 2, label: 'Comparison degree N')
```

```math
plot(
  [
    layer(abs(cos(x) - taylor(cos(x), x, order: 3)), label: '|cos(x) − T₂(x)|', dashed: true, color: '#94a3b8'),
    layer(abs(cos(x) - taylor(cos(x), x, order: errDeg + 1)), label: '|cos(x) − Tₙ(x)|', color: '#3b82f6')
  ],
  x,
  x: 0.3..2.5,
  yScale: 'log',
  yLabel: 'Absolute Error',
  title: 'Taylor Truncation Error (Semi-Log)',
  height: 360
)
```

## Radius of Convergence & Complex Poles

Even when a real function is infinitely smooth everywhere on the real line, its Taylor series can diverge past a finite radius of convergence. Consider the Witch of Agnesi $g(x) = \frac{1}{1 + x^2}$: although $g(x)$ has no real singularities, its complex poles at `z = ±i` sit at distance $1$ from the origin, restricting convergence strictly to $abs(x) < 1$. Raise degree $m$ below to watch the polynomial cling tightly inside `(-1, 1)` while exploding outside:

```math
m := slider(2..14, default: 8, step: 2, label: 'Polynomial degree m')
```

```math
plot(
  [
    layer(1 / (1 + x^2), label: '1 / (1 + x²)', color: '#3b82f6'),
    layer(taylor(1 / (1 + x^2), x, order: m + 1), label: 'Tₘ(x)', dashed: true, color: '#ef4444'),
    verticalLine(-1, label: 'x = −1', color: '#94a3b8'),
    verticalLine(1, label: 'x = +1', color: '#94a3b8')
  ],
  x,
  x: -1.4..1.4,
  y: -0.5..2,
  title: 'Radius of Convergence of 1 / (1 + x²) at |x| = 1',
  height: 380
)
```

## Series Multiplication & Indeterminate Limits

Symbolic `series` expands products of transcendental functions directly with explicit big-O truncation terms, immediately explaining indeterminate `0/0` limits:

```math
series(exp(x) * sin(x), x, order: 5)
```

```math
limit((exp(x) - 1 - x) / x^2, x, 0)
```

```math
limit((sin(x) - x) / x^3, x, 0)
```
