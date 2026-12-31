# Scalar Fields, Gradients & Curvature

A smooth two-variable scalar field $V(x, y)$ defines a topographic landscape whose local geometry is governed by its first-order **gradient** `∇V` (direction of steepest ascent) and its second-order **Hessian** matrix $H$ (principal curvatures distinguishing peaks, valleys, and saddles).

## 1. The Gaussian Saddle Landscape

Define the smooth localized potential $V(x, y) = (x^2 - y^2) * exp(-(x^2 + y^2) / 4)$ once and inspect it as both a 3D surface and a 2D contour heatmap:

```math
V(x, y) := (x^2 - y^2) * exp(-(x^2 + y^2) / 4)
```

```math
plot3d(V(x, y), x, y, x: -3.5..3.5, y: -3.5..3.5, title: '3D Gaussian Saddle Surface V(x, y)', height: 420)
```

```math
heatmap(V(x, y), x, y, x: -3.5..3.5, y: -3.5..3.5, title: 'Level Contours of V(x, y)', height: 460)
```

The surface rises to twin symmetric peaks along the $x$-axis, plunges into twin valleys along the $y$-axis, and meets at a classic mountain-pass saddle at the origin `(0, 0)`.

## 2. Interactive Cross-Sectional Slices

Slice the surface along a horizontal line $y = y_0$ directly above the 1D profile plot. Drag $y_0$ from $0$ toward `±2` to watch the profile shift from a symmetric double-hill curve with a central minimum at $x = 0$ into a deep central valley:

```math
y0 := slider(-3..3, default: 0, step: 0.2, label: 'slice coordinate y₀')
```

```math
plot(V(x, y0), x, x: -4..4, y: -1.6..1.6, title: 'Cross-Section V(x, y₀) Along y = y₀', height: 340)
```

## 3. Gradient Vector Field & Steepest Ascent

Compute the symbolic gradient `∇V = (∂V/∂x, ∂V/∂y)` and plot it directly as a 2D vector field:

```math
gradV := gradient(V(x, y), [x, y])
```

```math
vectorfield(gradV[0], gradV[1], x, y, x: -3.5..3.5, y: -3.5..3.5, title: 'Gradient Field ∇V (Steepest Ascent)', height: 460)
```

Every arrow crosses the level contours of $V$ at right angles, streaming away from the valleys at `(0, ±2)`, sweeping past the saddle at `(0, 0)`, and converging directly onto the peaks at `(±2, 0)`.

## 4. Hessian Matrix, Laplacian & Second-Derivative Test

Compute the Hessian matrix of second partial derivatives and the Laplacian `ΔV = ∂²V/∂x² + ∂²V/∂y²`:

```math
H := hessian(V(x, y), [x, y])
```

```math
lapV := laplacian(V(x, y), [x, y])
```

Evaluate the Hessian determinant `det(H)` at the origin `(0, 0)` and at the peak `(2, 0)` by substituting coordinates:

```math
detH := simplify(det(H))
```

```math
detOrigin := subs(detH, x = 0, y = 0)
```

```math
detPeak := subs(detH, x = 2, y = 0)
```

```math
lapPeak := subs(lapV, x = 2, y = 0)
```

At `(0, 0)`, `det(H)` = {{detOrigin}} `< 0`, confirming a **saddle point** where upward curvature along $x$ meets downward curvature along $y$. At `(2, 0)`, `det(H)` = {{detPeak}} `> 0` with negative Laplacian (trace of the Hessian) {{lapPeak}} `< 0`, confirming a **strict local maximum**.
