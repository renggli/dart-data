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
deg := slider(4..10, initial: 6, step: 2, label: 'Polynomial degree N')
```

```math
poly := taylor(f, x, order: deg + 1)
```

```math
plot(
  [
    curve(f, label: 'f(x)', color: '#3b82f6'),
    curve(taylor(f, x, order: 3), label: 'T₂(x)', dashed: true, color: '#94a3b8'),
    curve(poly, label: 'Tₙ(x)', color: '#ef4444')
  ],
  x: -3.2..3.2,
  y: -2..2,
  title: 'Maclaurin Approximations: f(x), T₂(x) & Tₙ(x)',
  height: 400
)
```

## Truncation Error on a Semi-Log Scale

Near $x = 0$, the remainder of a degree-$N$ Taylor polynomial shrinks like `O(|x|^(N + 1))`. Plotting the absolute errors for $T_2$, $T_4$, $T_6$, and $T_8$ together on a semi-log vertical axis (`yScale: 'log'`) exposes the order-by-order drop across decades:

```math
plot(
  [
    curve(abs(cos(x) - taylor(cos(x), x, order: 3)), label: '|cos(x) − T₂(x)|', dashed: true, color: '#94a3b8'),
    curve(abs(cos(x) - taylor(cos(x), x, order: 5)), label: '|cos(x) − T₄(x)|', color: '#f59e0b'),
    curve(abs(cos(x) - taylor(cos(x), x, order: 7)), label: '|cos(x) − T₆(x)|', color: '#10b981'),
    curve(abs(cos(x) - taylor(cos(x), x, order: 9)), label: '|cos(x) − T₈(x)|', color: '#3b82f6')
  ],
  x: 0.3..2.5,
  yScale: 'log',
  yLabel: 'Absolute Error',
  title: 'Taylor Truncation Error Across Orders (Semi-Log)',
  height: 380
)
```

## Radius of Convergence & Complex Poles

Even when a real function is infinitely smooth everywhere on the real line, its Taylor series can diverge past a finite radius of convergence. Consider the Witch of Agnesi $g(x) = \frac{1}{1 + x^2}$: although $g(x)$ has no real singularities, its complex poles at `z = ±i` sit at distance $1$ from the origin, restricting convergence to $abs(x) < 1$. Raise degree $m$ below to see the polynomial converge inside the shaded band `(-1, 1)` and diverge outside:

```math
m := slider(2..14, initial: 8, step: 2, label: 'Polynomial degree m')
```

```math
plot(
  [
    vertical(-1..1, color: '#10b981', opacity: 0.12, label: 'Convergent |x| < 1'),
    curve(1 / (1 + x^2), label: '1 / (1 + x²)', color: '#3b82f6'),
    curve(taylor(1 / (1 + x^2), x, order: m + 1), label: 'Tₘ(x)', dashed: true, color: '#ef4444')
  ],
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
