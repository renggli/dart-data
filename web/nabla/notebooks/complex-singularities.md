---
title: Zeros, Poles & Essential Singularities
description: Visual domain-coloring color key and monomial guide, complex polynomial factorization, interactive zero-pole topology, 3D pole chimneys, essential singularities, and logarithmic branch cuts.
---

# Zeros, Poles & Essential Singularities

A complex function $w = f(z)$ maps a 2D input plane ($z = x + i y$) to a 2D output plane, so a complete graph would require four dimensions. **Domain coloring** displays the entire 2D output at each point $z$ using color:

- **Hue (color wheel)** encodes the phase angle $arg(f(z))$ on a perceptually uniform color wheel, so brightness reflects magnitude alone rather than making yellow look brighter than blue.
- **Brightness (lightness)** encodes the magnitude $abs(f(z))$, darkening smoothly to **black** at $0$ (zeros) and brightening toward **white** as $abs(f(z))$ grows toward $\infty$ (poles).
- **Contour rings** (`contours: true`) mark every power-of-2 doubling in magnitude (`|f(z)| = …, 1/4, 1/2, 1, 2, 4, …`), providing a logarithmic elevation scale.
- **Winding direction** distinguishes zeros from poles: tracing a small counterclockwise loop around a **zero** of multiplicity $k$ cycles through all hues $k$ times counterclockwise, whereas looping around a **pole** of order $k$ cycles through all hues $k$ times in the **opposite (clockwise)** direction.

## Reading Domain Coloring: Color Key & Monomials

Before analyzing complicated functions, plot the identity map $f(z) = z$. Because every output equals its own input position, this graph serves as the exact color legend for every domain-coloring plot in the notebook:

```math
showKeyContours := toggle(true, label: 'Power-of-2 contours')
```

```math
plot(complex(z, z, contours: showKeyContours), x: -3..3, y: -3..3, title: 'Color Key: Identity Map f(z) = z', height: 520)
```

Read the four compass directions directly off the color wheel: positive real values (`+1`, angle `0`) are warm magenta-red, positive imaginary values (`+i`, angle `+π/2`) are yellow-green, negative real values (`−1`, angle `±π`) are cyan-teal, and negative imaginary values (`−i`, angle `−π/2`) are blue-violet. The origin $z = 0$ is pure black, brightness rises outward, and the concentric sawtooth rings sit at radii `|z| = 1/2, 1, 2`.

Switch between monomial zeros ($z^k$) and poles ($1/z^k$) to see multiplicity and winding direction in action:

```math
monomial := select([z, z^2, z^3, 1 / z, 1 / z^2], labels: ['z', 'z²', 'z³', '1/z', '1/z²'], style: 'segmented', initial: 1, label: 'Monomial f(z)')
```

```math
plot(complex(monomial, z), x: -2.5..2.5, y: -2.5..2.5, title: 'Zeros (zᵏ) vs. Poles (1 / zᵏ)', height: 520)
```

Compare how the patterns change:

- For $z^2$ and $z^3$, the full rainbow repeats $2$ and $3$ times counterclockwise around the black zero at $0$, and the power-of-2 contour rings pack closer together as the modulus grows faster.
- For $1 / z$ and $1 / z^2$, brightness inverts (the origin is a bright **white** pole fading outward toward dark infinity) and the rainbow winds **clockwise**.

## Fundamental Theorem of Algebra & Conjugate Roots

Every non-constant polynomial factors completely over the complex numbers. Define $p(z) = z^4 + 4$, find its four complex roots on the vertices of a square, factor it over real quadratics (Sophie Germain's identity), and express $1 + i$ in polar coordinates `[r, θ]`:

```math
p(z) := z^4 + 4
```

```math
solve(p(z) = 0, z)
```

```math
factor(p(z))
```

```math
polarCoordinates(1 + i)
```

## Interactive Zero–Pole Topology

Consider the rational function $w(z) = \frac{z^n - 1}{z^2 + 1}$, which places $n$ simple zeros symmetrically at the $n$-th roots of unity on the unit circle $abs(z) = 1$ and two fixed simple poles at $i$ and $-i$. Sweep $n$ or toggle iso-modulus contour rings below:

```math
n := slider(2..7, initial: 3, step: 1, label: 'Root order n');
showContours := toggle(true, label: 'Modulus contours')
```

```math
plot(
  [
    complex((z^n - 1) / (z^2 + 1), z, contours: showContours),
    circle(1, center: [0, 0], dashed: true, color: '#ffffff', label: 'Unit circle |z| = 1')
  ],
  x: -2.5..2.5,
  y: -2.5..2.5,
  title: 'Zeros and Poles of (zⁿ − 1) / (z² + 1)',
  height: 550
)
```

Watch what happens when $n = 4$: two of the four zeros land directly on top of the poles at `±i`, canceling them out and leaving only two zeros at `±1`.

## 3D Analytic Modulus Landscape

In three dimensions, simple poles erupt into vertical chimneys of height $abs(f(z))$. Sweep the pole order $m$ of $f(z) = \frac{1}{z^m - 1}$ to watch $m$ evenly spaced chimneys arrange themselves around the unit circle:

```math
m := slider(2..6, initial: 3, step: 1, label: 'Pole order m')
```

```math
plot3D(complex3D(1 / (z^m - 1), z), x: -2..2, y: -2..2, title: '3D Analytic Landscape |1 / (zᵐ − 1)|', height: 420)
```

## Essential Singularities & Picard's Great Theorem

Unlike a pole of finite order where $abs(f(z))$ grows uniformly to infinity from every direction, $exp(1 / z)$ has an **essential singularity** at $z = 0$: approaching from the positive real axis shoots to $+\infty$ (white), approaching from the negative real axis collapses to $0$ (black), and along the imaginary axis it oscillates infinitely fast around $abs(w) = 1$. By Picard's Great Theorem, every punctured neighborhood of $z = 0$ assumes every complex value (except $0$) infinitely many times:

```math
plot(complex(exp(1 / z), z), x: -1.5..1.5, y: -1.5..1.5, title: 'Essential Singularity exp(1/z)', height: 550)
```

## Multi-Valued Branch Cuts

The complex logarithm $\ln(z) = \ln(abs(z)) + i \cdot arg(z)$ is inherently multi-valued because looping once around the origin increases $arg(z)$ by $2 \pi$. Choosing the principal branch `-π < arg(z) ≤ π` introduces a sharp **branch cut** discontinuity along the negative real axis, clearly visible as a seam in the color field:

```math
plot(complex(ln(z), z), x: -3..3, y: -3..3, title: 'Principal Branch Cut of ln(z)', height: 520)
```
