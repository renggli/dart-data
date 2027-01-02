---
title: Optimization, Critical Points & Convexity
description: Interactive tilted double-well potentials, symbolic critical points and convexity intervals, feasibility inequalities, and the 2D Rosenbrock banana valley.
---

# Optimization, Critical Points & Convexity

Finding minima of nonlinear objectives combines symbolic calculus (critical points satisfy $\frac{df}{dx} = 0$, and convexity holds wherever $\frac{d^2 f}{dx^2} > 0$) with numerical search algorithms (`minimize`) for non-convex multi-well and curved-valley landscapes.

## Interactive Asymmetric Double-Well Potential

Consider the quartic double-well energy landscape $f(x) = x^4 - 4 x^2 + c x$. At $c = 0$, the two wells are symmetric; tilting $c$ breaks symmetry so one well deepens into the global minimum while the other becomes a metastable local minimum. Sweep the tilt $c$ below to watch Brent's method track both minima live:

```math
c := slider(-2..2, initial: 1, step: 0.25, label: 'Asymmetry tilt c')
```

```math
f(x) := x^4 - 4 * x^2 + c * x;
minLeft := minimize(f(x), x, range: -3..0);
minRight := minimize(f(x), x, range: 0..3)
```

```math
plot(
  [
    vertical(-sqrt(2 / 3)..sqrt(2 / 3), color: '#f59e0b', opacity: 0.14, label: 'Non-convex barrier'),
    curve(f(x), label: 'f(x) = x⁴ − 4x² + c·x', color: '#3b82f6'),
    scatter([minLeft, minRight], label: 'Local minima', color: '#ef4444', size: 6)
  ],
  x: -2.5..2.5,
  y: -7..4,
  title: 'Asymmetric Double-Well Potential & Non-Convex Barrier',
  height: 380
)
```

At tilt $c$ = {{c}}, the left well reaches its minimum at {{minLeft}} and the right well reaches its minimum at {{minRight}}.

## Exact Critical Points, Convexity & Feasibility Inequalities

Fix the canonical asymmetric well $g(x) = x^4 - 4 x^2 + x$ to compute its exact critical points symbolically and solve for the regions where $g$ is strictly convex ($\frac{d^2 g}{dx^2} > 0$) alongside a rational feasibility inequality:

```math
g(x) := x^4 - 4 * x^2 + x
```

```math
solve(derivative(g(x), x) = 0, x)
```

```math
solve(derivative(g(x), x, order: 2) > 0, x)
```

```math
solve((x - 1) / (x + 2) >= 0, x)
```

Between the two inflection points `±√(2/3)` lies the shaded non-convex central barrier.

## The 2D Rosenbrock Banana Valley

In two dimensions, the classical **Rosenbrock function** $R(x, y) = (1 - x)^2 + b (y - x^2)^2$ bends its global minimum inside a narrow, parabolic banana-shaped valley where gradient descent zig-zags slowly. Because the canyon walls climb rapidly into the hundreds while the valley floor sits near zero, plotting the monotone log-transform $\ln(1 + R(x, y))$ preserves every level contour and critical point while making the curved valley crisp. Adjust steepness $b$ below:

```math
b := slider(5..40, initial: 20, step: 5, label: 'Valley steepness b')
```

```math
rosenbrock(x, y) := (1 - x)^2 + b * (y - x^2)^2
```

```math
plot(
  [
    scalarField(ln(1 + rosenbrock(x, y)), [x, y], colormap: 'viridis'),
    curve(x^2, x, dashed: true, color: '#f97316', label: 'Valley y = x²'),
    scatter([[1, 1]], color: '#ef4444', size: 6, label: 'Global minimum (1, 1)')
  ],
  x: -2..2,
  y: -1..3,
  title: 'Rosenbrock Valley Contours ln(1 + R(x, y))',
  height: 460
)
```

```math
plot3D(
  [
    surface(ln(1 + rosenbrock(x, y)), [x, y], colormap: 'viridis'),
    scatter3D([[1, 1, 0]], size: 6, color: '#ef4444', labels: ['Min (1, 1)'], label: 'Global minimum')
  ],
  x: -1.8..1.8,
  y: -0.5..2.5,
  title: 'Rosenbrock 3D Banana Landscape ln(1 + R(x, y))',
  height: 440
)
```

Verify symbolically that `(1, 1)` is a stationary point with strictly positive-definite Hessian for every $b > 0$:

```math
gradR := gradient(rosenbrock(x, y), [x, y]);
[substitute(gradR[0], x = 1, y = 1), substitute(gradR[1], x = 1, y = 1)]
```

```math
hessR := hessian(rosenbrock(x, y), [x, y]);
detAtMin := substitute(determinant(hessR), x = 1, y = 1)
```

At `(1, 1)`, the gradient vanishes identically and the Hessian determinant simplifies cleanly to $4 b$ = {{detAtMin}} `> 0`, proving `(1, 1)` is the unique strict global minimum regardless of how steep the curved canyon walls become.
