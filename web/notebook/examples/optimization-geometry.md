# Optimization, Root Finding & Curves

Combine symbolic differentiation with high-precision numerical solvers across 1D and 2D problems.

## Symbolic Extrema & Numerical Minimization

Analyze the quartic double-well potential $f(x) = x^4 - 4 * x^2 + x$:

```math
f(x) := x^4 - 4 * x^2 + x
```

```math
solve(diff(f(x), x) = 0, x)
```

Locate the global minimum numerically with Brent's method on `-3..0`, and plot the double-well landscape:

```math
nminimize(f(x), x, range: -3..0)
```

```math
plot(f(x), x, x: -2.5..2.5, title: 'Asymmetric Double-Well Potential')
```

## Convexity Regions & Symbolic Inequalities

Determine the exact intervals where the double-well potential is strictly convex ($\frac{d^2 f}{dx^2} > 0$) and solve a rational feasibility inequality directly with `solve`:

```math
solve(diff(f(x), x, order: 2) > 0, x)
```

```math
solve((x - 1) / (x + 2) >= 0, x)
```

Piecewise constraint penalties such as the hinge loss are typeset natively with LaTeX `cases`:

$$
h(x) = \begin{cases} 0 & x \le 1 \\ x - 1 & x > 1 \end{cases}
$$

## Transcendental Roots & Nonlinear Systems

Solve the classic fixed-point equation $cos(x) = x$ and intersect a circle with a hyperbola via multivariate Newton-Raphson:

```math
nsolve(cos(x) = x, x, range: 0..1)
```

```math
nsolvesystem([x^2 + y^2 - 5, x * y - 2], [x, y], [2, 1])
```

```math
nderivative(exp(sin(x)), x, 0)
```

## Interactive Epicycloid Curve & Rosenbrock Contours

Vary the radius ratio $k$ to generate $(k - 1)$-cusped epicycloids alongside the classical curved valley of the Rosenbrock function:

```math
k := slider(2..8, default: 4, step: 1, label: 'epicycloid ratio k')
```

```math
parametric(k * cos(t) - cos(k * t), k * sin(t) - sin(k * t), t, t: 0..2*pi, title: 'Epicycloid Curve')
```

```math
rosenbrock(x, y) := (1 - x)^2 + 20 * (y - x^2)^2
```

```math
heatmap(rosenbrock(x, y), x, y, x: -2..2, y: -1..3, title: 'Rosenbrock Valley Heatmap')
```
