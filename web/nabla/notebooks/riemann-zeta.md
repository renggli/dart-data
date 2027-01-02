---
title: The Riemann Zeta Function
description: Basel values, analytic continuation, infinite series and Mellin integrals, interactive critical-strip spirals, and domain coloring of non-trivial zeros.
---

# The Riemann Zeta Function

For $s > 1$, the Riemann zeta function is defined by the Dirichlet series:

$$
\zeta(s) = \sum_{n=1}^{\infty} \frac{1}{n^s}
$$

It extends meromorphically across the complex plane with a single simple pole at $s = 1$.

## The Basel Problem & Even Integers

Euler proved that all even positive integers evaluate to rational multiples of powers of $\pi$, whereas odd integers such as Apéry's constant $\zeta(3)$ have no known closed form in $\pi$ and are evaluated numerically:

```math
zeta(2)
```

| Argument | Exact Value | Numeric |
| --- | --- | --- |
| $\zeta(2)$ | {{zeta(2)}} | {{approximate(zeta(2))}} |
| $\zeta(3)$ | — | {{approximate(zeta(3))}} |
| $\zeta(4)$ | {{zeta(4)}} | {{approximate(zeta(4))}} |
| $\zeta(6)$ | {{zeta(6)}} | {{approximate(zeta(6))}} |
| $\zeta(8)$ | {{zeta(8)}} | {{approximate(zeta(8))}} |

## Analytic Continuation & Trivial Zeros

Across Riemann's functional equation, negative integers map to rational Bernoulli values and vanish at every negative even integer:

```math
zeta(-1)
```

| Argument | Value | Role |
| --- | --- | --- |
| $\zeta(0)$ | {{zeta(0)}} | Continuation at the origin |
| $\zeta(-1)$ | {{zeta(-1)}} | Regularized sum `1 + 2 + 3 + 4 + …` |
| $\zeta(-2)$ | {{zeta(-2)}} | First trivial zero |
| $\zeta(-3)$ | {{zeta(-3)}} | Bernoulli value $-B_4 / 4$ |
| $\zeta(-5)$ | {{zeta(-5)}} | Bernoulli value $-B_6 / 6$ |

## Infinite Series, Mellin Integral & Numerical Verification

Define the Bose–Einstein integrand $bose(x) = \frac{x}{e^x - 1}$ once so Dirichlet summation and Mellin integration both agree with $\zeta(2)$ = {{zeta(2)}} and $\zeta(4)$ = {{zeta(4)}}:

```math
bose(x) := x / (exp(x) - 1)
```

```math
sum(1 / n^2, n, 1..infinity)
```

```math
sum(1 / n^4, n, 1..infinity)
```

```math
integrate(bose(x), x, 0..infinity)
```

```math
numericIntegrate(bose(x), x, 0.0001..25)
```

## Parametric Spirals Along the Critical Strip

Sweep $\sigma$ across the critical strip `[0, 1]` (defaulting to the critical line `Re(s) = 1/2`) to watch the trajectory `(Re ζ(σ + it), Im ζ(σ + it))` spiral through the complex plane. Along `Re(s) = 1/2`, every loop passing through the origin marks a non-trivial zero of the Riemann hypothesis:

```math
sigma := slider(0..1, initial: 0.5, step: 0.01, label: 'Real part σ')
```

```math
plot(
  [
    parametric([re(zeta(sigma + i*t)), im(zeta(sigma + i*t))], t, range: 0..34, color: '#3b82f6', label: 'ζ(σ + it)'),
    scatter([[0, 0]], color: '#ef4444', size: 6, label: 'Origin (zeros)')
  ],
  title: 'ζ(σ + it) Critical-Strip Spiral (t: 0..34)',
  height: 560
)
```

Plotting the real part, imaginary part, and modulus against $t$ pinpoints the simultaneous zero crossings at $t$ ≈ 14.135, 21.022, 25.011, and 30.425 when $\sigma = 0.5$:

```math
plot(
  [
    curve(re(zeta(sigma + i*t)), label: 'Re ζ(σ + it)', color: '#3b82f6'),
    curve(im(zeta(sigma + i*t)), label: 'Im ζ(σ + it)', color: '#10b981'),
    curve(abs(zeta(sigma + i*t)), label: '|ζ(σ + it)|', color: '#f59e0b'),
    scatter([[14.1347, 0], [21.0220, 0], [25.0109, 0], [30.4249, 0]], label: 'Non-trivial zeros', color: '#ef4444')
  ],
  x: 0..34,
  title: 'Re, Im & |ζ(σ + it)| Along Re(s) = σ',
  height: 400
)
```

## Complex Plane & the Critical Strip

In domain coloring (hue encodes phase angle $arg(\zeta(z))$, brightness encodes modulus $abs(\zeta(z))$, and contour rings mark powers of $2$), zeros appear as counterclockwise rainbow vortices around black points (including the trivial zeros at negative even integers and the first three non-trivial zeros along `Re(z) = 1/2`), while the simple pole at $z = 1$ appears bright white:

```math
plot(
  [
    complex(zeta(z), z),
    vertical(0.5, color: '#94a3b8', label: 'Critical line Re(z) = 1/2')
  ],
  x: -6..4,
  y: -26..26,
  title: 'Complex Domain Coloring of ζ(z)',
  height: 600
)
```

Verify the first two non-trivial zeros numerically:

```math
zeta(0.5 + 14.1347251417*i)
```

```math
zeta(0.5 + 21.0220396388*i)
```

## 3D Analytic Modulus Landscape

View the modulus landscape $abs(\zeta(z))$ colored by phase angle across the pole and critical strip:

```math
plot3D(complex3D(zeta(z), z), x: -3..3, y: -16..16, title: 'Analytic Landscape |ζ(z)|', height: 400)
```
