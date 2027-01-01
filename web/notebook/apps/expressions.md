---
title: Symbolic Expression Inspector
description: Interactive symbolic algebra, calculus, integral transform, series, equation, and bytecode inspector.
mode: presentation
width: wide
---

# Symbolic Expression Inspector

Interactive symbolic algebra, calculus, integral transform, series, equation, and bytecode inspector. Pick a preset or edit $f(x)$ (or a 2D surface $f(x, y)$) directly in the formula bar, and click any computed pill to copy it.

Quick jump: [Plot](#interactive-plot) · [Algebra](#1-simplification-and-normal-forms) · [Calculus](#4-differentiation) · [Transforms](#6-integral-transforms) · [Series & Sums](#7-power-laurent-and-puiseux-series) · [Limits & Roots](#9-evaluation-and-limits) · [Multivariable](#11-multivariable-calculus) · [Outputs & VM](#12-outputs-and-bytecode-vm)

```math hide-code pin
preset := select(
  [
    '(x - 1) * (x - 2) * (x + 2)',
    'x^4 + 4',
    '(3*x + 5) / (x^3 - x)',
    'sqrt(3 + 2*sqrt(2)) * x + sqrt(5 - 2*sqrt(6))',
    'sqrt(x^2) + abs(x)',
    '(-1)^x + cos(pi * x) + sin(pi * x)',
    'sin(3*x) + cos(2*x)',
    'exp(-x / 4) * cos(2 * x)',
    'exp(i * x)',
    'sin(x) / x',
    '(exp(x) - 1 - x - x^2 / 2) / x^3',
    'piecewise(x < 0, -x^2 - 1, x + 1)',
    '1 / (1 + x^2)',
    'exp(-x) * sin(2*x)',
    'sqrt(4 - x^2)',
    'exp(-x^2)',
    'cos(x) / x^2',
    'root(x, 3) * exp(-x)',
    '1 / (x * (x + 1))',
    'x * exp(x) - 2',
    'lambertW(x)',
    'x^3 - 3*x*y^2',
    'sin(x) * cos(y)',
    'gamma(x)',
    'erf(x)',
    'besselJ(0, x)',
    'polylog(2, x)'
  ],
  labels: [
    'Factored Cubic Polynomial',
    'Sophie Germain Quartic',
    'Partial Fraction Decomposition',
    'Nested Radical Denesting',
    'Domain-Aware Radical √(x²)',
    'Parity-Aware Alternating Sum',
    'De Moivre Multiple-Angle Trig',
    'Damped Harmonic Oscillator',
    'Euler Complex Exponential',
    'Cardinal Sine (0/0 Limit)',
    '3rd-Order L\'Hôpital Quotient',
    'Piecewise Jump & Limits',
    'Witch of Agnesi (1/(1+x²))',
    'Cyclic Integration by Parts',
    'Semicircle Trig Substitution',
    'Gaussian Bell Curve',
    'Laurent Series (Double Pole)',
    'Puiseux Fractional Branch',
    'Telescoping Rational Series',
    'Lambert W Equation (x·eˣ = 2)',
    'Lambert W Principal Branch',
    'Harmonic Monkey Saddle (3D)',
    'Egg-Carton Surface (3D)',
    'Euler Gamma Function Γ(x)',
    'Gauss Error Function erf(x)',
    'Bessel Function J₀(x)',
    'Dilogarithm Li₂(x)'
  ],
  groups: [
    'Algebra & Rational', 'Algebra & Rational', 'Algebra & Rational', 'Algebra & Rational',
    'Domains & Parity', 'Domains & Parity',
    'Trig & Complex', 'Trig & Complex', 'Trig & Complex',
    'Limits & Piecewise', 'Limits & Piecewise', 'Limits & Piecewise',
    'Integration', 'Integration', 'Integration', 'Integration',
    'Series & Sums', 'Series & Sums', 'Series & Sums',
    'Lambert W', 'Lambert W',
    '3D Surfaces', '3D Surfaces',
    'Special Functions', 'Special Functions', 'Special Functions', 'Special Functions'
  ],
  default: 0,
  label: 'Preset'
);
f := input(preset, label: 'f(x) or f(x, y)', simplify: false);
dom := select(
  ['unknown', 'complex', 'real', 'positive', 'nonNegative', 'negative', 'nonPositive', 'nonZero', 'integer', 'even', 'odd'],
  labels: ['Unknown', 'Complex (ℂ)', 'Real (ℝ)', 'Positive (ℝ⁺)', 'Non-Negative (ℝ≥0)', 'Negative (ℝ⁻)', 'Non-Positive (ℝ≤0)', 'Non-Zero (≠0)', 'Integer (ℤ)', 'Even (2ℤ)', 'Odd (2ℤ+1)'],
  default: match(
    preset,
    'sqrt(x^2) + abs(x)', 'positive',
    '(-1)^x + cos(pi * x) + sin(pi * x)', 'even',
    'unknown'
  ),
  label: 'Domain for x'
)
```

```math hide-code
rel := input(match(preset, 'x * exp(x) - 2', 'x > 0', ''), label: 'Constraint (e.g. x > 2)');
x0 := input(match(preset, '1 / (x * (x + 1))', 1, 'gamma(x)', 1, 0), label: 'Point x₀');
a := input(match(preset, '1 / (x * (x + 1))', 1, 'gamma(x)', 1, 'root(x, 3) * exp(-x)', 0, 'lambertW(x)', 0, -2), label: 'Lower bound a');
b := input(match(preset, '1 / (x * (x + 1))', 3, 'gamma(x)', 4, 'polylog(2, x)', 1, 2), label: 'Upper bound b');
order := slider(1..8, default: match(preset, '(exp(x) - 1 - x - x^2 / 2) / x^3', 5, 4), step: 1, label: 'Series order n');
xmin := slider(-15..5, default: match(preset, 'besselJ(0, x)', -10, 'exp(-x / 4) * cos(2 * x)', 0, 'lambertW(x)', -0.5, -3), step: 0.5, label: 'Plot min x');
xmax := slider(-5..15, default: match(preset, 'besselJ(0, x)', 10, 'exp(-x / 4) * cos(2 * x)', 12, 'polylog(2, x)', 1, 3), step: 0.5, label: 'Plot max x')
```

```math hide-code hide-output
assume(x, dom);
assume(rel)
```

## Interactive Plot

```math hide-code
if(
  length(freevars(f)) >= 2,
  plot3d(f, x, y, x: min(xmin, xmax - 0.5)..xmax, y: min(xmin, xmax - 0.5)..xmax, title: '3D Surface z = f(x, y)', height: 430),
  plot(
    [
      layer(f, label: 'f(x)', color: '#3b82f6'),
      try(layer(diff(f, x), label: 'df/dx', color: '#10b981'), markers([], label: 'df/dx', visible: false)),
      try(layer(diff(f, x, order: 2), label: 'd²f/dx²', color: '#f59e0b', visible: false), markers([], label: 'd²f/dx²', visible: false)),
      try(layer(diff(f, x, order: 3), label: 'd³f/dx³', color: '#ec4899', visible: false), markers([], label: 'd³f/dx³', visible: false)),
      try(layer(taylor(f, x, at: x0, order: order), label: 'Taylor', dashed: true, color: '#8b5cf6', visible: false), markers([], label: 'Taylor', visible: false)),
      try(layer(integrate(f, x), label: '∫ f(x) dx', color: '#06b6d4', visible: false), markers([], label: '∫ f(x) dx', visible: false)),
      try(layer(subs(f, x = x0) + subs(diff(f, x), x = x0) * (x - x0), label: 'Tangent at x₀', dashed: true, color: '#64748b', visible: false), markers([], label: 'Tangent', visible: false)),
      try(markers(solve(f = 0, x), label: 'Roots', color: '#2563eb'), markers([], label: 'Roots', visible: false)),
      markers(try(extrema(f, x, range: min(xmin, xmax - 0.5)..xmax, kind: 'min'), []), label: 'Local Min', color: '#10b981'),
      markers(try(extrema(f, x, range: min(xmin, xmax - 0.5)..xmax, kind: 'max'), []), label: 'Local Max', color: '#ef4444'),
      vline(x0, label: 'x₀', color: '#94a3b8')
    ],
    x,
    x: min(xmin, xmax - 0.5)..xmax,
    title: 'Interactive Plot (Click Legend Items to Toggle Derivatives, Integral, Taylor & Tangent)',
    height: 430
  )
)
```

## 1. Simplification and Normal Forms

| Form | Result |
| --- | --- |
| Simplified | {{try(simplify(f), '—')}} |
| Expanded | {{try(expand(f), '—')}} |
| Factored | {{try(factor(f), '—')}} |
| Approximated | {{try(approx(f), '—')}} |
| Rationalized | {{try(exact(f), '—')}} |

## 2. Rational and Polynomial Algebra

| Operation | Result |
| --- | --- |
| Partial Fractions | {{try(apart(f, x), '—')}} |
| Together | {{try(together(f), '—')}} |
| Canceled (GCD) | {{try(cancel(f), '—')}} |
| Collected in $x$ | {{try(collect(expand(f), x), '—')}} |
| Numerator | {{try(numer(f), '—')}} |
| Denominator | {{try(denom(f), '—')}} |

## 3. Trigonometric and Complex Forms

| Operation | Result |
| --- | --- |
| Trig Expanded | {{try(trigexpand(f), '—')}} |
| Trig Simplified | {{try(trigsimplify(f), '—')}} |
| Exponential Form | {{try(rewrite(f, 'exp'), '—')}} |
| Trigonometric Form | {{try(rewrite(f, 'trig'), '—')}} |
| Rectangular Form | {{try(torect(f), '—')}} |
| Polar Form | {{try(topolar(f), '—')}} |

## 4. Differentiation

| Operator | Result |
| --- | --- |
| $\frac{df}{dx}$ | {{try(diff(f, x), '—')}} |
| $\frac{d^2 f}{dx^2}$ | {{try(diff(f, x, order: 2), '—')}} |
| $\frac{d^3 f}{dx^3}$ | {{try(diff(f, x, order: 3), '—')}} |
| Slope at $x_0$ | {{try(subs(diff(f, x), x = x0), '—')}} |
| Tangent at $x_0$ | {{try(subs(f, x = x0) + subs(diff(f, x), x = x0) * (x - x0), '—')}} |

## 5. Integration and Improper Integrals

| Integral | Result |
| --- | --- |
| Indefinite $\int f(x) \, dx$ | {{try(integrate(f, x), '—')}} |
| Definite $\int_a^b f(x) \, dx$ | {{try(integrate(f, x, a..b), '—')}} |
| Numerical $\int_a^b f(x) \, dx$ | {{if(length(freevars(f)) >= 2, '—', try(nintegrate(f, x, a..b), '—'))}} |
| Half-Line $\int_0^\infty f(x) \, dx$ | {{if(length(freevars(f)) >= 2, '—', try(integrate(f, x, 0..infinity), '—'))}} |
| Full-Line $\int_{-\infty}^\infty f(x) \, dx$ | {{if(length(freevars(f)) >= 2, '—', try(integrate(f, x, -infinity..infinity), '—'))}} |

## 6. Integral Transforms

| Transform | Result |
| --- | --- |
| Laplace $\mathcal{L}\{f\}(s)$ | {{if(length(freevars(f)) >= 2, '—', try(laplace(f, x, s), '—'))}} |
| Inverse Laplace $\mathcal{L}^{-1}\{f\}(t)$ | {{if(length(freevars(f)) >= 2, '—', try(ilaplace(f, x, t), '—'))}} |
| Fourier $\mathcal{F}\{f\}(\omega)$ | {{if(length(freevars(f)) >= 2, '—', try(fourier(f, x, omega), '—'))}} |
| Inverse Fourier $\mathcal{F}^{-1}\{f\}(t)$ | {{if(length(freevars(f)) >= 2, '—', try(ifourier(f, x, t), '—'))}} |

## 7. Power, Laurent and Puiseux Series

| Expansion (at $x_0$, order $n$ = {{order}}) | Result |
| --- | --- |
| Formal Series | {{if(length(freevars(f)) >= 2, '—', try(series(f, x, at: x0, order: order), '—'))}} |
| Truncated Polynomial | {{if(length(freevars(f)) >= 2, '—', try(taylor(f, x, at: x0, order: order), '—'))}} |

## 8. Sums and Products

| Discrete Operator | Result |
| --- | --- |
| Summation $\sum_{x=1}^n f(x)$ | {{if(length(freevars(f)) >= 2, '—', try(sum(f, x, 1..n), '—'))}} |
| Antidifference $\Delta^{-1} f(x)$ | {{if(length(freevars(f)) >= 2, '—', try(antidiff(f, x), '—'))}} |
| Product $\prod_{x=1}^n f(x)$ | {{if(length(freevars(f)) >= 2, '—', try(product(f, x, 1..n), '—'))}} |

## 9. Evaluation and Limits

| Quantity | Result |
| --- | --- |
| $f(x_0)$ | {{try(subs(f, x = x0), '—')}} |
| $\lim_{x \to x_0} f(x)$ | {{if(length(freevars(f)) >= 2, '—', try(limit(f, x, x0), '—'))}} |
| $\lim_{x \to x_0^-} f(x)$ | {{if(length(freevars(f)) >= 2, '—', try(limit(f, x, x0, direction: 'left'), '—'))}} |
| $\lim_{x \to x_0^+} f(x)$ | {{if(length(freevars(f)) >= 2, '—', try(limit(f, x, x0, direction: 'right'), '—'))}} |
| $\lim_{x \to +\infty} f(x)$ | {{if(length(freevars(f)) >= 2, '—', try(limit(f, x, infinity), '—'))}} |
| $\lim_{x \to -\infty} f(x)$ | {{if(length(freevars(f)) >= 2, '—', try(limit(f, x, -infinity), '—'))}} |

## 10. Equations, Roots and Extrema

| Condition | Result |
| --- | --- |
| Roots $f(x) = 0$ | {{if(length(freevars(f)) >= 2, '—', try(solve(f = 0, x), '—'))}} |
| Positive $f(x) > 0$ | {{if(length(freevars(f)) >= 2, '—', try(solve(f > 0, x), '—'))}} |
| Critical $\frac{df}{dx} = 0$ | {{if(length(freevars(f)) >= 2, '—', try(solve(diff(f, x) = 0, x), '—'))}} |
| Inflection $\frac{d^2 f}{dx^2} = 0$ | {{if(length(freevars(f)) >= 2, '—', try(solve(diff(f, x, order: 2) = 0, x), '—'))}} |
| Local Minima on $[x_{\min}, x_{\max}]$ | {{if(length(freevars(f)) >= 2, [], try(extrema(f, x, range: min(xmin, xmax - 0.5)..xmax, kind: 'min'), []))}} |
| Local Maxima on $[x_{\min}, x_{\max}]$ | {{if(length(freevars(f)) >= 2, [], try(extrema(f, x, range: min(xmin, xmax - 0.5)..xmax, kind: 'max'), []))}} |

## 11. Multivariable Calculus

| Operator | Result |
| --- | --- |
| Free Variables | {{freevars(f)}} |
| Gradient $\nabla f$ | {{if(length(freevars(f)) >= 2, try(gradient(f, freevars(f)), '—'), '—')}} |
| Laplacian $\Delta f$ | {{if(length(freevars(f)) >= 2, try(laplacian(f, freevars(f)), '—'), '—')}} |
| Hessian $H$ | {{if(length(freevars(f)) >= 2, try(hessian(f, freevars(f)), '—'), '—')}} |
| Hessian Det $\det(H)$ | {{if(length(freevars(f)) >= 2, try(det(hessian(f, freevars(f))), '—'), '—')}} |
| Stationary $\nabla f = 0$ | {{if(length(freevars(f)) >= 2, try(solvesystem([diff(f, x) = 0, diff(f, y) = 0], [x, y]), '—'), '—')}} |

## 12. Outputs and Bytecode VM

| Representation | Value |
| --- | --- |
| Canonical String | {{format(f)}} |
| LaTeX Source | {{latex(f)}} |

```math hide-code
try(bytecode(f), '—')
```
