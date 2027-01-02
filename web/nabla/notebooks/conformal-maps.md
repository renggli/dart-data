---
title: Conformal Maps & the Joukowsky Airfoil
description: Critical points of the Joukowsky map, interactive airfoil thickness and camber parameters, and Möbius Blaschke disk automorphisms.
---

# Conformal Maps & the Joukowsky Airfoil

Any analytic function $w = f(z)$ with nonzero derivative $\frac{df}{dz} \ne 0$ acts locally as a rotation plus uniform scaling, preserving the angle and orientation between intersecting curves. Wherever $\frac{df}{dz} = 0$, conformality breaks down, creating sharp cusps such as the trailing edge of an airfoil.

## The Joukowsky Map & Its Critical Points

Nikolai Joukowsky discovered that the rational map $J(z) = z + \frac{1}{z}$ folds the unit circle onto the flat slit `[-2, 2]` while mapping circles that pass through $z = 1$ and enclose $z = -1$ into wing cross-sections. Differentiate $J(z)$ and locate the critical points where conformality fails:

```math
J(z) := z + 1 / z
```

```math
derivative(J(z), z)
```

```math
solve(derivative(J(z), z) = 0, z)
```

Because $\frac{dJ}{dz}$ vanishes at $z = 1$ and $z = -1$, angles double there: a smooth circle passing through $z = 1$ folds onto a sharp airfoil trailing edge.

## Domain Coloring of the Joukowsky Transformation

Inspect $J(z) = z + \frac{1}{z}$ across the complex plane. Notice the simple pole at the origin (white flare), the two zeros at `±i` (black rainbow vortices), and the symmetric two-to-one structure outside versus inside the unit circle:

```math
plot(complex(J(z), z), x: -2.5..2.5, y: -2.5..2.5, title: 'Domain Coloring of Joukowsky Map J(z) = z + 1/z', height: 550)
```

## Interactive Joukowsky Airfoil Generator

Start with a circle of center `(x₀, y₀)` passing through the critical point `(1, 0)`, so its radius is $R = \sqrt{(1 - x_0)^2 + y_0^2}$. Shifting $x_0 < 0$ controls **airfoil thickness**, while shifting $y_0 > 0$ introduces **camber** (curvature). Writing $x(t) = x_0 + R \cos(t)$ and $y(t) = y_0 + R \sin(t)$, the real and imaginary parts of $J(x + i y)$ are:

$$
u(t) = x(t) \left(1 + \frac{1}{x(t)^2 + y(t)^2}\right)
$$

$$
v(t) = y(t) \left(1 - \frac{1}{x(t)^2 + y(t)^2}\right)
$$

Adjust thickness offset $x_0$ and camber offset $y_0$ to sculpt symmetric and cambered wing profiles live:

```math
rad(x0, y0) := sqrt((1 - x0)^2 + y0^2);
xc(t, x0, y0) := x0 + rad(x0, y0) * cos(t);
yc(t, x0, y0) := y0 + rad(x0, y0) * sin(t)
```

```math
x0 := slider(-0.3..0, initial: -0.12, step: 0.02, label: 'Thickness offset x₀');
y0 := slider(-0.2..0.25, initial: 0.1, step: 0.02, label: 'Camber offset y₀')
```

```math
plot(
  [
    circle(rad(x0, y0), center: [x0, y0], dashed: true, color: '#94a3b8', label: 'Source circle'),
    parametric([xc(t, x0, y0) * (1 + 1 / (xc(t, x0, y0)^2 + yc(t, x0, y0)^2)), yc(t, x0, y0) * (1 - 1 / (xc(t, x0, y0)^2 + yc(t, x0, y0)^2))], t, range: 0..2*pi, color: '#3b82f6', label: 'Joukowsky airfoil'),
    scatter([[1, 0], [-1, 0]], color: '#ef4444', size: 5.5, label: 'Critical points ±1')
  ],
  title: 'Source Circle & Joukowsky Airfoil Cross-Section',
  height: 440
)
```

Set $y_0 = 0$ for a symmetric teardrop wing; set $x_0 = 0$ and $y_0 > 0$ to collapse the thickness to zero and obtain a pure circular-arc sail.

## Möbius Disk Automorphisms (Blaschke Factors)

Möbius transformations $M(z) = \frac{a z + b}{c z + d}$ map circles and lines to circles and lines while preserving angles everywhere. A **Blaschke factor** $B_a(z) = \frac{z - a}{1 - a z}$ for real `-1 < a < 1` maps the open unit disk conformally onto itself, moving the zero to $z = a$ and placing a mirror pole at $z = 1 / a$. Sweep $a$ below to watch the zero and pole slide in inverse reciprocity while the unit circle $abs(z) = 1$ stays locked at constant modulus $1$:

```math
a := slider(-0.8..0.8, initial: 0.45, step: 0.05, label: 'Zero position a')
```

```math
plot(
  [
    complex((z - a) / (1 - a * z), z),
    circle(1, center: [0, 0], dashed: true, color: '#94a3b8', label: 'Unit circle |z| = 1')
  ],
  x: -2.5..2.5,
  y: -2.5..2.5,
  title: 'Blaschke Disk Automorphism (z − a) / (1 − a·z)',
  height: 520
)
```
