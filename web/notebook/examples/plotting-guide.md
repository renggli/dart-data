# Plotting & Visualization Guide

Every chart in the notebook is interactive, resizable, and exportable. This guide walks through all 12 plotting commands — from 1D function curves and statistical charts to ODE trajectories, 2D/3D vector fields, surfaces, and complex domain coloring — along with their shared layout options and interactive controls.

- **2D navigation**: drag to pan, scroll to zoom, and hover to probe exact coordinates on curves, fields, and complex plots.
- **3D navigation**: drag to orbit around the scene and scroll to zoom in or out.
- **Context menu**: right-click (or long-press on touch) any plot to zoom in/out, reset the view, or download a PNG snapshot.
- **Height resizing**: drag the bottom handle of any plot to resize it vertically (double-click the handle to restore its default height), or set `height:` explicitly in code.
- **SVG export**: exporting a notebook to standalone HTML embeds every plot as crisp inline SVG.

## 1. 1D Function Plots & Logarithmic Axes (`plot`)

Pass a single expression or a list `[f, g, ...]` to overlay multiple curves. Use `x:` and `y:` ranges to set the initial viewport, `grid:` to toggle background grid lines, and `height:` to control vertical size:

```math
freq := slider(1..5, default: 2, step: 0.5, label: 'frequency');
showGrid := toggle(true, label: 'grid');
```

```math
plot([sin(freq * x), cos(freq * x), sin(freq * x) * exp(-0.3 * abs(x))], x, x: -2*pi..2*pi, y: -1.3..1.3, grid: showGrid, title: 'Multi-Curve Overlay with Explicit Bounds', height: 380)
```

For exponentially decaying or rapidly spanning quantities, switch either axis to a logarithmic scale with `xscale: 'log'` or `yscale: 'log'` (values must stay strictly positive on the plotted interval). Exponential decay becomes a straight line whose slope equals the decay rate:

```math
plot([exp(-x), exp(-2 * x)], x, x: 0..6, yscale: 'log', title: 'Semi-Log Decay (yscale: log)', height: 360)
```

## 2. Parametric & Polar Curves (`parametric`, `polarplot`)

`parametric(x(t), y(t), t, t: a..b)` traces arbitrary 2D curves that cannot be written as $y = f(x)$, such as closed loops and Lissajous figures:

```math
ky := slider(1..5, default: 3, step: 1, label: 'vertical ratio')
```

```math
parametric(sin(2 * t + pi / 4), sin(ky * t), t, t: 0..2*pi, title: 'Parametric Lissajous Curve', height: 480)
```

`polarplot(r(theta), theta, t: a..b)` interprets the expression as radius $r$ as a function of angle `θ` and converts it internally to `(r cos θ, r sin θ)`:

```math
ecc := slider(0.4..1.8, default: 1.0, step: 0.2, label: 'eccentricity a')
```

```math
polarplot(1 + ecc * cos(theta), theta, t: 0..2*pi, title: 'Polar Curve r(θ) = 1 + a cos(θ)', height: 480)
```

## 3. Statistical Data Plots (`scatter`, `histogram`)

`scatter(xs, ys)` plots paired numeric sequences and supports both linear and logarithmic axes. Plotting the eight planets' orbital semi-major axis (AU) against their orbital period (years) on log–log axes reveals Kepler's Third Law ($T^2 = a^3$) as a straight line of slope $3/2$:

```math
orbitA := [0.387, 0.723, 1.0, 1.524, 5.204, 9.583, 19.201, 30.047];
orbitT := [0.241, 0.615, 1.0, 1.881, 11.862, 29.457, 84.021, 164.8];
```

```math
scatter(orbitA, orbitT, xscale: 'log', yscale: 'log', title: 'Log-Log Scatter: Planetary Orbits (AU vs. Years)', height: 380)
```

`histogram(data, bins: k)` groups a numeric sequence into $k$ equal-width frequency bins. Adjust `bins` to balance coarse smoothing against revealing a bimodal distribution:

```math
samples := [1.2, 1.5, 1.7, 1.8, 1.9, 2.0, 2.0, 2.1, 2.2, 2.3, 2.5, 2.8, 5.1, 5.4, 5.6, 5.7, 5.8, 5.9, 6.0, 6.0, 6.1, 6.2, 6.4, 6.7];
numBins := slider(4..16, default: 8, step: 2, label: 'bins');
```

```math
histogram(samples, bins: numBins, title: 'Frequency Histogram with Adjustable Binning', height: 360)
```

## 4. Differential Equations & 2D Vector Fields (`ode`, `vectorfield`)

`ode(rhs, y, t, y0: v, t: a..b, method: ...)` integrates a first-order ordinary differential equation $\frac{dy}{dt} = f(t, y)$ numerically. Choose between explicit solvers (`'dormandPrince45'`, `'rk4'`) and implicit stiff solvers (`'bdf2'`, `'radau5'`):

```math
initY := slider(0.1..1.8, default: 0.2, step: 0.1, label: 'initial y₀');
odeMethod := select(['dormandPrince45', 'rk4', 'bdf2', 'radau5'], default: 0, label: 'solver');
```

```math
ode(y * (1 - y), y, t, y0: initY, t: 0..8, method: odeMethod, title: 'Logistic ODE Trajectory dy/dt = y(1 − y)', height: 360)
```

`vectorfield(u, v, x, y, x: ..., y: ..., grid: n)` draws arrows representing a 2D vector field `(u(x, y), v(x, y))` across an `n × n` lattice. Here the field swirls counterclockwise while spiraling inward toward the origin:

```math
vfGrid := slider(10..24, default: 16, step: 2, label: 'arrow density')
```

```math
vectorfield(-y - 0.25 * x, x - 0.25 * y, x, y, x: -3..3, y: -3..3, grid: vfGrid, title: '2D Vector Field (Inward Spiral Flow)', height: 460)
```

## 5. Scalar Heatmaps & 3D Surfaces (`heatmap`, `plot3d`)

Both `heatmap` and `plot3d` visualize a scalar function of two variables $z = g(x, y)$ — the first as a top-down color map with contour lines, and the second as an interactive rotatable surface mesh:

```math
g(x, y) := sin(x) * cos(y) * exp(-(x^2 + y^2) / 10)
```

```math
heatmap(g(x, y), x, y, x: -pi..pi, y: -pi..pi, grid: 72, title: '2D Scalar Heatmap & Contours', height: 460)
```

Increase `grid` to refine the surface mesh smoothness (higher grids add triangles at the cost of extra rendering work):

```math
meshN := slider(24..64, default: 44, step: 8, label: 'surface grid')
```

```math
plot3d(g(x, y), x, y, x: -pi..pi, y: -pi..pi, grid: meshN, title: '3D Surface Plot (Drag to Orbit)', height: 420)
```

## 6. 3D Vector Fields (`vectorfield3d`)

`vectorfield3d(vx, vy, vz, x, y, z, ...)` samples a 3D vector field on a cubic `grid × grid × grid` lattice. Drag to orbit around the helical flow and vary the vertical drift component:

```math
vzPitch := slider(-1..1, default: 0.5, step: 0.25, label: 'vertical drift')
```

```math
vectorfield3d(-y, x, vzPitch, x, y, z, x: -2..2, y: -2..2, z: -2..2, grid: 5, title: '3D Helical Vector Field', height: 420)
```

## 7. Complex Domain Coloring & 3D Landscapes (`plotcomplex`, `plotcomplex3d`)

A complex function maps 2D inputs to 2D outputs, so `plotcomplex` encodes the output at each point $z$ using color: **hue** shows the phase angle $arg(f(z))$ on a perceptually uniform color wheel, **brightness** shows the magnitude $abs(f(z))$ (black at zeros, white at poles), and **contour rings** mark powers of $2$ (`…, 1/2, 1, 2, 4, …`). Below, observe the simple zero at $z = +1$ (dark, counterclockwise rainbow) opposite the simple pole at $z = -1$ (bright white, clockwise rainbow):

```math
showRings := toggle(true, label: 'power-of-2 contours')
```

```math
plotcomplex((z - 1) / (z + 1), z, re: -3..3, im: -3..3, contours: showRings, title: 'Complex Domain Coloring: Zero at +1, Pole at −1', height: 520)
```

For a step-by-step visual color key comparing $z$, $z^k$, and $1/z^k$, open the **Zeros, Poles & Essential Singularities** example notebook.

`plotcomplex3d` adds height to represent the magnitude $abs(f(z))$ while keeping phase angle encoded by color — turning poles into peaks and zeros into valleys touching the floor:

```math
plotcomplex3d((z - 1) / (z + 1), z, re: -2.5..2.5, im: -2.5..2.5, title: '3D Complex Landscape |(z − 1) / (z + 1)|', height: 420)
```

## 8. Command Quick Reference

| Command | Signature | Key Named Options |
|---|---|---|
| `plot` | `plot(expr \| [e1, e2], x)` | `x:`, `y:`, `xscale:`, `yscale:`, `grid:`, `height:`, `title:` |
| `parametric` | `parametric(xExpr, yExpr, t)` | `t:`, `grid:`, `height:`, `title:` |
| `polarplot` | `polarplot(rExpr, theta)` | `t:`, `grid:`, `height:`, `title:` |
| `scatter` | `scatter(xs, ys)` | `xscale:`, `yscale:`, `grid:`, `height:`, `title:` |
| `histogram` | `histogram(data)` | `bins:`, `grid:`, `height:`, `title:` |
| `ode` | `ode(rhs, y, t)` | `y0:`, `t:`, `method:`, `grid:`, `height:`, `title:` |
| `vectorfield` | `vectorfield(u, v, x, y)` | `x:`, `y:`, `grid:`, `height:`, `title:` |
| `heatmap` | `heatmap(expr, x, y)` | `x:`, `y:`, `grid:`, `height:`, `title:` |
| `plot3d` | `plot3d(expr, x, y)` | `x:`, `y:`, `grid:`, `height:`, `title:` |
| `vectorfield3d` | `vectorfield3d(vx, vy, vz, x, y, z)` | `x:`, `y:`, `z:`, `grid:`, `height:`, `title:` |
| `plotcomplex` | `plotcomplex(expr, z)` | `re:`, `im:`, `contours:`, `height:`, `title:` |
| `plotcomplex3d` | `plotcomplex3d(expr, z)` | `re:`, `im:`, `grid:`, `height:`, `title:` |
