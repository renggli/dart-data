---
title: Conic Sections & Plane Intersections
description: Circular, elliptic, parabolic, and hyperbolic intersections of a double cone with translucent 3D cutting planes, Dandelin spheres, foci, and unified polar eccentricity.
---

# Conic Sections & Plane Intersections

Slicing a right circular double cone $x^2 + y^2 = z^2$ (half-angle 45°) with a flat plane $z = m x + d$ ($d > 0$) produces every non-degenerate **conic section** in a single continuous family. The slope $m$ of the cutting plane relative to the cone's unit wall slope determines whether the cut closes into a circle or ellipse, opens parallel to a generator as a parabola, or pierces both nappes to form a two-branch hyperbola.

## Double Cone Geometry & Universal Eccentricity

Build the upper ($z \ge 0$) and lower ($z \le 0$) nappes of the double cone once in cylindrical coordinates so every 3D section below reuses the same reference cone:

```math
coneUp := polar3D(z, [theta, z], coords: 'cylindrical', range: [0..2*pi, 0..3], color: '#64748b', opacity: 0.3, label: 'Upper cone');
coneDown := polar3D(-z, [theta, z], coords: 'cylindrical', range: [0..2*pi, -3..0], color: '#64748b', opacity: 0.22, label: 'Lower cone')
```

Substituting $z = m x + d$ into the cone equation $x^2 + y^2 - z^2 = 0$ eliminates $z$ and leaves a quadratic in `(x, y)`:

```math
conicEq := collect(expand(x^2 + y^2 - (m * x + d)^2), x)
```

For this 45° cone, the quadratic discriminant is $B^2 - 4 A C = 4 (m^2 - 1)$ and the intrinsic eccentricity of the cut inside the plane obeys one formula across all four regimes:

$$
e(m) = \frac{\sqrt{2} \, abs(m)}{\sqrt{1 + m^2}}
$$

```math
ecc(m) := sqrt(2) * abs(m) / sqrt(1 + m^2)
```

| Plane Slope $m$ | Eccentricity $e(m)$ | Conic Section | Cone Nappes Cut |
| --- | --- | --- | --- |
| $m = 0$ | {{ecc(0)}} | Circle | Upper only |
| $m = 0.5$ (`0 < m < 1`) | {{approximate(ecc(0.5))}} | Ellipse | Upper only |
| $m = 1$ | {{ecc(1)}} | Parabola | Upper only (parallel to generator) |
| $m = 2$ ($m > 1$) | {{approximate(ecc(2))}} | Hyperbola | Both upper and lower |

## Circular Intersection ($m = 0$, $e = 0$)

A horizontal plane $z = h$ perpendicular to the cone axis cuts a circle of radius $h$ centered at `(0, 0, h)`. Sweep the plane height $h$ below:

```math
h := slider(0.5..2.6, initial: 1.6, step: 0.1, label: 'Plane height h')
```

```math
plot3D(
  [
    coneUp,
    coneDown,
    plane(z = h, color: '#3b82f6', opacity: 0.35, label: 'Plane z = h'),
    parametric3D([h * cos(t), h * sin(t), h], t, range: 0..2*pi, color: '#ef4444', width: 3.5, label: 'Circle'),
    scatter3D([[0, 0, h]], size: 5.5, color: '#2563eb', labels: ['Center'], label: 'Center')
  ],
  x: -3..3,
  y: -3..3,
  z: -3..3,
  equalAspect: true,
  title: 'Circular Section: z = h',
  height: 460
)
```

At $h$ = {{h}}, the circular cross-section has radius {{h}}, circumference {{approximate(2 * pi * h)}}, and enclosed area {{approximate(pi * h^2)}}.

## Elliptic Intersection & Dandelin Sphere ($0 < m < 1$, $0 < e < 1$)

Tilting the plane to slope $0 < m < 1$ keeps the cut gentler than the cone's 45° wall, so the closed curve stretches into an ellipse on the upper nappe. Inscribed inside the cone, a **Dandelin sphere** tangent to both the cone and the cutting plane touches the plane at one of the ellipse's exact foci. Adjust slope $m$, intercept $d$, or toggle the lower Dandelin sphere:

```math
mE := slider(0.1..0.55, initial: 0.4, step: 0.05, label: 'Plane slope m');
dE := slider(0.6..1.3, initial: 1.1, step: 0.1, label: 'Intercept d');
showDandelin := toggle(true, label: 'Lower Dandelin sphere')
```

```math
xcE := mE * dE / (1 - mE^2);
axE := dE / (1 - mE^2);
bE := dE / sqrt(1 - mE^2);
aE := axE * sqrt(1 + mE^2);
dxF := sqrt(2) * mE * dE / ((1 - mE^2) * sqrt(1 + mE^2));
rD := dE / (sqrt(2) + sqrt(1 + mE^2));
zD := sqrt(2) * rD
```

```math
plot3D(
  [
    coneUp,
    coneDown,
    plane(z - mE * x = dE, color: '#3b82f6', opacity: 0.35, label: 'Plane z = m·x + d'),
    parametric3D([xcE + axE * cos(t), bE * sin(t), mE * (xcE + axE * cos(t)) + dE], t, range: 0..2*pi, color: '#ef4444', width: 3.5, label: 'Ellipse'),
    sphere(rD, center: [0, 0, zD], color: '#10b981', opacity: 0.45, visible: showDandelin, label: 'Dandelin sphere'),
    scatter3D([[xcE - dxF, 0, mE * (xcE - dxF) + dE], [xcE + dxF, 0, mE * (xcE + dxF) + dE]], size: 5.5, color: '#f59e0b', labels: ['F₁', 'F₂'], label: 'Foci')
  ],
  x: -3..3,
  y: -3..3,
  z: -3..3,
  equalAspect: true,
  title: 'Elliptic Section & Tangent Dandelin Sphere',
  height: 460
)
```

In the cutting plane, the ellipse has semi-major axis $a$ = {{approximate(aE)}}, semi-minor axis $b$ = {{approximate(bE)}}, eccentricity $e$ = {{approximate(ecc(mE))}}, and area $\pi a b$ = {{approximate(pi * aE * bE)}}.

## Parabolic Intersection ($m = 1$, $e = 1$)

At the critical slope $m = 1$, the plane $z = x + d$ runs parallel to the cone's generator line $z = x$ in the $y = 0$ plane (dashed green). Because the plane never catches the opposite side of the upper nappe, the intersection opens to infinity as a parabola parameterized by $y = t$:

$$
x(t) = \frac{t^2 - d^2}{2 d}
$$

$$
z(t) = \frac{t^2 + d^2}{2 d}
$$

```math
dP := slider(0.5..1.8, initial: 1.0, step: 0.1, label: 'Intercept d')
```

```math
tP := sqrt(dP * (6 - dP));
plot3D(
  [
    coneUp,
    coneDown,
    plane(z - x = dP, color: '#3b82f6', opacity: 0.35, label: 'Plane z = x + d'),
    line3D([[-3, 0, -3], [3, 0, 3]], color: '#10b981', dashed: true, width: 2.5, label: 'Parallel generator'),
    parametric3D([(t^2 - dP^2) / (2 * dP), t, (t^2 + dP^2) / (2 * dP)], t, range: -tP..tP, color: '#ef4444', width: 3.5, label: 'Parabola'),
    scatter3D([[-dP / 2, 0, dP / 2], [-dP / 4, 0, 3 * dP / 4]], size: 5.5, color: '#f59e0b', labels: ['Vertex', 'Focus'], label: 'Vertex & focus')
  ],
  x: -3..3,
  y: -3..3,
  z: -3..3,
  equalAspect: true,
  title: 'Parabolic Section: z = x + d',
  height: 460
)
```

For $d$ = {{dP}}, the vertex sits at {{[-dP / 2, 0, dP / 2]}}, the focus sits at {{[-dP / 4, 0, 3 * dP / 4]}}, and the focal length in the plane is $p = \frac{d}{2 \sqrt{2}}$ ≈ {{approximate(dP / (2 * sqrt(2)))}}.

## Hyperbolic Intersection ($m > 1$, $e > 1$)

Tilting steeper than the cone wall ($m > 1$) forces the plane $z = m x + d$ to pierce both the upper and lower nappes, producing the two unbounded branches of a hyperbola:

```math
mH := slider(1.6..3.2, initial: 2.0, step: 0.2, label: 'Plane slope m');
dH := slider(0.4..1.2, initial: 0.8, step: 0.1, label: 'Intercept d')
```

```math
tUp := acosh((3 * (mH^2 - 1) / dH + 1) / mH);
tLow := acosh((3 * (mH^2 - 1) / dH - 1) / mH);
plot3D(
  [
    coneUp,
    coneDown,
    plane(z - mH * x = dH, color: '#3b82f6', opacity: 0.35, label: 'Plane z = m·x + d'),
    parametric3D([dH * (cosh(t) - mH) / (mH^2 - 1), dH * sinh(t) / sqrt(mH^2 - 1), dH * (mH * cosh(t) - 1) / (mH^2 - 1)], t, range: -tUp..tUp, color: '#ef4444', width: 3.5, label: 'Upper branch'),
    parametric3D([-dH * (cosh(t) + mH) / (mH^2 - 1), dH * sinh(t) / sqrt(mH^2 - 1), -dH * (mH * cosh(t) + 1) / (mH^2 - 1)], t, range: -tLow..tLow, color: '#f97316', width: 3.5, label: 'Lower branch'),
    scatter3D([[dH * (1 - mH) / (mH^2 - 1), 0, dH / (mH + 1)], [-dH * (1 + mH) / (mH^2 - 1), 0, -dH / (mH - 1)]], size: 5.5, color: '#2563eb', labels: ['V₊', 'V₋'], label: 'Vertices')
  ],
  x: -3..3,
  y: -3..3,
  z: -3..3,
  equalAspect: true,
  title: 'Hyperbolic Section: z = m·x + d (m > 1)',
  height: 460
)
```

At $m$ = {{mH}} and $d$ = {{dH}}, the hyperbola has eccentricity $e$ = {{approximate(ecc(mH))}} (approaching $\sqrt{2}$ ≈ `1.414` for a vertical plane), transverse semi-axis $a$ = {{approximate(dH * sqrt(1 + mH^2) / (mH^2 - 1))}}, and conjugate semi-axis $b$ = {{approximate(dH / sqrt(mH^2 - 1))}}.

## All Four Conics in One Polar Plane

Placing one focus at the origin unifies all four non-degenerate conics in the cutting plane under a single polar equation with semi-latus rectum $\ell = 1$:

$$
r(\theta) = \frac{1}{1 + e \cos(\theta)}
$$

Comparing $e = 0$ (circle), $e = 0.6$ (ellipse), $e = 1$ (parabola), and $e = 1.6$ (hyperbola, both branches) in a single 2D coordinate frame shows how eccentricity controls the transition from closed orbits to escape trajectories:

```math
plot(
  [
    polar(1, theta, range: 0..2*pi, color: '#3b82f6', label: 'Circle (e = 0)'),
    polar(1 / (1 + 0.6 * cos(theta)), theta, range: 0..2*pi, color: '#10b981', label: 'Ellipse (e = 0.6)'),
    polar(1 / (1 + cos(theta)), theta, range: -2.4..2.4, color: '#f59e0b', label: 'Parabola (e = 1)'),
    polar(1 / (1 + 1.6 * cos(theta)), theta, range: -1.95..1.95, color: '#ef4444', label: 'Hyperbola (e = 1.6)'),
    polar(1 / (1 + 1.6 * cos(theta)), theta, range: 2.55..3.73, color: '#ef4444', label: 'Hyperbola (far branch)'),
    scatter([[0, 0]], size: 5.5, color: '#8b5cf6', label: 'Shared focus')
  ],
  x: -4..3,
  y: -3.5..3.5,
  equalAspect: true,
  title: 'Unified Polar Conic Family r(θ) = 1 / (1 + e·cos(θ))',
  height: 460
)
```
