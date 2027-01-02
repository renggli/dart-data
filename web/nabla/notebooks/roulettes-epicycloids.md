---
title: Rolling Circles: Epicycloids & Spirographs
description: Interactive k-cusped epicycloids and hypocycloids, pen-offset spirograph hypotrochoids, and exact vs. numerical arc length of the 4-cusp astroid.
---

# Rolling Circles: Epicycloids & Spirographs

Roll a circle of radius $r$ without slipping around the outside or inside of a fixed circle of radius $R$, and trace a pen attached to the rolling circle. This produces **epicycloids**, **hypocycloids**, and **spirograph trochoids**, curves that appear in gear teeth, optical caustics, and planetary epicycles.

## Epicycloids: Rolling Around the Outside

When a circle of radius $r = 1$ rolls outside a fixed circle of radius $R = k$, a point on its rim traces a **$k$-cusped epicycloid**:

$$
x(t) = (k + 1) \cos(t) - \cos((k + 1) t)
$$

$$
y(t) = (k + 1) \sin(t) - \sin((k + 1) t)
$$

Sweep the cusp count $k$ below:
- $k = 1$: single-cusped **cardioid** (the bright caustic seen inside a coffee mug)
- $k = 2$: twin-cusped **nephroid**
- Higher $k$: symmetric multi-cusped gears

```math
k := slider(1..7, initial: 3, step: 1, label: 'Epicycloid cusps k')
```

```math
plot(
  [
    circle(k, center: [0, 0], dashed: true, color: '#94a3b8', label: 'Fixed circle (R = k)'),
    parametric([(k + 1) * cos(t) - cos((k + 1) * t), (k + 1) * sin(t) - sin((k + 1) * t)], t, range: 0..2*pi, color: '#3b82f6', label: 'Epicycloid')
  ],
  title: 'k-Cusped Epicycloid',
  height: 500
)
```

## Hypocycloids: Rolling Inside the Circle

Rolling the smaller circle *inside* a fixed circle of radius $m$ reverses the inner rotation and creates an **$m$-cusped hypocycloid** bounded inside $abs(z) \le m$. Sweep $m$ to inspect the triangular **deltoid** ($m = 3$), the diamond-like **astroid** ($m = 4$), and higher star polygons:

```math
m := slider(3..7, initial: 4, step: 1, label: 'Hypocycloid cusps m')
```

```math
plot(
  [
    circle(m, center: [0, 0], dashed: true, color: '#94a3b8', label: 'Fixed circle (R = m)'),
    parametric([(m - 1) * cos(t) + cos((m - 1) * t), (m - 1) * sin(t) - sin((m - 1) * t)], t, range: 0..2*pi, color: '#3b82f6', label: 'Hypocycloid')
  ],
  title: 'm-Cusped Hypocycloid',
  height: 500
)
```

## Spirograph Hypotrochoids & Pen Offset

Instead of placing the pen right on the rim ($d = 1$), offset the pen to radius $d$ from the rolling circle's center. Adjust the lobe count $m$ and pen offset $d$ to watch sharp cusps ($d = 1$) soften into rounded stars ($d < 1$) or unfurl into looped spirograph rosettes ($d > 1$):

```math
lobes := slider(3..7, initial: 5, step: 1, label: 'Lobes m');
d := slider(0.2..2.2, initial: 1.4, step: 0.1, label: 'Pen offset d')
```

```math
plot(
  [
    circle(lobes, center: [0, 0], dashed: true, color: '#94a3b8', label: 'Fixed circle (R = m)'),
    parametric([(lobes - 1) * cos(t) + d * cos((lobes - 1) * t), (lobes - 1) * sin(t) - d * sin((lobes - 1) * t)], t, range: 0..2*pi, color: '#3b82f6', label: 'Hypotrochoid')
  ],
  title: 'Spirograph Hypotrochoid (Offset d)',
  height: 500
)
```

## Exact Arc Length of the Astroid

The 4-cusp astroid scaled to unit radius has the parameterization $x(t) = \cos(t)^3$, $y(t) = \sin(t)^3$. Differentiate both coordinates symbolically to verify that its speed simplifies to $3 \sin(t) \cos(t)$ on the first quadrant `[0, π/2]`:

```math
dx := derivative(cos(t)^3, t);
dy := derivative(sin(t)^3, t);
speedSq := simplifyTrig(factor(dx^2 + dy^2))
```

```math
quadArc := integrate(3 * sin(t) * cos(t), t, 0..pi/2)
```

```math
numericIntegrate(sqrt(dx^2 + dy^2), t, 0..2*pi)
```

With $\left(\frac{dx}{dt}\right)^2 + \left(\frac{dy}{dt}\right)^2$ = {{speedSq}}, one quadrant has exact arc length {{quadArc}}, giving total perimeter $4 \cdot \frac{3}{2} = 6$, which matches full-circle numerical quadrature.
