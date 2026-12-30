# Polar Curves, Rose Symmetry & Spirals

In polar coordinates, a curve $r(theta)$ sweeps out Cartesian points $x = r * cos(theta)$ and $y = r * sin(theta)$ as the angle $theta$ turns around the origin. Whenever $r(theta)$ turns negative, the point reflects across the origin into the opposite quadrant — a simple rule that creates surprising symmetries.

## Smooth k-Petal Roses

The classical rose $r(theta) = cos(k * theta)$ produces $k$ petals when $k$ is odd, but **$2 * k$ petals when $k$ is even**, because negative lobes reflect across the origin to fill the gaps between positive lobes. Squaring the half-angle gives:

$$
\frac{1 + \cos(k \theta)}{2}
$$

which is equal to `cos(k * t / 2)^2`, stays strictly non-negative everywhere, and therefore traces **exactly `k` petals** for every integer `k` — even or odd. Toggle the polar grid or sweep `k` below:

```math
k := slider(2..7, default: 4, step: 1, label: 'petals k');
showGrid := toggle(true, label: 'polar grid');
```

```math
polarplot(cos(k * t / 2)^2, t, t: 0..2*pi, grid: showGrid, title: 'Smooth k-Petal Rose r = cos²(k·θ/2)')
```

## Limaçons, Cardioids & Inner Loops

Adding a constant offset $a$ to a cosine circle produces the **limaçon family** $r(theta) = a + cos(theta)$. Drag `a` through its four distinct geometric regimes:

- `0 < a < 1` — `r` dips negative, creating a self-intersecting **inner loop**
- `a = 1` — the loop collapses into the sharp cusp of a **cardioid**
- `1 < a < 2` — the curve is **dimpled** around the origin
- `a >= 2` — the curve becomes strictly **convex**

```math
a := slider(0.2..2.2, default: 1, step: 0.1, label: 'offset a')
```

```math
polarplot(a + cos(t), t, t: 0..2*pi, grid: showGrid, title: 'Limaçon Family r = a + cos(θ)')
```

## Spirals & Classical Polar Gallery

Over two full turns (`0..4*pi`), compare four iconic polar curves: the **cardioid** `1 + cos(t)`, the self-similar **logarithmic spiral** `exp(0.15 * t)` (which crosses every radial ray at a constant angle), the uniformly spaced **Archimedean spiral** `t / (2 * pi)`, and a five-lobed **star curve** `1 + 0.5 * cos(5 * t)`:

```math
curve := select([1 + cos(t), exp(0.15 * t), t / (2 * pi), 1 + 0.5 * cos(5 * t)], default: 1, label: 'polar curve r(θ)')
```

```math
polarplot(curve, t, t: 0..4*pi, grid: showGrid, title: 'Interactive Polar Curve Gallery')
```

## Exact Polar Area & Cardioid Arc Length

Area swept out by a polar curve integrates infinitesimal wedges `1/2 * r(t)^2 dt`, while arc length integrates `sqrt(r(t)^2 + r'(t)^2) dt` over one period `0..2*pi`:

```math
integrate(1/2 * (1 + cos(t))^2, t, 0..2*pi)
```

```math
integrate(1/2 * ((1 + cos(4 * t)) / 2)^2, t, 0..2*pi)
```

```math
nintegrate(sqrt((1 + cos(t))^2 + (-sin(t))^2), t, 0..2*pi)
```

The cardioid $1 + cos(t)$ encloses exact area {{r[4]}} (1.5 times the unit circle) and has perimeter {{r[6]}} (exactly `8`), while the smooth 4-petal rose encloses exact area {{r[5]}}.
