# Bessel Functions & Circular Waves

When the wave or heat equation is solved in cylindrical or polar coordinates — such as vibrations of a circular drumhead, ripples in a round dish, or electromagnetic waves inside a coaxial waveguide — the radial profile obeys Bessel's differential equation:

$$
x^2 \frac{d^2 y}{dx^2} + x \frac{dy}{dx} + (x^2 - \nu^2) y = 0
$$

Its bounded solutions at the origin are the Bessel functions of the first kind, $besselJ(nu, x)$, which behave like damped sinusoids whose amplitude decays as $1 / sqrt(x)$.

## 1. Interactive Order Explorer & Asymptotic Envelope

Sweep the integer order $nu$ directly above the graph to compare $besselJ(nu, x)$ against the fundamental mode $besselJ(0, x)$ and the shared asymptotic envelope `±√(2 / (πx))`:

```math
nu := slider(1..6, default: 1, step: 1, label: 'Bessel order ν')
```

```math
plot([besselJ(0, x), besselJ(nu, x), sqrt(2 / (pi * x)), -sqrt(2 / (pi * x))], x, x: 0.25..18, y: -1.1..1.1, title: 'Bessel Function Jν(x) vs. J₀(x) and Asymptotic Envelope', height: 420)
```

Notice two striking features as $nu$ grows: $besselJ(nu, x)$ stays flat near zero for progressively larger $x$ (behaving like $x^nu / (2^nu * nu!)$ near the origin) before waking up near $x$ ≈ $nu$ and settling cleanly inside the $sqrt(2 / (pi * x))$ envelope.

## 2. Comparing the First Three Cylindrical Harmonics

Plot $besselJ(0, x)$, $besselJ(1, x)$, and $besselJ(2, x)$ together to observe how their zeros strictly interlace along the positive real axis:

```math
plot([besselJ(0, x), besselJ(1, x), besselJ(2, x)], x, x: 0..16, title: 'Interlacing Cylindrical Harmonics J₀, J₁, J₂', height: 380)
```

## 3. Zeros of J₀(x) & Drumhead Overtone Ratios

A circular membrane clamped at radius $R = 1$ can only vibrate at radial wavenumbers $k$ satisfying $besselJ(0, k) = 0$. Locate the first three radial zeros numerically with `nsolve`:

```math
z1 := nsolve(besselJ(0, x) = 0, x, range: 2..3)
```

```math
z2 := nsolve(besselJ(0, x) = 0, x, range: 5..6)
```

```math
z3 := nsolve(besselJ(0, x) = 0, x, range: 8..9)
```

```math
[z2 / z1, z3 / z1]
```

The first three radial zeros sit at $z_1$ ≈ {{z1}}, $z_2$ ≈ {{z2}}, and $z_3$ ≈ {{z3}}. Unlike a guitar string whose overtone ratios are exact integers `2, 3, 4, ...`, a circular drumhead's axisymmetric overtones fall at the irrational ratios {{z2 / z1}} and {{z3 / z1}} — explaining why drums sound percussive rather than harmonically pitched.

## 4. Radially Symmetric Circular Drumhead in 3D

Select which radial eigenmode $j_{0,k}$ excites the axisymmetric Bessel standing wave `J₀(k·r)` across `[-1, 1] × [-1, 1]`, where the clamped unit circle $x^2 + y^2 = 1$ sits cleanly on the $k$-th zero contour enclosing `k - 1` interior concentric nodal rings:

```math
kMode := select([2.4048, 5.5201, 8.6537, 11.7915], default: 1, label: 'radial wavenumber j₀,ₖ')
```

```math
plot3d(besselJ(0, kMode * sqrt(x^2 + y^2)), x, y, x: -1..1, y: -1..1, title: 'Axisymmetric Circular Membrane Standing Wave', height: 420)
```

```math
heatmap(besselJ(0, kMode * sqrt(x^2 + y^2)), x, y, x: -1..1, y: -1..1, title: 'Concentric Nodal Rings of J₀(k·r)', height: 460)
```
