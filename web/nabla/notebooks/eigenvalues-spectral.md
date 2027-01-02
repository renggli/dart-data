---
title: Eigenvalues & Spectral Geometry
description: Interactive 2×2 symmetric coupling, characteristic polynomials, unit-circle ellipse deformation, quadratic-form contours, and the Cayley-Hamilton theorem.
---

# Eigenvalues & Spectral Geometry

Every symmetric matrix $A$ acts geometrically by stretching space along mutually perpendicular **eigenvectors** by real scale factors called **eigenvalues** $\lambda_i$, which are the roots of the characteristic polynomial:

$$
p(\lambda) = \det(A - \lambda I)
$$

Because the determinant is the product of the eigenvalues and the trace is their sum, varying a single off-diagonal coupling parameter reveals how spectral splitting reshapes geometry and positive definiteness.

## Interactive 2×2 Symmetric Matrix Spectrum & Unit-Circle Image

Consider the symmetric family `A = [[5, k], [k, 2]]`. As the unit vector `(cos t, sin t)` sweeps the unit circle, $A$ maps it onto an ellipse whose semi-axis lengths equal $abs(\lambda_1)$ and $abs(\lambda_2)$ aligned along its perpendicular eigenvectors. Sweep the off-diagonal coupling $k$ below:

```math
k := slider(-4..4, initial: 2, step: 0.5, label: 'Off-diagonal coupling k')
```

```math
A := [[5, k], [k, 2]]
```

```math
characteristicPolynomial(A, lambda)
```

```math
eigenvalues(A)
```

Trace `trace(A)` = {{trace(A)}} (constant) and determinant $10 - k^2$ = {{determinant(A)}}. Watch the ellipse below tilt, stretch, and collapse onto a flat line segment right as $abs(k)$ crosses $\sqrt{10}$ (≈ `3.16`), where the determinant flips negative:

```math
plot(parametric([5 * cos(t) + k * sin(t), k * cos(t) + 2 * sin(t)], t, range: 0..2*pi), title: 'Image of the Unit Circle Under A(k)', height: 460)
```

## Quadratic Form Energy Contours

The symmetric matrix $A$ also defines the quadratic form $q(x, y) = 5 x^2 + 2 k x y + 2 y^2$. Sweep the cross-term coupling $k_q$: when both eigenvalues are positive ($abs(k_q) < \sqrt{10}$), level sets are nested ellipses forming a convex bowl; when one eigenvalue turns negative ($abs(k_q) > \sqrt{10}$), they split into hyperbolas forming an indefinite saddle:

```math
kQ := slider(-4..4, initial: 2, step: 0.5, label: 'Quadratic coupling k')
```

```math
plot(scalarField(5 * x^2 + 2 * kQ * x * y + 2 * y^2, [x, y]), x: -3..3, y: -3..3, title: 'Quadratic Form Contours q(x, y) = xᵀ A x', height: 460)
```

## Exact Inverse & the Cayley–Hamilton Theorem

Fix the canonical integer matrix `A₀ = [[5, 2], [2, 2]]` to inspect its exact rational inverse and verify the **Cayley–Hamilton theorem** — every square matrix satisfies its own characteristic polynomial `A₀² - trace(A₀)·A₀ + determinant(A₀)·I = 0`:

```math
A0 := [[5, 2], [2, 2]]
```

```math
invA0 := inverse(A0)
```

```math
A0 * invA0
```

```math
A0 * A0 - trace(A0) * A0 + determinant(A0) * [[1, 0], [0, 1]]
```
