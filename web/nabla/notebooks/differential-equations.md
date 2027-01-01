# Differential Equations & Laplace Transforms

Ordinary differential equations relate an unknown trajectory $y(t)$ to its rates of change. Depending on linearity, stiffness, and discontinuities in the forcing term, they yield to exact symbolic integration (`dsolve`), implicit numerical solvers (`radau5`), or algebraic transformation into the complex frequency domain (`laplace`).

## 1. Forced First-Order Linear Dynamics

Consider a first-order system relaxing at rate $\mu > 0$ under harmonic forcing $\cos(t)$:

$$
\frac{dy}{dt} + \mu y = \cos(t)
$$

Sweep the decay rate $\mu$ directly above the numerical trajectory and closed-form general solution. Small $\mu$ allows a long transient and large steady-state resonance amplitude; larger $\mu$ damps the transient quickly and shrinks the response:

```math
mu := slider(0.1..1.5, default: 0.4, step: 0.05, label: 'decay rate μ')
```

```math
ode(-mu * y + cos(t), y, t, y0: 1, t: 0..14, title: 'Harmonically Forced First-Order Response', height: 380)
```

```math
dsolve(D(y, t) + mu * y = cos(t), y, t)
```

## 2. Stiff Relaxation & Implicit Radau5 Integration

Now examine a relaxation system tracking a time-varying target signal $g(t)$ with inverse time constant $\lambda$:

$$
\frac{dy}{dt} = -\lambda (y - g(t))
$$

For modest $\lambda$, the state lags and low-pass filters $g(t)$; as $\lambda$ becomes large, the system turns **stiff** — fast transients decay in time $1 / \lambda$ while the solution tracks $g(t)$ tightly. Explicit steppers struggle under stiffness, whereas the implicit L-stable `radau5` method remains accurate across orders of magnitude. Switch forcing signals or increase $\lambda$ below:

```math
forcing := select([cos(t), sin(3 * t), exp(-t / 2), t / 3], default: 0, label: 'forcing g(t)');
stiffness := input(5, label: 'stiffness λ');
```

```math
ode(-stiffness * (y - forcing), y, t, y0: 0, t: 0..6, method: 'radau5', title: 'Stiff Relaxation Response (Implicit Radau5)', height: 380)
```

## 3. Exact Non-Constant & Nonlinear Families

Beyond constant-coefficient linear equations, `dsolve` solves classical variable-coefficient and nonlinear equations in closed form. Compare an equidimensional second-order **Euler–Cauchy** equation against a nonlinear **Bernoulli** equation:

```math
eulerSol := dsolve(x^2 * D(y, x, order: 2) - 2 * y = 0, y, x)
```

```math
bernoulliSol := dsolve(D(y, x) - y / x = y^2, y, x)
```

The Euler–Cauchy equation has power-law basis solutions {{eulerSol}}, while the Bernoulli substitution $u = 1/y$ linearizes the nonlinear equation to yield {{bernoulliSol}}.

## 4. Laplace Transforms & Delayed Step Switching

The unilateral Laplace transform converts differentiation into multiplication by the complex frequency $s$:

$$
F(s) = \int_0^{\infty} e^{-s t} f(t) \, dt
$$

Compute the $s$-domain transform of a damped sinusoid and invert a rational transfer function by partial fractions back into the time domain:

```math
laplace(exp(-2 * t) * sin(3 * t), t, s)
```

```math
ilaplace((2 * s + 3) / (s^2 + 3 * s + 2), s, t)
```

A pure time delay of $2$ seconds multiplies the transform by $e^{-2 s}$, whose inverse Laplace transform produces the shifted Heaviside unit step:

$$
u(t - 2) = \begin{cases} 0 & t < 2 \\ 1 & t \ge 2 \end{cases}
$$

```math
ilaplace(exp(-2 * s) / s, s, t)
```
