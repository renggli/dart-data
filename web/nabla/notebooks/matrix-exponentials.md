---
title: Matrix Functions & Linear Dynamical Systems
description: Principal matrix exponential, square root, and logarithm, interactive linear phase-plane stability transitions, and continuous state-transition spirals.
---

# Matrix Functions & Linear Dynamical Systems

Just as scalar functions expand in convergent power series, **matrix functions** lift the exponential, square root, and logarithm to square matrices:

$$
e^{A t} = \sum_{k=0}^{\infty} \frac{(A t)^k}{k!}
$$

The matrix exponential is the exact propagator of every coupled constant-coefficient linear system $\frac{dx}{dt} = A x$, turning matrix algebra directly into geometric phase-plane flow.

## Principal Square Root, Logarithm & Exponential

For a symmetric positive-definite matrix $P$, the principal matrix exponential `expm(P)`, square root `sqrtm(P)`, and logarithm `logm(P)` preserve symmetry and satisfy the exact scalar inverse identities:

```math
P := [[4, 1], [1, 3]]
```

```math
expm(P)
```

```math
S := sqrtm(P)
```

```math
L := logm(P)
```

Verify directly that squaring `sqrtm(P)` and exponentiating `logm(P)` both recover $P$:

```math
S * S
```

```math
expm(L)
```

## Phase Portrait & State Transition Orbit

Consider a 2D coupled linear dynamical system driven by the spiral-rotation generator `A = [[a, -b], [b, a]]`:

$$
\frac{dx}{dt} = a x - b y
$$

$$
\frac{dy}{dt} = b x + a y
$$

Its eigenvalues are `λ = a ± i·b`: the real part $a$ controls radial stability while the imaginary part $b$ sets angular rotation speed. Starting from `(x₀, y₀) = (1, 0)`, the exact state at time $t$ is the first column of the **state transition matrix** `Φ(t) = exp(A·t)`. Sweep $a$, $b$, and the time horizon $t_0$ below to watch the propagator matrix and the phase-plane trajectory evolve together:
- $a < 0$: trajectories spiral inward toward an asymptotically **stable focus**
- $a = 0$: trajectories close into concentric **neutrally stable centers**
- $a > 0$: trajectories spiral outward from an **unstable source**

```math
a := slider(-0.8..0.4, initial: -0.3, step: 0.1, label: 'Growth rate a');
b := slider(0.5..3, initial: 1.5, step: 0.25, label: 'Rotation speed b');
t0 := slider(0.5..6, initial: 4, step: 0.25, label: 'Time horizon t₀')
```

```math
expm([[a * t0, -b * t0], [b * t0, a * t0]])
```

```math
endPt := [exp(a * t0) * cos(b * t0), exp(a * t0) * sin(b * t0)];
plot(
  [
    vectorField([a * x - b * y, b * x + a * y], [x, y], grid: 16),
    parametric([exp(a * t) * cos(b * t), exp(a * t) * sin(b * t)], t, range: 0..t0, color: '#ef4444', width: 2.5, label: 'Orbit exp(A·t)·x₀'),
    scatter([[1, 0]], color: '#10b981', size: 6, label: 'Start x₀ = (1, 0)'),
    scatter([endPt], color: '#ef4444', size: 6, label: 'State x(t₀)')
  ],
  x: -3..3,
  y: -3..3,
  title: 'Linear Phase Portrait & State-Transition Trajectory',
  height: 480
)
```

At $t_0$ = {{t0}}, the trajectory endpoint {{endPt}} matches the first column of `expm(A * t₀)`: every point along the spiral is the matrix exponential acting on `(1, 0)`.
