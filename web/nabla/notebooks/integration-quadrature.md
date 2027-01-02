---
title: Symbolic Integration & Numerical Quadrature
description: Antiderivatives, partial fractions, definite signed areas, interactive Gaussian integral truncation convergence, and damped oscillatory improper integrals.
---

# Symbolic Integration & Numerical Quadrature

Integration reverses differentiation to accumulate area, probability mass, and physical flux. While symbolic algorithms (`integrate`) compute exact closed-form antiderivatives via partial fractions, substitution, and integration by parts, adaptive numerical quadrature (`numericIntegrate`) delivers high-precision estimates even when no elementary antiderivative exists.

## Antiderivatives & the Fundamental Theorem

Integration by parts evaluates products of polynomials and exponentials exactly. Compute an indefinite antiderivative and verify by differentiation that $\frac{dF}{dx}$ recovers the original integrand:

```math
F := integrate(x^2 * exp(-x), x)
```

```math
recovered := simplify(expand(derivative(F, x)))
```

For rational functions with reducible denominators, partial-fraction decomposition (`partialFractions`) splits the integrand into elementary logarithms:

```math
partialFractions(1 / (x^2 - 1), x)
```

```math
integrate(1 / (x^2 - 1), x)
```

## Definite Integrals & Signed Area

Compare the exact definite integral $\int_0^{\pi} x \sin(x) \, dx$ against adaptive numerical quadrature over `[0, π]`:

```math
integrate(x * sin(x), x, 0..pi)
```

```math
numericIntegrate(x * sin(x), x, 0..pi)
```

```math
plot(curve(x * sin(x), x, label: 'x·sin(x)', fill: true, color: '#3b82f6'), x: 0..pi, title: 'Area Under x·sin(x) on [0, π]', height: 360)
```

## The Gaussian Integral & Finite-Window Convergence

The Gaussian bell $g(x) = e^{-a x^2}$ has no elementary antiderivative, yet its improper integral over the entire real line evaluates cleanly to:

$$
\int_{-\infty}^{\infty} e^{-a x^2} \, dx = \sqrt{\frac{\pi}{a}}
$$

Verify the standard $a = 1$ improper integral symbolically:

```math
integrate(exp(-x^2), x, -infinity..infinity)
```

Vary the decay rate $a$ and symmetric truncation window `[-L, L]` below to watch the shaded integration band expand across the fixed horizontal domain and saturate the exact total area $\sqrt{\frac{\pi}{a}}$:

```math
a := slider(0.25..3, initial: 1, step: 0.25, label: 'Width parameter a');
L := slider(0.5..4.5, initial: 2.5, step: 0.25, label: 'Truncation window L')
```

```math
plot(
  [
    vertical(-L..L, color: '#3b82f6', opacity: 0.16, label: 'Window [−L, L]'),
    curve(exp(-a * x^2), label: 'e⁻ᵃˣ²', fill: true, color: '#3b82f6')
  ],
  x: -5..5,
  y: 0..1.1,
  title: 'Gaussian Bell Curve & Shaded Integration Window [−L, L]',
  height: 360
)
```

Over `[-L, L]` with $L$ = {{L}}, adaptive quadrature captures {{numericIntegrate(exp(-a * x^2), x, -L..L)}} compared to the infinite-line limit $\sqrt{\frac{\pi}{a}}$ ≈ {{approximate(sqrt(pi / a))}}.

## Damped Oscillatory Improper Integrals

Exponentially damped waves converge absolutely on `[0, ∞)` despite oscillating infinitely many times between positive and negative lobes:

```math
integrate(exp(-x) * sin(x), x, 0..infinity)
```

```math
numericIntegrate(exp(-x) * sin(x), x, 0..20)
```
