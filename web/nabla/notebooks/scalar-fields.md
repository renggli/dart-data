---
title: Scalar Fields, Gradients & Curvature
description: 3D Gaussian saddle surface, contour heatmaps, interactive cross-sectional slices, steepest-ascent gradient fields, and Hessian critical-point classification.
---

# Scalar Fields, Gradients & Curvature

A smooth two-variable scalar field $V(x, y)$ defines a topographic landscape whose local geometry is governed by its first-order **gradient** $\nabla V$ (direction of steepest ascent) and its second-order **Hessian** matrix $H$ (principal curvatures distinguishing peaks, valleys, and saddles).

## The Gaussian Saddle Landscape & Interactive Slice

Define the localized potential $V(x, y) = (x^2 - y^2) e^{-(x^2 + y^2) / 4}$ and slice it along a horizontal plane $y = y_0$. Drag $y_0$ from $0$ toward ±2 to watch the translucent cutting plane and highlighted 3D cross-section shift from a twin-peak saddle profile into a deep central valley:

```math
V(x, y) := (x^2 - y^2) * exp(-(x^2 + y^2) / 4)
```

```math
y0 := slider(-3..3, initial: 0, step: 0.2, label: 'Slice coordinate y₀')
```

```math
plot3D(
  [
    surface(V(x, y), [x, y], colormap: 'viridis'),
    plane(y = y0, opacity: 0.3, color: '#3b82f6', label: 'Slice plane y = y₀'),
    parametric3D([x, y0, V(x, y0)], x, range: -3.5..3.5, color: '#ef4444', width: 3.5, label: 'Cross-section')
  ],
  x: -3.5..3.5,
  y: -3.5..3.5,
  title: '3D Gaussian Saddle Surface Sliced by y = y₀',
  height: 440
)
```

```math
plot(V(x, y0), x: -4..4, y: -1.6..1.6, title: '2D Cross-Section Profile V(x, y₀)', height: 360)
```

## Level Contours, Gradient Field & Critical Points

Compute the symbolic gradient $\nabla V$ and overlay it directly onto the level-contour heatmap alongside the slice line $y = y_0$ and the five critical points:

```math
gradV := gradient(V(x, y), [x, y])
```

```math
plot(
  [
    scalarField(V(x, y), [x, y], colormap: 'viridis'),
    vectorField([gradV[0], gradV[1]], [x, y], grid: 14, color: '#ffffff', opacity: 0.85, label: 'Gradient ∇V'),
    horizontal(y0, color: '#3b82f6', label: 'Slice y = y₀'),
    scatter([[2, 0], [-2, 0]], color: '#ef4444', size: 6, label: 'Peaks (±2, 0)'),
    scatter([[0, 2], [0, -2]], color: '#38bdf8', size: 6, label: 'Valleys (0, ±2)'),
    scatter([[0, 0]], color: '#f59e0b', size: 6, label: 'Saddle (0, 0)')
  ],
  x: -3.5..3.5,
  y: -3.5..3.5,
  title: 'Level Contours, Steepest-Ascent Gradient ∇V & Critical Points',
  height: 480
)
```

Every gradient arrow crosses the level contours at right angles, streaming away from the valleys at `(0, ±2)`, sweeping past the saddle at `(0, 0)`, and converging onto the twin peaks at `(±2, 0)`.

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
