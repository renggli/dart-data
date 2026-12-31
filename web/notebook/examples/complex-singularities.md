# Zeros, Poles & Essential Singularities

In complex analysis, a meromorphic function $f(z)$ is completely characterized by where it vanishes (**zeros**) and where it blows up (**poles**). Under OKLCH domain coloring, phase angle $arg(f(z))$ maps to hue and modulus $abs(f(z))$ maps to lightness — turning every zero into a dark point surrounded by a counterclockwise rainbow cycle, and every pole into a bright white flare surrounded by a clockwise cycle.

## 1. Fundamental Theorem of Algebra & Conjugate Roots

Every non-constant polynomial factors completely over the complex numbers. Define $p(z) = z^4 + 4$, solve $p(z) = 0$ for its four complex roots, and verify its factorization over real quadratics (Sophie Germain's identity):

```math
p(z) := z^4 + 4
```

```math
roots := solve(p(z) = 0, z)
```

```math
factored := factor(p(z))
```

```math
polar(1 + i)
```

The four roots sit at the vertices of a square {{roots}}, with real quadratic factorization {{factored}} and polar form of $1 + i$ equal to {{polar(1 + i)}}.

## 2. Interactive Zero–Pole Topology

Consider the rational function $w(z) = \frac{z^n - 1}{z^2 + 1}$, which places $n$ simple zeros symmetrically at the $n$-th roots of unity on the unit circle $abs(z) = 1$ and two fixed simple poles at $i$ and $-i$. Sweep $n$ or toggle iso-modulus contour rings directly above the domain coloring:

```math
n := slider(2..7, default: 3, step: 1, label: 'root order n');
showContours := toggle(true, label: 'modulus contours');
```

```math
plotcomplex((z^n - 1) / (z^2 + 1), z, re: -2.5..2.5, im: -2.5..2.5, contours: showContours, title: 'Zeros and Poles of (zⁿ − 1) / (z² + 1)', height: 550)
```

Watch what happens when $n = 4$: two of the four zeros land directly on top of the poles at `±i`, canceling them out and leaving only two zeros at `±1`!

## 3. 3D Analytic Modulus Landscape

In three dimensions, simple poles erupt into vertical chimneys of height $abs(f(z))$. Sweep the pole order $m$ of $f(z) = \frac{1}{z^m - 1}$ directly above the 3D landscape to watch $m$ evenly spaced chimneys arrange themselves around the unit circle:

```math
m := slider(2..6, default: 3, step: 1, label: 'pole order m')
```

```math
plotcomplex3d(1 / (z^m - 1), z, re: -2..2, im: -2..2, title: '3D Analytic Landscape |1 / (zᵐ − 1)|', height: 420)
```

## 4. Essential Singularities & Picard's Great Theorem

Unlike a pole of finite order where $abs(f(z))$ grows cleanly to infinity from every direction, the function $exp(1 / z)$ has an **essential singularity** at $z = 0$: approaching from the positive real axis shoots to `+∞` (white), approaching from the negative real axis collapses to $0$ (black), and along the imaginary axis it oscillates infinitely fast around $abs(w) = 1$. By Picard's Great Theorem, every punctured neighborhood of $z = 0$ assumes every complex value (except $0$) infinitely many times:

```math
plotcomplex(exp(1 / z), z, re: -1.5..1.5, im: -1.5..1.5, title: 'Essential Singularity exp(1/z)', height: 550)
```

## 5. Multi-Valued Branch Cuts

The complex logarithm $ln(z) = ln(abs(z)) + i * arg(z)$ is inherently multi-valued because looping once around the origin increases $arg(z)$ by $2 * pi$. Choosing the principal branch `-π < arg(z) ≤ π` introduces a sharp **branch cut** discontinuity along the negative real axis, clearly visible as a seam in the color field:

```math
plotcomplex(ln(z), z, re: -3..3, im: -3..3, title: 'Principal Branch Cut of ln(z)', height: 520)
```
