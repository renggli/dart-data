# The Damped Harmonic Oscillator

A mass-spring-damper system with viscous damping coefficient $gamma$ and angular frequency $omega$ obeys the second-order linear equation of motion:

$$
\frac{d^2 x}{dt^2} + 2 \gamma \frac{dx}{dt} + (\gamma^2 + \omega^2) x = 0
$$

Starting from rest at equilibrium with an initial impulse, the underdamped displacement oscillates inside the decaying exponential envelope `±exp(-γt)`.

## 1. Interactive Displacement & Decay Envelope

Adjust damping $gamma$ and angular frequency $omega$ directly above the trajectory to watch the oscillation squeeze inside its exponential envelope $exp(-gamma * t)$:

```math
gamma := slider(0.05..1, default: 0.2, step: 0.05, label: 'damping γ');
omega := slider(0.5..5, default: 2, step: 0.25, label: 'frequency ω');
```

```math
f(t) := exp(-gamma * t) * sin(omega * t)
```

```math
plot([f(t), exp(-gamma * t), -exp(-gamma * t)], t, x: 0..12, title: 'Underdamped Displacement & Exponential Envelope', height: 400)
```

## 2. Velocity, Acceleration & First Turning Point

Differentiate $f(t)$ symbolically to obtain instantaneous velocity $v(t) = \frac{df}{dt}$ and acceleration $a(t) = \frac{d^2 f}{dt^2}$:

```math
v(t) := diff(f(t), t)
```

```math
diff(f(t), t, order: 2)
```

With live symbolic evaluation, velocity is $v(t)$ = {{v(t)}}. The first peak occurs where velocity crosses zero on `0..pi/omega`:

```math
tPeak := nsolve(diff(f(t), t) = 0, t, range: 0..pi/omega)
```

At $t_p$ = {{tPeak}}, the oscillator reaches its maximum deflection before reversing direction.

## 3. Energy Dissipation on a Semi-Log Scale

Because the oscillation amplitude decays as $exp(-gamma * t)$, the mechanical energy envelope falls proportionally to $exp(-2 * gamma * t)$. Plotting the envelope on a logarithmic vertical scale (`yscale: 'log'`) converts exponential dissipation into a straight line of slope $-2 * gamma$:

```math
plot(exp(-2 * gamma * t), t, x: 0..10, yscale: 'log', title: 'Exponential Energy Envelope e^(-2γt) (Semi-Log)', height: 340)
```

## 4. Phase-Space Spiral & Nonlinear Pendulum Portrait

Plotting position against velocity `(f(t), v(t))` reveals an inward phase-space spiral converging onto the stable equilibrium at the origin `(0, 0)`:

```math
parametric(f(t), diff(f(t), t), t, t: 0..12, title: 'Phase-Space Trajectory (x(t), v(t))', height: 480)
```

For large deflections, a physical pendulum replaces the linear restoring force $-x$ with $-sin(x)$. Sweep friction $c$ below to inspect how the damped pendulum's phase portrait transitions from undamped closed orbits ($c = 0$) into spiral attractors separated by unstable upright saddles at `±π`:

```math
c := slider(0..1.5, default: 0.3, step: 0.05, label: 'pendulum friction c')
```

```math
vectorfield(y, -sin(x) - c * y, x, y, x: -5..5, y: -3..3, title: 'Damped Pendulum Phase Portrait (θ, dθ/dt)', height: 450)
```

## 5. Frequency-Domain Transfer Function & s-Plane Poles

Transforming the impulse response $exp(-gamma_s * t) * sin(omega_s * t)$ into the complex frequency plane via the Laplace transform exposes the oscillator's conjugate poles at `s = -γ ± iω`. Adjust $gamma_s$ and $omega_s$ directly above the symbolic Laplace transform and s-plane domain coloring to move the two bright white poles deeper into the stable left half-plane:

```math
gammaS := slider(0.1..2, default: 0.5, step: 0.1, label: 'pole damping γ');
omegaS := slider(0.5..5, default: 2.5, step: 0.25, label: 'pole frequency ω');
```

```math
H := laplace(exp(-gammaS * t) * sin(omegaS * t), t, s)
```

```math
plotcomplex(omegaS / ((s + gammaS)^2 + omegaS^2), s, re: -3..1, im: -6..6, title: 's-Plane Transfer Function H(s) Poles', height: 500)
```

With Laplace transform $H(s)$ = {{H}}, both poles remain strictly in the left half-plane whenever damping is positive.
