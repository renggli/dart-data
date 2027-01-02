---
title: Plotting & Visualization Guide
description: Hands-on tour of unified 2D (`plot`) and 3D (`plot3D`) plotting, dedicated 2D/3D layers, per-point function styling, geometry primitives, and SVG export.
---

# Plotting & Visualization Guide

Every chart in the notebook is built with two top-level scene commands — `plot(...)` for 2D and `plot3D(...)` for 3D — composed from dedicated 2D and 3D layer commands.

Quick jump: [1D Curves & Log Axes](#1d-curves-and-logarithmic-axes) · [Composable 2D Layers & Bands](#composable-2d-layers-and-shaded-bands) · [Parametric & Polar](#parametric-and-polar-curves) · [Per-Point Scatter Styling & Lines](#scatter-markers-per-point-functions-and-polylines) · [ODE & Vector Fields](#differential-equations-and-vector-fields) · [Scalar Fields, Rectangles & Circles](#scalar-fields-rectangles-and-circles) · [3D Surfaces, Planes & Geometry](#3d-surfaces-planes-boxes-and-spheres) · [3D Parametric, Polar & ODE](#3d-parametric-polar-and-ode-trajectories) · [3D Histograms & Fields](#3d-histograms-and-vector-fields) · [Complex Coloring](#complex-domain-coloring-and-3d-landscapes) · [Reference](#command-quick-reference)

- **2D navigation**: drag to pan, scroll to zoom, and hover to probe exact coordinates on curves, fields, and complex plots.
- **3D navigation**: drag to orbit around the scene and scroll to zoom in or out.
- **Context menu**: right-click (or long-press on touch) any plot to zoom in/out, reset the view, or download a PNG snapshot.
- **Height resizing**: drag the bottom handle of any plot to resize it vertically (double-click the handle to restore its default height), or set `height:` explicitly in code.
- **SVG export**: exporting a notebook to standalone HTML embeds every plot as crisp inline SVG.

## 1D Curves and Logarithmic Axes

Pass a single expression or a list `[f, g, ...]` to `plot(...)`. Raw expressions and probability distributions work directly as shorthands for `curve(...)`:

```math
freq := slider(1..5, initial: 2, step: 0.5, label: 'Frequency');
showGrid := toggle(true, label: 'Grid')
```

```math
plot([sin(freq * x), cos(freq * x), sin(freq * x) * exp(-0.3 * abs(x))], x, x: -2*pi..2*pi, y: -1.3..1.3, grid: showGrid, title: 'Multi-Curve Overlay with Explicit Bounds', height: 380)
```

For exponentially decaying or rapidly spanning quantities, switch either axis to a logarithmic scale with `xScale: 'log'` or `yScale: 'log'`:

```math
plot(
  [
    curve(exp(-x), label: 'e⁻ˣ', color: '#3b82f6'),
    curve(exp(-2 * x), label: 'e⁻²ˣ', color: '#ef4444')
  ],
  x,
  x: 0..6,
  yScale: 'log',
  yLabel: 'Value',
  title: 'Semi-Log Decay (yScale: log)',
  height: 360
)
```

## Composable 2D Layers and Shaded Bands

Combine `curve(...)`, `scatter(...)`, `vertical(...)`, and `horizontal(...)` inside `plot([...])` for custom legend labels, fills, dashed overlays, clickable legend visibility (`visible: false`), dual y-axes (`axis: 'right'`), reference lines, and shaded range bands:

```math
d := NormalDistribution(0, 1);
plot(
  [
    vertical(-1..1, label: '±1σ', color: '#3b82f6', opacity: 0.14),
    curve(d, label: 'PDF', fill: true, color: '#3b82f6'),
    curve(d, curve: 'cdf', label: 'CDF', axis: 'right', dashed: true, color: '#10b981'),
    vertical(0, label: 'Mean', color: '#ef4444'),
    horizontal(pdf(d, 0), label: 'Peak density', color: '#94a3b8'),
    scatter([[0, pdf(d, 0)]], label: 'Peak', color: '#2563eb', size: 5)
  ],
  x: -4..4,
  yLabel: 'Density',
  y2Label: 'Cumulative',
  title: 'Composable 2D Layers, Shaded Band & Dual Y-Axes',
  height: 380
)
```

## Parametric and Polar Curves

Use `parametric([x(t), y(t)], t, range: a..b)` and `polar(r(theta), theta, range: a..b)` inside `plot(...)`. Both automatically enable equal-aspect scaling so circles and curves stay undistorted:

```math
ky := slider(1..5, initial: 3, step: 1, label: 'Vertical ratio')
```

```math
plot(parametric([sin(2 * t + pi / 4), sin(ky * t)], t, range: 0..2*pi), title: 'Parametric Lissajous Curve', height: 460)
```

```math
a := slider(0.4..1.8, initial: 1.0, step: 0.2, label: 'Eccentricity a')
```

```math
plot(polar(1 + a * cos(theta), theta, range: 0..2*pi), title: 'Polar Cardioid / Limaçon r(θ) = 1 + a·cos(θ)', height: 460)
```

## Scatter Markers, Per-Point Functions, and Polylines

`scatter(...)` handles paired `(x, y)` vectors, `[[x, y], ...]` lists, matrices, `extrema(...)` triples, and 1D root lists — plus per-point `color`, `size`, and `opacity` driven by constants, lists, named user functions, or expressions in `(x, y)`:

```math
dotSize(x, y) := 3 + 1.5 * sqrt(x^2 + y^2);
xs := [-2, -1, 0, 1, 2, -1.5, 0.5, 1.8];
ys := [1.5, -0.5, 0.2, 1.2, -1.8, 0.8, -1.6, 0.4];
plot(
  [
    line(xs, ys, color: '#94a3b8', dashed: true, label: 'Path'),
    scatter(xs, ys, color: x^2 + y^2, colormap: 'plasma', size: dotSize, shape: 'circle', stroke: '#ffffff', label: 'Distance-styled points')
  ],
  title: 'Bubble Scatter Styled by Expression & User Function',
  height: 380
)
```

```math
orbitA := [0.387, 0.723, 1.0, 1.524, 5.204, 9.583, 19.201, 30.047];
orbitT := [0.241, 0.615, 1.0, 1.881, 11.862, 29.457, 84.021, 164.8];
plot(scatter(orbitA, orbitT, size: 5, shape: 'diamond'), xScale: 'log', yScale: 'log', title: 'Log-Log Scatter: Planetary Orbits (AU vs. Years)', height: 380)
```

```math
samples := [1.2, 1.5, 1.7, 1.8, 1.9, 2.0, 2.0, 2.1, 2.2, 2.3, 2.5, 2.8, 5.1, 5.4, 5.6, 5.7, 5.8, 5.9, 6.0, 6.0, 6.1, 6.2, 6.4, 6.7];
numBins := slider(4..16, initial: 8, step: 2, label: 'Bins')
```

```math
plot(histogram(samples, bins: numBins), title: 'Frequency Histogram with Adjustable Binning', height: 360)
```

## Differential Equations and Vector Fields

Because `ode(...)` and `vectorField(...)` are composable 2D layers, you can overlay numerical trajectories directly onto their slope field:

```math
initY := slider(0.1..2.4, initial: 0.2, step: 0.1, label: 'Initial y₀')
```

```math
plot(
  [
    vectorField([1, y * (1 - y)], [t, y], grid: 16),
    ode(y * (1 - y), y, t, initialValue: initY, range: 0..6, showSteps: true, color: '#ef4444', label: 'Solution y(t)')
  ],
  x: 0..6,
  y: -0.2..2.6,
  title: 'Logistic ODE Overlaid on Its Slope Field',
  height: 440
)
```

## Scalar Fields, Rectangles, and Circles

Use `scalarField(...)` for 2D colormapped heatmaps, and layer geometric primitives like `rectangle(...)` and `circle(...)` right on top:

```math
g(x, y) := sin(x) * cos(y) * exp(-(x^2 + y^2) / 10);
plot(
  [
    scalarField(g(x, y), [x, y], grid: 72, colormap: 'viridis'),
    circle(1.5, center: [0, 0], color: '#ffffff', dashed: true, label: 'r = 1.5'),
    rectangle(-0.8..0.8, -0.8..0.8, color: '#f97316', fill: false, label: 'Region')
  ],
  x: -pi..pi,
  y: -pi..pi,
  title: '2D Scalar Field with Circle & Rectangle Overlays',
  height: 440
)
```

## 3D Surfaces, Planes, Boxes, and Spheres

Inside `plot3D(...)`, combine `surface(...)`, translucent `plane(...)` slices, `parametric3D(...)` intersection curves, depth-tested `scatter3D(...)` markers, `box(...)`, and `sphere(...)`:

```math
plot3D(
  [
    surface(x^2 + y^2, [x, y], colormap: 'viridis'),
    plane(z = 2, opacity: 0.35, color: '#3b82f6', label: 'z = 2'),
    parametric3D([sqrt(2) * cos(t), sqrt(2) * sin(t), 2], [t], range: 0..2*pi, color: '#f97316', label: 'Intersection'),
    scatter3D([[0, 0, 0]], size: 6, color: '#ef4444', labels: ['Min'], label: 'Minimum')
  ],
  x: -2..2,
  y: -2..2,
  title: 'Paraboloid Sliced by Translucent Plane z = 2',
  height: 440
)
```

```math
plot3D(
  [
    box(-1.5..1.5, -1.5..1.5, -1.5..1.5, opacity: 0.2, wireframe: true, color: '#64748b', label: 'Bounds'),
    sphere(1.0, center: [0, 0, 0], color: '#3b82f6', opacity: 0.85, label: 'Unit Sphere'),
    scatter3D([[1, 0, 0], [0, 1, 0], [0, 0, 1]], color: '#ef4444', size: 6, labels: ['+x', '+y', '+z'], label: 'Poles')
  ],
  title: 'Equal-Aspect 3D Box, Sphere & Depth-Tested Markers',
  height: 420
)
```

## 3D Parametric, Polar, and ODE Trajectories

`polar3D(...)` supports both spherical (`coords: 'spherical'`, default) and cylindrical (`coords: 'cylindrical'`) surfaces, while `ode3D(...)` integrates 3-component dynamical systems such as the Lorenz attractor:

```math
plot3D(
  polar3D(1 + 0.3 * sin(4 * phi) * cos(3 * theta), [theta, phi], colormap: 'plasma'),
  title: '3D Spherical Surface polar3D(ρ(θ, φ))',
  height: 420
)
```

```math
plot3D(
  ode3D([10 * (y - x), x * (28 - z) - y, x * y - 8 / 3 * z], [x, y, z], t, initialValue: [1, 1, 1], range: 0..18, color: '#3b82f6'),
  title: 'Lorenz Attractor via ode3D',
  height: 420
)
```

## 3D Histograms and Vector Fields

```math
hx := [0, 0, 0.2, 0.8, 1.0, 1.1, 1.2, 1.8, 2.0, 2.1, 1.0, 1.1, 0.9, 1.0];
hy := [0, 0.1, 0.3, 0.9, 1.0, 1.1, 0.9, 1.9, 2.0, 1.8, 1.0, 0.8, 1.1, 1.2];
plot3D(
  histogram3D(hx, hy, bins: 5, colormap: 'viridis'),
  title: '3D 2D-Binned Histogram',
  height: 400
)
```

```math
vzPitch := slider(-1..1, initial: 0.5, step: 0.25, label: 'Vertical drift')
```

```math
plot3D(
  vectorField3D([-y, x, vzPitch], [x, y, z], grid: 5),
  x: -2..2,
  y: -2..2,
  z: -2..2,
  title: '3D Helical Vector Field',
  height: 420
)
```

## Complex Domain Coloring and 3D Landscapes

Both `complex(...)` (2D) and `complex3D(...)` (3D) use perceptually uniform OKLCH phase coloring (`hue = arg(f(z))`) on a shared `x:`/`y:` domain:

```math
showRings := toggle(true, label: 'Power-of-2 contours')
```

```math
plot(complex((z - 1) / (z + 1), z, contours: showRings), x: -3..3, y: -3..3, title: 'Complex Domain Coloring: Zero at +1, Pole at −1', height: 480)
```

```math
plot3D(complex3D((z - 1) / (z + 1), z), x: -2.5..2.5, y: -2.5..2.5, title: '3D OKLCH Analytic Landscape |(z − 1) / (z + 1)|', height: 420)
```

## Command Quick Reference

| Concept | 2D Layer (`plot`) | 3D Layer (`plot3D`) |
| --- | --- | --- |
| Explicit function / dist | `curve(target, [var])` | `surface(target, [vars])` |
| Parametric | `parametric([x, y], [t])` | `parametric3D([x, y, z], [vars])` |
| Polar / Spherical | `polar(r, [theta])` | `polar3D(r, [vars], coords: ...)` |
| Scatter & markers | `scatter(x, [y])` | `scatter3D(x, [y], [z])` |
| Polyline | `line(x, [y])` | `line3D(x, [y], [z])` |
| Histogram | `histogram(data)` | `histogram3D(x, [y])` |
| Vector field | `vectorField([vx, vy], [x, y])` | `vectorField3D([vx, vy, vz], [x, y, z])` |
| Scalar field / heatmap | `scalarField(target, [x, y])` | *(use `surface`)* |
| Complex | `complex(expr, [z])` | `complex3D(expr, [z])` |
| ODE | `ode(expr, [y], [t])` | `ode3D([fx, fy, fz], [x, y, z], [t])` |
| Reference / Plane | `vertical(v)` / `horizontal(v)` | `plane(eqOrNormal, [vars])` |
| Rectangle / Box | `rectangle(x, y)` | `box(x, y, z)` |
| Circle / Sphere | `circle([r], center: ...)` | `sphere([r], center: ...)` |
