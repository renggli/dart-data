---
title: Plotting & Visualization Guide
description: Hands-on tour of all plotting commands, composable layers, reference lines, distributions, interactive controls, and SVG export.
---

# Plotting & Visualization Guide

Every chart in the notebook is interactive, resizable, and exportable. This guide walks through all plotting commands, composable layers, reference lines, and interactive controls.

Quick jump: [1D & Log Axes](#1d-function-plots-and-logarithmic-axes-plot) · [Composable Layers](#composable-layers-and-reference-lines-layer-markers-verticalline-horizontalline) · [Parametric & Polar](#parametric-and-polar-curves-plotparametric-plotpolar) · [Statistical](#statistical-data-plots-scatter-histogram) · [ODE & 2D Fields](#differential-equations-and-2d-vector-fields-plotode-plotvectorfield) · [Heatmaps & 3D](#scalar-heatmaps-and-3d-surfaces-heatmap-plot3d) · [3D Fields](#3d-vector-fields-plotvectorfield3d) · [Complex](#complex-domain-coloring-and-3d-landscapes-plotcomplex-plotcomplex3d) · [Reference](#command-quick-reference)

- **2D navigation**: drag to pan, scroll to zoom, and hover to probe exact coordinates on curves, fields, and complex plots.
- **3D navigation**: drag to orbit around the scene and scroll to zoom in or out.
- **Context menu**: right-click (or long-press on touch) any plot to zoom in/out, reset the view, or download a PNG snapshot.
- **Height resizing**: drag the bottom handle of any plot to resize it vertically (double-click the handle to restore its default height), or set `height:` explicitly in code.
- **SVG export**: exporting a notebook to standalone HTML embeds every plot as crisp inline SVG.

## 1D Function Plots and Logarithmic Axes (`plot`)

Pass a single expression or a list `[f, g, ...]` to overlay multiple curves. Use `x:` and `y:` ranges to set the initial viewport, `grid:` to toggle background grid lines, and `height:` to control vertical size:

```math
freq := slider(1..5, initial: 2, step: 0.5, label: 'Frequency');
showGrid := toggle(true, label: 'Grid')
```

```math
plot([sin(freq * x), cos(freq * x), sin(freq * x) * exp(-0.3 * abs(x))], x, x: -2*pi..2*pi, y: -1.3..1.3, grid: showGrid, title: 'Multi-Curve Overlay with Explicit Bounds', height: 380)
```

For exponentially decaying or rapidly spanning quantities, switch either axis to a logarithmic scale with `xScale: 'log'` or `yScale: 'log'` (values must stay strictly positive on the plotted interval). Exponential decay becomes a straight line whose slope equals the decay rate:

```math
plot(
  [
    layer(exp(-x), label: 'e⁻ˣ', color: '#3b82f6'),
    layer(exp(-2 * x), label: 'e⁻²ˣ', color: '#ef4444')
  ],
  x,
  x: 0..6,
  yScale: 'log',
  yLabel: 'Value',
  title: 'Semi-Log Decay (yScale: log)',
  height: 360
)
```

## Composable Layers and Reference Lines (`layer`, `markers`, `verticalLine`, `horizontalLine`)

Combine `layer(...)`, `markers(...)`, `verticalLine(...)`, and `horizontalLine(...)` inside `plot([...])` for custom legend labels, fills, dashed overlays, clickable legend visibility (`visible: false`), dual y-axes (`axis: 'right'`), and direct distribution plotting:

```math
d := NormalDistribution(0, 1);
plot(
  [
    layer(d, label: 'PDF', fill: true, color: '#3b82f6'),
    layer(d, curve: 'cdf', label: 'CDF', axis: 'right', dashed: true, color: '#10b981'),
    verticalLine(0, label: 'Mean', color: '#ef4444'),
    horizontalLine(pdf(d, 0), label: 'Peak density', color: '#94a3b8'),
    markers([[0, pdf(d, 0)]], label: 'Peak', color: '#2563eb')
  ],
  x: -4..4,
  yLabel: 'Density',
  y2Label: 'Cumulative',
  title: 'Composable Layers & Dual Y-Axes',
  height: 380
)
```

## Parametric and Polar Curves (`plotParametric`, `plotPolar`)

`plotParametric(x(t), y(t), t, range: a..b)` traces arbitrary 2D curves that cannot be written as $y = f(x)$, such as closed loops and Lissajous figures:

```math
ky := slider(1..5, initial: 3, step: 1, label: 'Vertical ratio')
```

```math
plotParametric(sin(2 * t + pi / 4), sin(ky * t), t, range: 0..2*pi, title: 'Parametric Lissajous Curve', height: 480)
```

`plotPolar(r(theta), theta, range: a..b)` interprets the expression as radius $r$ as a function of angle $\theta$ and converts it internally to `(r cos θ, r sin θ)`:

```math
a := slider(0.4..1.8, initial: 1.0, step: 0.2, label: 'Eccentricity a')
```

```math
plotPolar(1 + a * cos(theta), theta, range: 0..2*pi, title: 'Polar Curve r(θ) = 1 + a·cos(θ)', height: 480)
```

## Statistical Data Plots (`scatter`, `histogram`)

`scatter(xs, ys)` plots paired numeric sequences and supports both linear and logarithmic axes. Plotting the eight planets' orbital semi-major axis (AU) against their orbital period (years) on log–log axes reveals Kepler's Third Law ($T^2 = a^3$) as a straight line of slope $3/2$:

```math
orbitA := [0.387, 0.723, 1.0, 1.524, 5.204, 9.583, 19.201, 30.047];
orbitT := [0.241, 0.615, 1.0, 1.881, 11.862, 29.457, 84.021, 164.8]
```

```math
scatter(orbitA, orbitT, xScale: 'log', yScale: 'log', title: 'Log-Log Scatter: Planetary Orbits (AU vs. Years)', height: 380)
```

`histogram(data, bins: k)` groups a numeric sequence into $k$ equal-width frequency bins. Adjust `bins` to balance coarse smoothing against revealing a bimodal distribution:

```math
samples := [1.2, 1.5, 1.7, 1.8, 1.9, 2.0, 2.0, 2.1, 2.2, 2.3, 2.5, 2.8, 5.1, 5.4, 5.6, 5.7, 5.8, 5.9, 6.0, 6.0, 6.1, 6.2, 6.4, 6.7];
numBins := slider(4..16, initial: 8, step: 2, label: 'Bins')
```

```math
histogram(samples, bins: numBins, title: 'Frequency Histogram with Adjustable Binning', height: 360)
```

## Differential Equations and 2D Vector Fields (`plotOde`, `plotVectorField`)

`plotOde(expression, y, t, initialValue: v, range: a..b, method: ...)` integrates a first-order ordinary differential equation $\frac{dy}{dt} = f(t, y)$ numerically. Choose between explicit solvers (`dormandPrince45`, `rk4`) and implicit stiff solvers (`bdf2`, `radau5`). Setting `showSteps: true` overlays each solver's actual integration step nodes (adaptive placement for `dormandPrince45`, `bdf2`, and `radau5` versus fixed uniform steps for `rk4`):

```math
initY := slider(0.1..1.8, initial: 0.2, step: 0.1, label: 'Initial y₀');
odeMethod := select(['dormandPrince45', 'rk4', 'bdf2', 'radau5'], labels: ['Dormand-Prince 45', 'RK4', 'BDF2', 'Radau5'], style: 'segmented', initial: 0, label: 'Solver')
```

```math
plotOde(y * (1 - y), y, t, initialValue: initY, range: 0..8, method: odeMethod, stepSize: 0.25, showSteps: true, title: 'Logistic ODE Trajectory dy/dt = y(1 − y)', height: 360)
```

`plotVectorField(vx, vy, x, y, x: ..., y: ..., grid: n)` draws arrows representing a 2D vector field `(vx(x, y), vy(x, y))` across an `n × n` lattice. Here the field swirls counterclockwise while spiraling inward toward the origin:

```math
vfGrid := slider(10..24, initial: 16, step: 2, label: 'Arrow density')
```

```math
plotVectorField(-y - 0.25 * x, x - 0.25 * y, x, y, x: -3..3, y: -3..3, grid: vfGrid, title: '2D Vector Field (Inward Spiral Flow)', height: 460)
```

## Scalar Heatmaps and 3D Surfaces (`heatmap`, `plot3D`)

Both `heatmap` and `plot3D` visualize a scalar function of two variables $z = g(x, y)$ — the first as a top-down color map with contour lines, and the second as an interactive rotatable surface mesh:

```math
g(x, y) := sin(x) * cos(y) * exp(-(x^2 + y^2) / 10)
```

```math
heatmap(g(x, y), x, y, x: -pi..pi, y: -pi..pi, grid: 72, title: '2D Scalar Heatmap & Contours', height: 460)
```

Increase `grid` to refine the surface mesh smoothness (higher grids add triangles at the cost of extra rendering work):

```math
meshN := slider(24..64, initial: 44, step: 8, label: 'Surface grid')
```

```math
plot3D(g(x, y), x, y, x: -pi..pi, y: -pi..pi, grid: meshN, title: '3D Surface Plot (Drag to Orbit)', height: 420)
```

## 3D Vector Fields (`plotVectorField3D`)

`plotVectorField3D(vx, vy, vz, x, y, z, ...)` samples a 3D vector field on a cubic `grid × grid × grid` lattice. Drag to orbit around the helical flow and vary the vertical drift component:

```math
vzPitch := slider(-1..1, initial: 0.5, step: 0.25, label: 'Vertical drift')
```

```math
plotVectorField3D(-y, x, vzPitch, x, y, z, x: -2..2, y: -2..2, z: -2..2, grid: 5, title: '3D Helical Vector Field', height: 420)
```

## Complex Domain Coloring and 3D Landscapes (`plotComplex`, `plotComplex3D`)

A complex function maps 2D inputs to 2D outputs, so `plotComplex` encodes the output at each point $z$ using color: **hue** shows the phase angle $arg(f(z))$ on a perceptually uniform color wheel, **brightness** shows the magnitude $abs(f(z))$ (black at zeros, white at poles), and **contour rings** mark powers of $2$ (`…, 1/2, 1, 2, 4, …`). Below, observe the simple zero at $z = +1$ (dark, counterclockwise rainbow) opposite the simple pole at $z = -1$ (bright white, clockwise rainbow):

```math
showRings := toggle(true, label: 'Power-of-2 contours')
```

```math
plotComplex((z - 1) / (z + 1), z, real: -3..3, imaginary: -3..3, contours: showRings, title: 'Complex Domain Coloring: Zero at +1, Pole at −1', height: 520)
```

For a step-by-step visual color key comparing $z$, $z^k$, and $1/z^k$, open the **Zeros, Poles & Essential Singularities** example notebook.

`plotComplex3D` adds height to represent the magnitude $abs(f(z))$ while keeping phase angle encoded by color — turning poles into peaks and zeros into valleys touching the floor:

```math
plotComplex3D((z - 1) / (z + 1), z, real: -2.5..2.5, imaginary: -2.5..2.5, title: '3D Complex Landscape |(z − 1) / (z + 1)|', height: 420)
```

## Command Quick Reference

| Command | Signature | Key Named Options |
| --- | --- | --- |
| `plot` | `plot(target, variable)` | `x:`, `y:`, `xScale:`, `yScale:`, `yLabel:`, `y2Label:`, `grid:`, `height:`, `title:` |
| `layer` | `layer(target)` | `label:`, `color:`, `mode:`, `curve:`, `dashed:`, `fill:`, `axis:`, `visible:`, `bins:`, `density:` |
| `markers` | `markers(points)` | `label:`, `color:`, `visible:` |
| `verticalLine` / `horizontalLine` | `verticalLine(x)` / `horizontalLine(y)` | `label:`, `color:`, `dashed:` |
| `plotParametric` | `plotParametric(x, y, t)` | `range:`, `grid:`, `height:`, `title:` |
| `plotPolar` | `plotPolar(radius, theta)` | `range:`, `grid:`, `height:`, `title:` |
| `scatter` | `scatter(x, y)` | `xScale:`, `yScale:`, `grid:`, `height:`, `title:` |
| `histogram` | `histogram(data)` | `bins:`, `density:`, `grid:`, `height:`, `title:` |
| `plotOde` | `plotOde(expression, y, t)` | `initialValue:`, `range:`, `method:`, `stepSize:`, `showSteps:`, `grid:`, `height:`, `title:` |
| `plotVectorField` | `plotVectorField(vx, vy, x, y)` | `x:`, `y:`, `grid:`, `height:`, `title:` |
| `heatmap` | `heatmap(target, x, y)` | `x:`, `y:`, `grid:`, `height:`, `title:` |
| `plot3D` | `plot3D(target, x, y)` | `x:`, `y:`, `grid:`, `height:`, `title:` |
| `plotVectorField3D` | `plotVectorField3D(vx, vy, vz, x, y, z)` | `x:`, `y:`, `z:`, `grid:`, `height:`, `title:` |
| `plotComplex` | `plotComplex(expression, z)` | `real:`, `imaginary:`, `contours:`, `height:`, `title:` |
| `plotComplex3D` | `plotComplex3D(expression, z)` | `real:`, `imaginary:`, `grid:`, `height:`, `title:` |
