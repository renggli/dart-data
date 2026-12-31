# Integrals, Asymptotics & Series

Explore symbolic integration, Gaussian quadrature, interactive Taylor approximations, limits, and discrete sums.

## Indefinite, Definite & Improper Integrals

```math
integrate(x^2 * exp(-x), x)
```

```math
integrate(x * sin(x), x, 0..pi)
```

Define the Gaussian bell $g(x) = e^{-x^2}$ once and evaluate its improper integral $\int_{-\infty}^{\infty} e^{-x^2} \, dx = \sqrt{\pi}$ alongside finite numerical truncation:

```math
g(x) := exp(-x^2)
```

```math
integrate(g(x), x, -infinity..infinity)
```

```math
nintegrate(g(x), x, -5..5)
```

Exact improper integral: {{r[4]}}, numerical truncation over `-5..5`: {{r[5]}}.

## Interactive Taylor Polynomials

Enter any smooth expression $f(x)$ and vary the polynomial degree to inspect its Maclaurin series and overlay partial sums graphically:

```math
f := input(cos(x), label: 'function f(x)');
deg := slider(2..10, default: 6, step: 2, label: 'Taylor order');
```

```math
taylor(f, x, order: deg)
```

```math
plot([f, taylor(f, x, order: 2), taylor(f, x, order: 4), taylor(f, x, order: deg)], x, x: -3.2..3.2, title: 'Taylor Approximations of f(x)')
```

```math
series(exp(x) * sin(x), x, order: 5)
```

## Limits, Summations & Products

Evaluate $\lim_{x \to 0} \frac{e^x - 1 - x}{x^2}$, closed-form power sums $\sum_{k=1}^{n} k^3$, and telescoping products $\prod_{k=1}^{n} \frac{k + 1}{k}$:

```math
limit((exp(x) - 1 - x) / x^2, x, 0)
```

```math
sum(k^3, k, 1..n)
```

```math
product((k + 1) / k, k, 1..n)
```
