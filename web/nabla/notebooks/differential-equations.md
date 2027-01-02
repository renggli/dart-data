---
title: Differential Equations & Laplace Transforms
description: Forced first-order dynamics, stiff relaxation with implicit Radau5, exact Euler-Cauchy and Bernoulli solutions, and Laplace s-domain inversions.
---

# Differential Equations & Laplace Transforms

Ordinary differential equations relate an unknown trajectory $y(t)$ to its rates of change. Depending on linearity, stiffness, and discontinuities in the forcing term, they yield to exact symbolic integration (`solveOde`), implicit numerical solvers (`radau5`), or algebraic transformation into the complex frequency domain (`laplaceTransform`).

## Forced First-Order Linear Dynamics

Consider a first-order system relaxing at rate $\mu > 0$ under harmonic forcing $\cos(t)$:

$$
\frac{dy}{dt} + \mu y = \cos(t)
$$

Sweep the decay rate $\mu$ above the numerical trajectory and closed-form general solution. Small $\mu$ allows a long transient and large steady-state amplitude; larger $\mu$ damps the transient quickly and shrinks the response:

```math
mu := slider(0.1..1.5, initial: 0.4, step: 0.05, label: 'Decay rate μ')
```

```math
plot(
  [
    vectorField([1, -mu * y + cos(t)], [t, y], grid: 18, color: '#cbd5e1', label: 'Slope field'),
    curve(cos(t), t, dashed: true, color: '#94a3b8', label: 'Forcing cos(t)'),
    ode(-mu * y + cos(t), y, t, initialValue: 1, range: 0..14, color: '#3b82f6', label: 'Response y(t)')
  ],
  x: 0..14,
  y: -1.8..1.8,
  title: 'Harmonically Forced First-Order Response & Slope Field',
  height: 440
)
```

```math
solveOde(derivative(y, t) + mu * y = cos(t), y, t)
```

## Stiff Relaxation & Implicit Radau5 Integration

Examine a relaxation system tracking a time-varying target signal $g(t)$ with inverse time constant $\lambda$:

$$
\frac{dy}{dt} = -\lambda (y - g(t))
$$

For modest $\lambda$, the state lags and low-pass filters $g(t)$; as $\lambda$ becomes large, the system turns **stiff**: fast transients decay in time $1 / \lambda$ while the solution tracks $g(t)$ tightly. Explicit steppers struggle under stiffness, whereas the implicit L-stable `radau5` method stays accurate across orders of magnitude. Switch forcing signals or stiffness $\lambda$ below:

```math
forcing := select([cos(t), sin(3 * t), exp(-t / 2), t / 3], labels: ['cos(t)', 'sin(3t)', 'exp(−t/2)', 't/3'], style: 'segmented', initial: 0, label: 'Forcing g(t)');
stiffness := select([1, 5, 25, 100], labels: ['λ = 1', 'λ = 5', 'λ = 25', 'λ = 100'], style: 'segmented', initial: 1, label: 'Stiffness λ')
```

```math
plot(
  [
    curve(forcing, t, dashed: true, color: '#94a3b8', label: 'Target g(t)'),
    ode(-stiffness * (y - forcing), y, t, initialValue: 0, range: 0..6, method: 'radau5', color: '#3b82f6', label: 'Response y(t)')
  ],
  x: 0..6,
  title: 'Stiff Relaxation Response vs. Target (Implicit Radau5)',
  height: 380
)
```

## Exact Non-Constant & Nonlinear Families

Beyond constant-coefficient linear equations, `solveOde` solves classical variable-coefficient and nonlinear equations in closed form. Compare an equidimensional second-order **Euler–Cauchy** equation (power-law basis solutions) against a nonlinear **Bernoulli** equation (linearized via $u = 1/y$):

```math
solveOde(x^2 * derivative(y, x, order: 2) - 2 * y = 0, y, x)
```

```math
solveOde(derivative(y, x) - y / x = y^2, y, x)
```

## Laplace Transforms & Delayed Step Switching

The unilateral Laplace transform converts differentiation into multiplication by the complex frequency $s$:

$$
F(s) = \int_0^{\infty} e^{-s t} f(t) \, dt
$$

Compute the $s$-domain transform of a damped sinusoid and invert a rational transfer function by partial fractions back into the time domain:

```math
laplaceTransform(exp(-2 * t) * sin(3 * t), t, s)
```

```math
inverseLaplaceTransform((2 * s + 3) / (s^2 + 3 * s + 2), s, t)
```

A pure time delay of $2$ seconds multiplies the transform by $e^{-2 s}$, whose inverse Laplace transform produces the shifted Heaviside unit step:

$$
u(t - 2) = \begin{cases} 0 & t < 2 \\ 1 & t \ge 2 \end{cases}
$$

```math
inverseLaplaceTransform(exp(-2 * s) / s, s, t)
```
