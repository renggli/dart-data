# Multivariable Calculus & Surfaces

Define a smooth two-variable Gaussian saddle potential $V(x, y)$ once and reuse it across symbolic operators and plots:

```math
V(x, y) := (x^2 - y^2) * exp(-(x^2 + y^2) / 4)
```

## Gradient, Hessian & Polar Jacobian

Compute the gradient vector field and Hessian matrix of second partial derivatives at `(x, y)`:

```math
gradient(V(x, y), [x, y])
```

```math
hessian(V(x, y), [x, y])
```

Verify the area element `r` of polar coordinates via the Jacobian determinant:

```math
det(jacobian([r * cos(theta), r * sin(theta)], [r, theta]))
```

```math
simplify(r[-1])
```

## 3D Surface, Scalar Heatmap & 3D Vector Field

Render the 3D potential surface alongside its contour heatmap and a rotational 3D curl field:

```math
plot3d(V(x, y), x, y, x: -3.5..3.5, y: -3.5..3.5, title: 'Gaussian Saddle Surface')
```

```math
heatmap(V(x, y), x, y, x: -3.5..3.5, y: -3.5..3.5, title: 'Potential Contours')
```

```math
vectorfield3d(-y, x, 0.25 * z, x, y, z, x: -2..2, y: -2..2, grid: 5, title: '3D Swirling Flow Field')
```

## Interactive Parametric Lissajous Projection

Vary integer harmonic frequencies $p$ and $q$ to morph the Lissajous knot:

```math
p := slider(1..7, default: 3, step: 1, label: 'x-frequency p');
q := slider(1..7, default: 4, step: 1, label: 'y-frequency q');
```

```math
parametric(sin(p * t), sin(q * t), t, t: 0..2*pi, title: 'Lissajous Curve')
```
