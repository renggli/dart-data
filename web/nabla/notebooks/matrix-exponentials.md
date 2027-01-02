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

## Phase Portraits of Coupled Linear Systems

Consider a 2D coupled linear dynamical system driven by the spiral-rotation generator `A = [[a, -b], [b, a]]`:

$$
\frac{dx}{dt} = a x - b y
$$

$$
\frac{dy}{dt} = b x + a y
$$

Its eigenvalues are `λ = a ± i·b`: the real part $a$ controls radial stability while the imaginary part $b$ sets angular rotation speed. Sweep $a$ across zero below to witness the classic stability transition:
- $a < 0$: trajectories spiral inward toward an asymptotically **stable focus**
- $a = 0$: trajectories close into concentric **neutrally stable centers**
- $a > 0$: trajectories spiral outward from an **unstable source**

```math
a := slider(-1..0.6, initial: -0.3, step: 0.1, label: 'Growth rate a');
b := slider(0.5..3, initial: 1.5, step: 0.25, label: 'Rotation speed b')
```

```math
plot(vectorField([a * x - b * y, b * x + a * y], [x, y]), x: -3..3, y: -3..3, title: 'Linear Phase Portrait dx/dt = A·x', height: 460)
```

## Exact State Transition Matrix & Orbital Spiral

Starting from `(x₀, y₀) = (1, 0)`, the exact state at time $t$ is given by multiplying the initial state by the **state transition matrix** `Φ(t) = exp(A·t)`, whose first column traces `(e^(a·t) cos(b·t), e^(a·t) sin(b·t))`. Slide the time horizon $t_0$ to watch the propagator matrix and the traced arc evolve together up to $t = t_0$:

```math
t0 := slider(0.5..10, initial: 4, step: 0.25, label: 'Time horizon t₀')
```

```math
expm([[a * t0, -b * t0], [b * t0, a * t0]])
```

```math
plot(parametric([exp(a * t) * cos(b * t), exp(a * t) * sin(b * t)], t, range: 0..t0), title: 'Continuous Solution Trajectory x(t) = exp(A·t) · x₀', height: 480)
```

At $t_0$ = {{t0}}, the trajectory endpoint {{[exp(a * t0) * cos(b * t0), exp(a * t0) * sin(b * t0)]}} matches the first column of `expm(A * t₀)` — every point on the spiral is the matrix exponential acting on `(1, 0)`.
