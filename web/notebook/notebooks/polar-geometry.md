# Polar Curves, Roses & Spirals

In polar coordinates, a curve $r(theta)$ sweeps out Cartesian points $x = r(theta) * cos(theta)$ and $y = r(theta) * sin(theta)$ as the angle $theta$ turns around the origin. Whenever $r(theta)$ turns negative, the point reflects across the origin into the opposite quadrant — a simple geometric rule that produces rich petal symmetries, inner loops, and spirals.

## 1. Smooth k-Petal Roses

The classical rose $r(theta) = cos(k * theta)$ produces $k$ petals when $k$ is odd, yet **$2 * k$ petals when $k$ is even**, because negative lobes reflect across the origin to fill the gaps between positive lobes. Squaring the half-angle yields:

$$
r(\theta) = \frac{1 + \cos(k \theta)}{2}
$$

which equals `cos(k * t / 2)^2`, stays strictly non-negative everywhere, and therefore traces **exactly $k$ petals** for every integer $k$ — even or odd. Sweep $k$ or toggle the polar grid directly above the plot:

```math
k := slider(2..7, default: 4, step: 1, label: 'petals k');
showGrid := toggle(true, label: 'polar grid');
```

```math
polarplot(cos(k * t / 2)^2, t, t: 0..2*pi, grid: showGrid, title: 'Smooth k-Petal Rose r = cos²(k·θ/2)', height: 500)
```

## 2. Limaçons, Cardioids & the Four Geometric Regimes

Adding a constant radial offset $a$ to a cosine circle generates the **limaçon family** $r(theta) = a + cos(theta)$. Drag $a$ directly above the plot through all four topological regimes:
- `0 < a < 1`: $r$ dips negative, folding a self-intersecting **inner loop**
- $a = 1$: the loop shrinks to the sharp cusp of a **cardioid**
- `1 < a < 2`: the curve becomes softly **dimpled** around the origin
- $a >= 2$: the curve becomes strictly **convex**

```math
a := slider(0.2..2.2, default: 1, step: 0.1, label: 'offset a')
```

```math
polarplot(a + cos(t), t, t: 0..2*pi, grid: showGrid, title: 'Limaçon Family r = a + cos(θ)', height: 500)
```

## 3. Logarithmic vs. Archimedean Spirals

An **Archimedean spiral** $r(theta) = c * theta$ maintains constant radial spacing between successive turns, whereas a **logarithmic spiral** $r(theta) = exp(b * theta)$ is self-similar at every scale and crosses every radial ray at a constant pitch angle. Sweep the logarithmic growth rate $b$ directly above the two-turn spiral:

```math
b := slider(0.05..0.3, default: 0.15, step: 0.025, label: 'spiral growth rate b')
```

```math
polarplot(exp(b * t), t, t: 0..4*pi, grid: showGrid, title: 'Self-Similar Logarithmic Spiral r = e^(b·θ)', height: 480)
```

Compare four iconic polar curves over two full revolutions (`0..4*pi`) with the interactive selector below:

```math
curve := select([1 + cos(t), exp(0.15 * t), t / (2 * pi), 1 + 0.5 * cos(5 * t)], default: 2, label: 'polar curve r(θ)')
```

```math
polarplot(curve, t, t: 0..4*pi, grid: showGrid, title: 'Interactive Polar Curve Gallery', height: 480)
```

## 4. Exact Polar Area & Cardioid Arc Length

The area swept out by a polar curve integrates infinitesimal triangular wedges `1/2 · r(θ)² dθ`, while arc length integrates $\sqrt{r^2 + \left(\frac{dr}{d\theta}\right)^2}$ over one revolution:

$$
A = \frac{1}{2} \int_0^{2 \pi} r(\theta)^2 \, d\theta
$$

Compute exact areas for the cardioid and 4-petal rose alongside numerical quadrature for the cardioid perimeter:

```math
cardioidArea := integrate(1/2 * (1 + cos(t))^2, t, 0..2*pi)
```

```math
roseArea := integrate(1/2 * ((1 + cos(4 * t)) / 2)^2, t, 0..2*pi)
```

```math
cardioidArc := nintegrate(sqrt((1 + cos(t))^2 + (-sin(t))^2), t, 0..2*pi)
```

The cardioid $1 + cos(theta)$ encloses exact area {{cardioidArea}} ($1.5$ times the unit circle) and has total perimeter {{cardioidArc}} (exactly $8$), while the smooth 4-petal rose encloses exact area {{roseArea}}.
