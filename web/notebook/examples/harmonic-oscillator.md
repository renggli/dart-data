# Damped Oscillator & Phase Portraits

Adjust damping $gamma$ and angular frequency $omega$ to explore the underdamped oscillation $f(t) = exp(-gamma * t) * sin(omega * t)$ for $t >= 0$:

```math
gamma := slider(0.05..1, default: 0.2, step: 0.05, label: 'damping γ');
omega := slider(0.5..5, default: 2, step: 0.25, label: 'frequency ω');
```

```math
plot([exp(-gamma * t) * sin(omega * t), exp(-gamma * t), -exp(-gamma * t)], t, x: 0..12, title: 'Damped Oscillation & Envelope')
```

## Velocity, Acceleration & Extrema

Compute instantaneous velocity and second-order acceleration symbolically:

```math
f(t) := exp(-gamma * t) * sin(omega * t)
```

```math
diff(f(t), t)
```

```math
diff(f(t), t, order: 2)
```

With live interpolation, the velocity is $v(t)$ = {{diff(f(t), t)}}. Locate the first peak numerically over `0..pi/omega`:

```math
nsolve(diff(f(t), t) = 0, t, range: 0..pi/omega)
```

## Exact & Numerical Differential Equations

Vary decay rate $mu$ and solve the harmonically forced first-order ODE both numerically via dense Hermite interpolation and analytically via `dsolve`:

```math
mu := slider(0.1..1.5, default: 0.4, step: 0.05, label: 'decay rate μ')
```

```math
ode(-mu * y + cos(t), y, t, y0: 1, t: 0..14, title: 'Forced Decay Solution')
```

```math
dsolve(D(y, t) + mu * y = cos(t), y, t)
```

## Stiff Relaxation & Forced Response

Consider a relaxation system with decay rate `λ` and characteristic time constant `τ = 1 / λ`:

$$
\frac{dy}{dt} = -\lambda (y - g(t))
$$

For small `λ` the trajectory lags and smooths the forcing signal $g(t)$; as `λ` grows large the system becomes **stiff** and snaps tightly onto $g(t)$, making the implicit L-stable `radau5` solver the natural choice. Switch forcing functions or raise stiffness `λ` below:

```math
forcing := select([cos(t), sin(3 * t), exp(-t / 2), t / 3], default: 0, label: 'forcing g(t)');
decay := input(5, label: 'stiffness λ');
```

```math
ode(-decay * (y - forcing), y, t, y0: 0, t: 0..6, method: 'radau5', title: 'Stiff Relaxation Response (Radau5)')
```

## Damped Pendulum Phase Portrait

Vary friction $c$ to inspect the phase plane `(x, y)` = `(θ, θ')` around stable spiral attractors and saddle separatrices:

```math
c := slider(0..1.5, default: 0.3, step: 0.05, label: 'friction c')
```

```math
vectorfield(y, -sin(x) - c * y, x, y, x: -5..5, y: -3..3, title: 'Damped Pendulum Phase Portrait')
```

## Euler-Cauchy & Bernoulli ODEs

Beyond constant-coefficient linear equations, `dsolve` handles equidimensional Euler-Cauchy and nonlinear Bernoulli differential equations symbolically:

```math
dsolve(x^2 * D(y, x, order: 2) - 2 * y = 0, y, x)
```

```math
dsolve(D(y, x) - y / x = y^2, y, x)
```

## Laplace & Inverse Laplace Transforms

The unilateral Laplace transform maps constant-coefficient differential equations into rational algebra in the complex frequency variable $s$:

$$
F(s) = \int_0^{\infty} e^{-s t} f(t) \, dt
$$

Transform a damped oscillation directly into the $s$-domain and invert a rational transfer function back to the time domain:

```math
laplace(exp(-2 * t) * sin(3 * t), t, s)
```

```math
ilaplace((2 * s + 3) / (s^2 + 3 * s + 2), s, t)
```

A time delay of $2$ seconds multiplies the transform by $e^{-2 s}$, whose inverse Laplace transform produces the shifted unit step:

$$
u(t - 2) = \begin{cases} 0 & t < 2 \\ 1 & t \ge 2 \end{cases}
$$

```math
ilaplace(exp(-2 * s) / s, s, t)
```
