# Rolling Circles: Epicycloids & Spirographs

Roll a circle of radius $r$ without slipping around the outside or inside of a fixed circle of radius $R$, and trace a pen attached to the rolling circle. This simple mechanical linkage generates **epicycloids**, **hypocycloids**, and **spirograph trochoids** — classical curves unifying gear teeth, optical caustics, and planetary epicycles.

## 1. Epicycloids: Rolling Around the Outside

When a circle of radius $r = 1$ rolls outside a fixed circle of radius $R = k$, a point on its rim traces a **$k$-cusped epicycloid**:

$$
x(t) = (k + 1) \cos(t) - \cos((k + 1) t)
$$

$$
y(t) = (k + 1) \sin(t) - \sin((k + 1) t)
$$

Sweep the cusp count $k$ directly above the plot:
- $k = 1$ traces the single-cusped **cardioid** (the bright caustic seen inside a coffee mug!)
- $k = 2$ traces the twin-cusped **nephroid**
- Higher $k$ bloom into symmetric multi-cusped gears

```math
k := slider(1..7, default: 3, step: 1, label: 'epicycloid cusps k')
```

```math
parametric((k + 1) * cos(t) - cos((k + 1) * t), (k + 1) * sin(t) - sin((k + 1) * t), t, t: 0..2*pi, title: 'k-Cusped Epicycloid', height: 500)
```

## 2. Hypocycloids: Rolling Inside the Circle

Rolling the smaller circle *inside* a fixed circle of radius $m$ reverses the inner rotation and creates an **$m$-cusped hypocycloid** bounded inside $abs(z) <= m$. Sweep $m$ directly above to inspect the triangular **deltoid** ($m = 3$), the diamond-like **astroid** ($m = 4$), and higher star polygons:

```math
m := slider(3..7, default: 4, step: 1, label: 'hypocycloid cusps m')
```

```math
parametric((m - 1) * cos(t) + cos((m - 1) * t), (m - 1) * sin(t) - sin((m - 1) * t), t, t: 0..2*pi, title: 'm-Cusped Hypocycloid', height: 500)
```

## 3. Spirograph Hypotrochoids & Pen Offset

Instead of placing the pen right on the rim ($d = 1$), offset the pen to radius $d$ from the rolling circle's center. Adjust the lobe count $m$ and pen offset $d$ directly above the plot to watch sharp cusps ($d = 1$) soften into rounded stars ($d < 1$) or unfurl into looped spirograph rosettes ($d > 1$):

```math
lobes := slider(3..7, default: 5, step: 1, label: 'lobes m');
d := slider(0.2..2.2, default: 1.4, step: 0.1, label: 'pen offset d');
```

```math
parametric((lobes - 1) * cos(t) + d * cos((lobes - 1) * t), (lobes - 1) * sin(t) - d * sin((lobes - 1) * t), t, t: 0..2*pi, title: 'Spirograph Hypotrochoid (Offset d)', height: 500)
```

## 4. Exact Arc Length of the Astroid

The 4-cusp astroid scaled to unit radius has the remarkably clean parameterization $x(t) = cos(t)^3$, $y(t) = sin(t)^3$. Differentiate both coordinates symbolically to verify that its speed simplifies to $3 * sin(t) * cos(t)$ on the first quadrant `[0, π/2]`:

```math
dx := diff(cos(t)^3, t)
```

```math
dy := diff(sin(t)^3, t)
```

```math
speedSq := trigsimplify(factor(dx^2 + dy^2))
```

```math
quadArc := integrate(3 * sin(t) * cos(t), t, 0..pi/2)
```

```math
fullArcNum := nintegrate(sqrt(9 * cos(t)^4 * sin(t)^2 + 9 * sin(t)^4 * cos(t)^2), t, 0..2*pi)
```

With $\left(\frac{dx}{dt}\right)^2 + \left(\frac{dy}{dt}\right)^2$ = {{speedSq}}, one quadrant has exact arc length {{quadArc}}, giving total perimeter $4 * 3 / 2 = 6$ — matching full-circle numerical quadrature {{fullArcNum}}.
