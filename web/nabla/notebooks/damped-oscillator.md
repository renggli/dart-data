---
title: The Damped Harmonic Oscillator
description: Interactive underdamped envelopes, symbolic velocity and first turning point, semi-log energy decay, phase-space spirals, damped pendulum portraits, and s-plane poles.
---

# The Damped Harmonic Oscillator

A mass-spring-damper system with viscous damping coefficient $\gamma$ and angular frequency $\omega$ obeys the second-order linear equation of motion:

$$
\frac{d^2 x}{dt^2} + 2 \gamma \frac{dx}{dt} + (\gamma^2 + \omega^2) x = 0
$$

Starting from equilibrium with an initial impulse, the underdamped displacement oscillates inside the decaying exponential envelope ±$e^{-\gamma t}$.

## Interactive Displacement & Decay Envelope

Adjust damping $\gamma$ and angular frequency $\omega$ to watch the oscillation squeeze inside its exponential envelope $e^{-\gamma t}$:

```math
gamma := slider(0.05..1, initial: 0.2, step: 0.05, label: 'Damping γ');
omega := slider(0.5..5, initial: 2, step: 0.25, label: 'Frequency ω')
```

```math
f(t) := exp(-gamma * t) * sin(omega * t)
```

```math
plot(
  [
    curve(f(t), label: 'Displacement x(t)', color: '#3b82f6'),
    curve(exp(-gamma * t), label: '+e⁻ᵞᵗ envelope', dashed: true, color: '#94a3b8'),
    curve(-exp(-gamma * t), label: '−e⁻ᵞᵗ envelope', dashed: true, color: '#94a3b8')
  ],
  x: 0..12,
  title: 'Underdamped Displacement & Exponential Envelope',
  height: 400
)
```

## Velocity, Acceleration & First Turning Point

Differentiate $f(t)$ symbolically to obtain instantaneous velocity $v(t) = \frac{df}{dt}$ and acceleration $a(t) = \frac{d^2 f}{dt^2}$:

```math
v(t) := derivative(f(t), t)
```

```math
derivative(f(t), t, order: 2)
```

The first peak occurs where velocity crosses zero on `[0, π/ω]`:

```math
tPeak := numericSolve(v(t) = 0, t, range: 0..pi/omega)
```

At $t_p$ = {{tPeak}}, the oscillator reaches its maximum deflection $f(t_p)$ = {{f(tPeak)}} before reversing direction.

## Energy Dissipation on a Semi-Log Scale

Because the oscillation amplitude decays as $e^{-\gamma t}$, the mechanical energy envelope falls proportionally to $e^{-2 \gamma t}$. Plotting the envelope on a logarithmic vertical scale (`yScale: 'log'`) converts exponential dissipation into a straight line of slope $-2 \gamma$:

```math
plot(exp(-2 * gamma * t), x: 0..10, yScale: 'log', yLabel: 'Energy Envelope', title: 'Exponential Energy Decay (Semi-Log)', height: 360)
```

## Phase-Space Spiral & Nonlinear Pendulum Portrait

Plotting position against velocity `(f(t), v(t))` traces an inward phase-space spiral converging onto the stable equilibrium at the origin `(0, 0)`:

```math
plot(
  [
    parametric([f(t), v(t)], t, range: 0..12, color: '#3b82f6', label: 'Trajectory (x(t), v(t))'),
    scatter([[0, v(0)]], color: '#ef4444', size: 6, label: 'Initial impulse'),
    scatter([[0, 0]], color: '#10b981', size: 6, label: 'Equilibrium (0, 0)')
  ],
  title: 'Phase-Space Trajectory (x(t), v(t))',
  height: 480
)
```

For large deflections, a physical pendulum replaces the linear restoring force $-x$ with $-\sin(x)$. Sweep friction $c$ below to see how the damped pendulum's phase portrait transitions from undamped closed orbits ($c = 0$) into spiral attractors separated by unstable upright saddles at ±$\pi$:

```math
c := slider(0..1.5, initial: 0.3, step: 0.05, label: 'Pendulum friction c')
```

```math
plot(
  [
    vectorField([y, -sin(x) - c * y], [x, y]),
    scatter([[0, 0]], color: '#10b981', size: 6, label: 'Stable center (0, 0)'),
    scatter([[-pi, 0], [pi, 0]], color: '#ef4444', size: 6, label: 'Unstable saddles (±π, 0)')
  ],
  x: -5..5,
  y: -3..3,
  title: 'Damped Pendulum Phase Portrait (θ, dθ/dt)',
  height: 450
)
```

## Frequency-Domain Transfer Function & s-Plane Poles

Transforming the impulse response $e^{-\gamma t} \sin(\omega t)$ into the complex frequency plane via the Laplace transform exposes the oscillator's conjugate poles at `s = -γ ± iω`. Adjust damping and frequency below to move the two bright white poles deeper into the stable left half-plane:

```math
gammaS := slider(0.1..2, initial: 0.5, step: 0.1, label: 'Pole damping γ');
omegaS := slider(0.5..5, initial: 2.5, step: 0.25, label: 'Pole frequency ω')
```

```math
H := laplaceTransform(exp(-gammaS * t) * sin(omegaS * t), t, s)
```

```math
plot(complex(H, s), x: -3..1, y: -6..6, title: 's-Plane Transfer Function H(s) Poles', height: 560)
```

Both poles of $H(s)$ stay strictly in the left half-plane whenever damping is positive.
