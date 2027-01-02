---
title: Bessel Functions & Circular Waves
description: Interactive cylindrical order explorer with asymptotic envelopes, drumhead overtone zeros, and 3D circular membrane modes.
---

# Bessel Functions & Circular Waves

When the wave or heat equation is solved in cylindrical or polar coordinates (for example, vibrations of a circular drumhead, ripples in a round dish, or modes in a coaxial waveguide), the radial profile obeys Bessel's differential equation:

$$
x^2 \frac{d^2 y}{dx^2} + x \frac{dy}{dx} + (x^2 - \nu^2) y = 0
$$

Its bounded solutions at the origin are the Bessel functions of the first kind, $besselJ(\nu, x)$, which behave like damped sinusoids whose amplitude decays as $1 / \sqrt{x}$.

## Interactive Order Explorer & Asymptotic Envelope

Sweep the integer order $\nu$ to compare $besselJ(\nu, x)$ against the fundamental mode $besselJ(0, x)$ and the shared asymptotic envelope ±$\sqrt{\frac{2}{\pi x}}$:

```math
nu := slider(1..6, initial: 1, step: 1, label: 'Bessel order ν')
```

```math
plot(
  [
    curve(besselJ(0, x), label: 'J₀(x)', color: '#3b82f6'),
    curve(besselJ(nu, x), label: 'Jν(x)', color: '#ef4444'),
    curve(sqrt(2 / (pi * x)), label: '+√(2/πx)', dashed: true, color: '#94a3b8'),
    curve(-sqrt(2 / (pi * x)), label: '−√(2/πx)', dashed: true, color: '#94a3b8')
  ],
  x: 0.25..18,
  y: -1.1..1.1,
  title: 'Bessel Function Jν(x) vs. J₀(x) and Asymptotic Envelope',
  height: 420
)
```

As $\nu$ grows, $besselJ(\nu, x)$ stays flat near zero for progressively larger $x$ (behaving like $x^{\nu} / (2^{\nu} \nu!)$ near the origin) before waking up near $x$ ≈ $\nu$ and settling inside the $\sqrt{\frac{2}{\pi x}}$ envelope.

## Zeros of J₀(x) & Drumhead Overtone Ratios

A circular membrane clamped at radius $R = 1$ can only vibrate at radial wavenumbers $k$ satisfying $besselJ(0, k) = 0$. Locate the first four radial zeros numerically with `numericSolve` and mark them directly on $besselJ(0, x)$:

```math
z1 := numericSolve(besselJ(0, x) = 0, x, range: 2..3);
z2 := numericSolve(besselJ(0, x) = 0, x, range: 5..6);
z3 := numericSolve(besselJ(0, x) = 0, x, range: 8..9);
z4 := numericSolve(besselJ(0, x) = 0, x, range: 11..12.5)
```

```math
plot(
  [
    curve(besselJ(0, x), label: 'J₀(x)', color: '#3b82f6'),
    horizontal(0, color: '#94a3b8'),
    scatter([[z1, 0], [z2, 0], [z3, 0], [z4, 0]], label: 'Radial zeros j₀,ₖ', color: '#ef4444', size: 6)
  ],
  x: 0..14,
  title: 'First Four Zeros of J₀(x)',
  height: 360
)
```

| Mode | Zero $z_k$ | Ratio to Fundamental $z_k / z_1$ |
| --- | --- | --- |
| Fundamental ($k = 1$) | {{z1}} | 1 |
| 1st overtone ($k = 2$) | {{z2}} | {{z2 / z1}} |
| 2nd overtone ($k = 3$) | {{z3}} | {{z3 / z1}} |
| 3rd overtone ($k = 4$) | {{z4}} | {{z4 / z1}} |

Unlike a guitar string whose overtone ratios are exact integers `2, 3, 4, ...`, a circular drumhead's axisymmetric overtones fall at irrational ratios, which is why drums sound percussive rather than harmonically pitched.

## Radially Symmetric Circular Drumhead in 3D

Select which radial eigenmode excites the axisymmetric standing wave `J₀(k·r)` on the unit disk $r \le 1$, where the clamped rim $r = 1$ sits on the $k$-th zero contour enclosing $k - 1$ interior concentric nodal rings:

```math
kMode := select([z1, z2, z3, z4], labels: ['j₀,₁ (2.405)', 'j₀,₂ (5.520)', 'j₀,₃ (8.654)', 'j₀,₄ (11.792)'], style: 'segmented', initial: 1, label: 'Radial mode')
```

```math
plot3D(
  [
    parametric3D([r * cos(theta), r * sin(theta), besselJ(0, kMode * r)], [r, theta], range: [0..1, 0..2*pi], colormap: 'coolwarm', label: 'Membrane'),
    parametric3D([cos(t), sin(t), 0], t, range: 0..2*pi, color: '#f59e0b', width: 3, label: 'Clamped rim'),
    plane(z = 0, opacity: 0.2, color: '#94a3b8', label: 'Nodal plane z = 0')
  ],
  x: -1..1,
  y: -1..1,
  z: -0.6..1.1,
  title: 'Axisymmetric Circular Membrane Standing Wave',
  height: 440
)
```

```math
plot(
  [
    scalarField(besselJ(0, kMode * sqrt(x^2 + y^2)), [x, y], colormap: 'coolwarm'),
    circle(1, center: [0, 0], color: '#10b981', dashed: true, label: 'Clamped rim r = 1')
  ],
  x: -1.1..1.1,
  y: -1.1..1.1,
  title: 'Concentric Nodal Rings of J₀(k·r)',
  height: 460
)
```
