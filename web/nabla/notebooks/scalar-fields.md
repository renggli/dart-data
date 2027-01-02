---
title: Scalar Fields, Gradients & Curvature
description: 3D Gaussian saddle surface, contour heatmaps, interactive cross-sectional slices, steepest-ascent gradient fields, and Hessian critical-point classification.
---

# Scalar Fields, Gradients & Curvature

A smooth two-variable scalar field $V(x, y)$ defines a topographic landscape whose local geometry is governed by its first-order **gradient** $\nabla V$ (direction of steepest ascent) and its second-order **Hessian** matrix $H$ (principal curvatures distinguishing peaks, valleys, and saddles).

## The Gaussian Saddle Landscape

Define the smooth localized potential $V(x, y) = (x^2 - y^2) e^{-(x^2 + y^2) / 4}$ once and inspect it as both a 3D surface and a 2D contour heatmap:

```math
V(x, y) := (x^2 - y^2) * exp(-(x^2 + y^2) / 4)
```

```math
plot3D(V(x, y), x, y, x: -3.5..3.5, y: -3.5..3.5, title: '3D Gaussian Saddle Surface V(x, y)', height: 420)
```

```math
plot(scalarField(V(x, y), [x, y]), x: -3.5..3.5, y: -3.5..3.5, title: 'Level Contours of V(x, y)', height: 460)
```

The surface rises to twin symmetric peaks along the $x$-axis, plunges into twin valleys along the $y$-axis, and meets at a mountain-pass saddle at the origin `(0, 0)`.

## Interactive Cross-Sectional Slices

Slice the surface along a horizontal line $y = y_0$. Drag $y_0$ from $0$ toward ±2 to watch the profile shift from a symmetric double-hill curve with a central minimum at $x = 0$ into a deep central valley:

```math
y0 := slider(-3..3, initial: 0, step: 0.2, label: 'Slice coordinate y₀')
```

```math
plot(V(x, y0), x, x: -4..4, y: -1.6..1.6, title: 'Cross-Section V(x, y₀) Along y = y₀', height: 360)
```

## Gradient Vector Field & Steepest Ascent

Compute the symbolic gradient $\nabla V$ and plot it directly as a 2D vector field:

```math
gradV := gradient(V(x, y), [x, y])
```

```math
plot(vectorField([gradV[0], gradV[1]], [x, y]), x: -3.5..3.5, y: -3.5..3.5, title: 'Gradient Field ∇V (Steepest Ascent)', height: 460)
```

Every arrow crosses the level contours of $V$ at right angles, streaming away from the valleys at `(0, ±2)`, sweeping past the saddle at `(0, 0)`, and converging onto the peaks at `(±2, 0)`.

## Hessian Matrix, Laplacian & Second-Derivative Test

Compute the Hessian matrix $H$ of second partial derivatives, the Laplacian $\Delta V$, and the simplified determinant $\det(H)$:

```math
H := hessian(V(x, y), [x, y])
```

```math
lapV := laplacian(V(x, y), [x, y])
```

```math
detH := simplify(determinant(H))
```

```math
detOrigin := substitute(detH, x = 0, y = 0)
```

| Critical Point | $\det(H)$ | $\Delta V$ | Classification |
| --- | --- | --- | --- |
| `(0, 0)` | {{detOrigin}} | {{substitute(lapV, x = 0, y = 0)}} | Saddle point ($\det(H) < 0$) |
| `(2, 0)` | {{substitute(detH, x = 2, y = 0)}} | {{substitute(lapV, x = 2, y = 0)}} | Strict local maximum ($\det(H) > 0$, $\Delta V < 0$) |
| `(0, 2)` | {{substitute(detH, x = 0, y = 2)}} | {{substitute(lapV, x = 0, y = 2)}} | Strict local minimum ($\det(H) > 0$, $\Delta V > 0$) |
