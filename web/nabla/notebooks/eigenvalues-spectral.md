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

Trace `trace(A)` = {{trace(A)}} (constant) and determinant $10 - k^2$ = {{determinant(A)}}. Comparing the deformed ellipse against the dashed unit circle shows how $A$ stretches and rotates space before collapsing onto a line right as $abs(k)$ crosses $\sqrt{10}$ (≈ `3.16`), where the determinant flips negative:

```math
plot(
  [
    circle(1, center: [0, 0], dashed: true, color: '#94a3b8', label: 'Unit circle'),
    parametric([5 * cos(t) + k * sin(t), k * cos(t) + 2 * sin(t)], t, range: 0..2*pi, color: '#3b82f6', label: 'Image A(x)')
  ],
  title: 'Unit Circle and Its Image Under A(k)',
  height: 460
)
```

## Quadratic Form Energy Contours & 3D Surface

The same symmetric matrix $A$ defines the quadratic form $q(x, y) = 5 x^2 + 2 k x y + 2 y^2$. When both eigenvalues are positive ($abs(k) < \sqrt{10}$), level sets are nested ellipses forming a positive-definite bowl strictly above $z = 0$; when one eigenvalue turns negative ($abs(k) > \sqrt{10}$), the surface drops through the zero plane into an indefinite hyperbolic saddle:

```math
plot(scalarField(5 * x^2 + 2 * k * x * y + 2 * y^2, [x, y]), x: -3..3, y: -3..3, title: 'Quadratic Form Contours q(x, y) = xᵀ A x', height: 460)
```

```math
plot3D(
  [
    surface(5 * x^2 + 2 * k * x * y + 2 * y^2, [x, y], colormap: 'coolwarm'),
    plane(z = 0, opacity: 0.28, color: '#94a3b8', label: 'Zero plane z = 0')
  ],
  x: -2..2,
  y: -2..2,
  z: -8..60,
  title: '3D Quadratic Form Surface vs. Zero Plane',
  height: 420
)
```

## Exact Inverse & the Cayley–Hamilton Theorem

Because `determinant(A) = 10 - k²` stays nonzero across every half-integer step of $k$, `inverse(A)` exists across the slider range, and $A$ always satisfies its own characteristic polynomial (**Cayley–Hamilton theorem**): `A² - trace(A)·A + determinant(A)·I = 0`.

```math
invA := inverse(A)
```

```math
A * invA
```

```math
A * A - trace(A) * A + determinant(A) * [[1, 0], [0, 1]]
```
