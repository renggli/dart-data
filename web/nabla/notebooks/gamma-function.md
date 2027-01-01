---
title: The Gamma Function & Factorial Continuation
description: Half-integer values, interactive Beta identities, Stirling's asymptotic error on a semi-log scale, and 2D/3D complex pole landscapes.
---

# The Gamma Function & Factorial Continuation

Leonhard Euler extended the discrete factorial $n!$ to all real and complex numbers (except non-positive integers) through the improper integral:

$$
gamma(z) = \int_0^{\infty} t^{z - 1} e^{-t} \, dt
$$

Integration by parts yields the defining recurrence $gamma(z + 1) = z * gamma(z)$, so $gamma(n + 1) = n!$ for every non-negative integer $n$.

## Exact Integer & Half-Integer Values

While integer arguments recover factorials, half-integer arguments connect directly to $\sqrt{\pi}$ via the Gaussian integral $gamma(1/2) = \sqrt{\pi}$:

```math
gamma(5/2)
```

| Expression | Exact Value | Numeric |
| --- | --- | --- |
| $gamma(5) = 4!$ | {{gamma(5)}} | {{approximate(gamma(5))}} |
| $gamma(1/2)$ | {{gamma(1/2)}} | {{approximate(gamma(1/2))}} |
| $gamma(3/2)$ | {{gamma(3/2)}} | {{approximate(gamma(3/2))}} |
| $gamma(5/2)$ | {{gamma(5/2)}} | {{approximate(gamma(5/2))}} |
| $gamma(1/3)$ | — | {{approximate(gamma(1/3))}} |

## Euler's Reflection Formula & the Beta Function

Two gamma values symmetrically placed around $1/2$ satisfy Euler's reflection identity $gamma(z) * gamma(1 - z) = \frac{\pi}{\sin(\pi z)}$. Meanwhile, Euler's Beta function links gamma ratios directly to the integral $\int_0^1 t^{a - 1} (1 - t)^{b - 1} \, dt$:

$$
beta(a, b) = \frac{gamma(a) \cdot gamma(b)}{gamma(a + b)}
$$

Sweep positive integers $a$ and $b$ below to verify the exact identity live:

```math
a := slider(1..6, initial: 3, step: 1, label: 'Parameter a');
b := slider(1..6, initial: 4, step: 1, label: 'Parameter b')
```

```math
beta(a, b)
```

```math
gamma(a) * gamma(b) / gamma(a + b)
```

For $a$ = {{a}} and $b$ = {{b}}, both sides evaluate identically to {{beta(a, b)}}.

## Stirling's Asymptotic Approximation

Because $x!$ grows super-exponentially, comparing $\ln(\Gamma(x + 1))$ against Stirling's formula makes the asymptotic match transparent:

```math
stirling(x) := x * ln(x) - x + 1/2 * ln(2 * pi * x)
```

```math
plot(
  [
    layer(ln(gamma(x + 1)), label: 'ln Γ(x + 1)', color: '#3b82f6'),
    layer(stirling(x), label: 'Stirling S(x)', dashed: true, color: '#f59e0b')
  ],
  x,
  x: 1..12,
  title: 'Log-Factorial ln Γ(x + 1) vs. Stirling Approximation',
  height: 380
)
```

Plotting the absolute error on a semi-log vertical axis (`yScale: 'log'`) reveals how rapidly Stirling's approximation converges as $x$ grows:

```math
plot(abs(ln(gamma(x + 1)) - stirling(x)), x, x: 1..12, yScale: 'log', yLabel: 'Absolute Error', title: 'Stirling Log-Error |ln Γ(x + 1) − S(x)| (Semi-Log)', height: 360)
```

## Complex Plane: Simple Poles & Zero-Free Continuation

Across the complex plane, $gamma(z)$ has simple poles at every non-positive integer `z = 0, -1, -2, -3, ...` (visible as bright white flares in domain coloring, where hue shows phase angle and brightness shows magnitude) and **never vanishes anywhere** — so not a single black phase vortex appears in the entire plane:

```math
plotComplex(gamma(z), z, real: -4.5..4.5, imaginary: -4..4, title: 'Complex Domain Coloring of Γ(z)', height: 550)
```

## 3D Analytic Modulus Landscape

In 3D, the modulus landscape $abs(gamma(z))$ rises into a wall of sharp peaks along the negative real integers while decaying smoothly into the imaginary directions:

```math
plotComplex3D(gamma(z), z, real: -3.5..3.5, imaginary: -3..3, title: 'Analytic Landscape |Γ(z)|', height: 420)
```
