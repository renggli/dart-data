---
title: Symbolic Expression Inspector
description: Interactive symbolic algebra, calculus, transforms, series, limits, equations, and bytecode VM inspector.
mode: presentation
width: wide
---

# Symbolic Expression Inspector

Pick a preset or enter any expression $f(x)$, 2D surface $f(x, y)$, or 3D scalar field $f(x, y, z)$. Click any result to copy it.

Quick jump: [Plot](#plot) · [Algebra](#algebra) · [Differentiation](#differentiation) · [Integration](#integration-and-improper-integrals) · [Transforms](#integral-transforms) · [Series](#power-series) · [Sums](#sums-and-products) · [Limits](#evaluation-and-limits) · [Equations](#equations-roots-and-extrema) · [Multivariable](#multivariable-calculus) · [Output & VM](#output-and-bytecode-vm)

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
  initial: 0,
  label: 'Preset'
);
f := input(preset, label: 'f(x), f(x, y), or f(x, y, z)', simplify: false);
dom := select(
  ['unknown', 'complex', 'real', 'positive', 'nonNegative', 'negative', 'nonPositive', 'nonZero', 'integer', 'even', 'odd'],
  labels: ['Unknown', 'Complex (ℂ)', 'Real (ℝ)', 'Positive (ℝ⁺)', 'Non-Negative (ℝ≥0)', 'Negative (ℝ⁻)', 'Non-Positive (ℝ≤0)', 'Non-Zero (≠0)', 'Integer (ℤ)', 'Even (2ℤ)', 'Odd (2ℤ+1)'],
  initial: match(
    preset,
    'sqrt(x^2) + abs(x)', 'positive',
    '(-1)^x + cos(pi * x) + sin(pi * x)', 'even',
    'unknown'
  ),
  label: 'Domain of x'
);
rel := input(match(preset, 'x * exp(x) - 2', 'x > 0', ''), label: 'Constraint (e.g. x > 2)')
```

```math hide-code hide-output
assume(x, dom);
assume(rel)
```

## Plot

```math hide-code
xmin := slider(-15..5, initial: match(preset, 'besselJ(0, x)', -10, 'exp(-x / 4) * cos(2 * x)', 0, 'lambertW(x)', -0.5, -3), step: 0.5, label: 'Min x');
xmax := slider(-5..15, initial: match(preset, 'besselJ(0, x)', 10, 'exp(-x / 4) * cos(2 * x)', 12, 'polylog(2, x)', 1, 3), step: 0.5, label: 'Max x');
plotView := if(
  freeVariables(f) == ['x', 'y'],
  select(['surface', 'heatmap', 'gradient'], labels: ['3D Surface', '2D Heatmap', 'Gradient Field'], style: 'segmented', initial: 0, label: 'View'),
  if(
    length(freeVariables(f)) == 0 or freeVariables(f) == ['x'],
    select(['real', 'complex2d', 'complex3d'], labels: ['Real Graph', 'Complex 2D', 'Complex 3D'], style: 'segmented', initial: 0, label: 'View'),
    0
  )
)
```

```math hide-code
if(
  freeVariables(f) == ['x', 'y'],
  match(
    plotView,
    'heatmap', plot(scalarField(f, [x, y]), x: min(xmin, xmax - 0.5)..xmax, y: min(xmin, xmax - 0.5)..xmax, title: '2D Heatmap z = f(x, y)', height: 430),
    'gradient', plot(vectorField([derivative(f, x), derivative(f, y)], [x, y]), x: min(xmin, xmax - 0.5)..xmax, y: min(xmin, xmax - 0.5)..xmax, title: 'Gradient Field ∇f(x, y)', height: 430),
    plot3D(f, x, y, x: min(xmin, xmax - 0.5)..xmax, y: min(xmin, xmax - 0.5)..xmax, title: '3D Surface z = f(x, y)', height: 430)
  ),
  if(
    freeVariables(f) == ['x', 'y', 'z'],
    try(
      plot3D(vectorField3D([derivative(f, x), derivative(f, y), derivative(f, z)], [x, y, z], grid: 5), x: min(xmin, xmax - 0.5)..xmax, y: min(xmin, xmax - 0.5)..xmax, z: min(xmin, xmax - 0.5)..xmax, title: '3D Gradient Field ∇f(x, y, z)', height: 430),
      '3D gradient field is not available for this expression.'
    ),
    if(
      length(freeVariables(f)) == 0 or freeVariables(f) == ['x'],
      match(
        plotView,
        'complex2d', try(
          plot(complex(f, x), x: min(xmin, xmax - 0.5)..xmax, y: min(xmin, xmax - 0.5)..xmax, title: 'Complex Domain Coloring f(z)', height: 460),
          'Complex domain coloring is not available for this expression.'
        ),
        'complex3d', try(
          plot3D(complex3D(f, x, grid: 48), x: min(xmin, xmax - 0.5)..xmax, y: min(xmin, xmax - 0.5)..xmax, title: 'Complex Analytic Landscape |f(z)|', height: 460),
          '3D complex landscape is not available for this expression.'
        ),
        try(
          plot(
            [
              curve(f, label: 'f(x)', color: '#3b82f6'),
              try(curve(derivative(f, x), label: 'df/dx', color: '#10b981'), ''),
              try(curve(derivative(f, x, order: 2), label: 'd²f/dx²', color: '#f59e0b', visible: false), ''),
              try(curve(derivative(f, x, order: 3), label: 'd³f/dx³', color: '#ec4899', visible: false), ''),
              try(curve(integrate(f, x), label: '∫ f(x) dx', color: '#06b6d4', visible: false), ''),
              try(scatter(solve(f = 0, x), label: 'Roots', color: '#2563eb'), ''),
              try(scatter(extrema(f, x, range: min(xmin, xmax - 0.5)..xmax, kind: 'min'), label: 'Local Min', color: '#10b981'), ''),
              try(scatter(extrema(f, x, range: min(xmin, xmax - 0.5)..xmax, kind: 'max'), label: 'Local Max', color: '#ef4444'), '')
            ],
            x,
            x: min(xmin, xmax - 0.5)..xmax,
            title: 'Real Graph (Click Legend to Toggle Derivatives & Integral)',
            height: 430
          ),
          'Plot is not available for this expression.'
        )
      ),
      'Plot requires a function of x, (x, y), or (x, y, z).'
    )
  )
)
```

## Algebra

### Normal Forms

| Form | Result |
| --- | --- |
| Simplified | {{try(simplify(f), '—')}} |
| Expanded | {{try(expand(f), '—')}} |
| Factored | {{try(factor(f), '—')}} |
| Approximated | {{try(approximate(f), '—')}} |
| Rationalized | {{try(rationalize(f), '—')}} |

### Rational and Polynomial

| Operation | Result |
| --- | --- |
| Partial Fractions | {{try(partialFractions(f, x), '—')}} |
| Together | {{try(together(f), '—')}} |
| Canceled (GCD) | {{try(cancel(f), '—')}} |
| Collected in $x$ | {{try(collect(expand(f), x), '—')}} |
| Numerator | {{try(numerator(f), '—')}} |
| Denominator | {{try(denominator(f), '—')}} |

### Trigonometric and Complex

| Operation | Result |
| --- | --- |
| Trig Expanded | {{try(expandTrig(f), '—')}} |
| Trig Simplified | {{try(simplifyTrig(f), '—')}} |
| Exponential Form | {{try(rewrite(f, 'exp'), '—')}} |
| Trigonometric Form | {{try(rewrite(f, 'trig'), '—')}} |
| Rectangular Form | {{try(toRectangular(f), '—')}} |
| Polar Form | {{try(toPolar(f), '—')}} |

## Differentiation

| Operator | Result |
| --- | --- |
| $\frac{df}{dx}$ | {{try(derivative(f, x), '—')}} |
| $\frac{d^2 f}{dx^2}$ | {{try(derivative(f, x, order: 2), '—')}} |
| $\frac{d^3 f}{dx^3}$ | {{try(derivative(f, x, order: 3), '—')}} |

## Integration and Improper Integrals

```math hide-code
intA := input(match(preset, '(3*x + 5) / (x^3 - x)', 2, 'cos(x) / x^2', 1, '1 / (x * (x + 1))', 1, 'gamma(x)', 1, 'root(x, 3) * exp(-x)', 0, 'lambertW(x)', 0, -2), label: 'Lower bound a');
intB := input(match(preset, '(3*x + 5) / (x^3 - x)', 4, 'cos(x) / x^2', 3, '1 / (x * (x + 1))', 3, 'gamma(x)', 4, 'polylog(2, x)', 1, 2), label: 'Upper bound b')
```

| Integral | Result |
| --- | --- |
| Indefinite $\int f(x) \, dx$ | {{try(integrate(f, x), '—')}} |
| Definite $\int_a^b f(x) \, dx$ | {{try(integrate(f, x, intA..intB), '—')}} |
| Numerical $\int_a^b f(x) \, dx$ | {{if(length(freeVariables(f)) == 0 or freeVariables(f) == ['x'], try(numericIntegrate(f, x, intA..intB), '—'), '—')}} |
| Half-Line $\int_0^\infty f(x) \, dx$ | {{if(length(freeVariables(f)) == 0 or freeVariables(f) == ['x'], try(integrate(f, x, 0..infinity), '—'), '—')}} |
| Full-Line $\int_{-\infty}^\infty f(x) \, dx$ | {{if(length(freeVariables(f)) == 0 or freeVariables(f) == ['x'], try(integrate(f, x, -infinity..infinity), '—'), '—')}} |

## Integral Transforms

| Transform | Result |
| --- | --- |
| Laplace ℒ{$f$}($s$) | {{if(length(freeVariables(f)) == 0 or freeVariables(f) == ['x'], try(laplaceTransform(f, x, s), '—'), '—')}} |
| Inverse Laplace ℒ⁻¹{$f$}($t$) | {{if(length(freeVariables(f)) == 0 or freeVariables(f) == ['x'], try(inverseLaplaceTransform(f, x, t), '—'), '—')}} |
| Fourier ℱ{$f$}($\omega$) | {{if(length(freeVariables(f)) == 0 or freeVariables(f) == ['x'], try(fourierTransform(f, x, omega), '—'), '—')}} |
| Inverse Fourier ℱ⁻¹{$f$}($t$) | {{if(length(freeVariables(f)) == 0 or freeVariables(f) == ['x'], try(inverseFourierTransform(f, x, t), '—'), '—')}} |

## Power Series

```math hide-code
s0 := input(match(preset, '1 / (x * (x + 1))', 1, 'gamma(x)', 1, 0), label: 'Expansion point x₀');
order := slider(1..8, initial: match(preset, '(exp(x) - 1 - x - x^2 / 2) / x^3', 5, 4), step: 1, label: 'Order n')
```

| Expansion (at $x_0$ = {{s0}}, order $n$ = {{order}}) | Result |
| --- | --- |
| Formal Series | {{if(length(freeVariables(f)) >= 2, '—', try(series(f, x, at: s0, order: order), '—'))}} |
| Truncated Polynomial | {{if(length(freeVariables(f)) >= 2, '—', try(taylor(f, x, at: s0, order: order), '—'))}} |

## Sums and Products

| Discrete Operator | Result |
| --- | --- |
| Finite Sum $\sum_{x=1}^n f(x)$ | {{if(length(freeVariables(f)) >= 2, '—', try(sum(f, x, 1..n), '—'))}} |
| Infinite Sum $\sum_{x=1}^\infty f(x)$ | {{if(length(freeVariables(f)) >= 2, '—', try(sum(f, x, 1..infinity), '—'))}} |
| Antidifference Δ⁻¹ $f(x)$ | {{if(length(freeVariables(f)) >= 2, '—', try(indefiniteSum(f, x), '—'))}} |
| Product $\prod_{x=1}^n f(x)$ | {{if(length(freeVariables(f)) >= 2, '—', try(product(f, x, 1..n), '—'))}} |

## Evaluation and Limits

```math hide-code
x0 := input(match(preset, '1 / (x * (x + 1))', 1, 'gamma(x)', 1, 0), label: 'Point x₀')
```

| Quantity | Result |
| --- | --- |
| Value $f(x_0)$ | {{try(substitute(f, x = x0), '—')}} |
| $\lim_{x \to x_0} f(x)$ | {{if(length(freeVariables(f)) >= 2, '—', try(limit(f, x, x0), '—'))}} |
| $\lim_{x \to x_0^-} f(x)$ | {{if(length(freeVariables(f)) >= 2, '—', try(limit(f, x, x0, direction: 'left'), '—'))}} |
| $\lim_{x \to x_0^+} f(x)$ | {{if(length(freeVariables(f)) >= 2, '—', try(limit(f, x, x0, direction: 'right'), '—'))}} |
| $\lim_{x \to +\infty} f(x)$ | {{if(length(freeVariables(f)) >= 2, '—', try(limit(f, x, infinity), '—'))}} |
| $\lim_{x \to -\infty} f(x)$ | {{if(length(freeVariables(f)) >= 2, '—', try(limit(f, x, -infinity), '—'))}} |

## Equations, Roots and Extrema

| Condition | Result |
| --- | --- |
| Roots $f(x) = 0$ | {{if(length(freeVariables(f)) >= 2, '—', try(solve(f = 0, x), '—'))}} |
| Positive $f(x) > 0$ | {{if(length(freeVariables(f)) >= 2, '—', try(solve(f > 0, x), '—'))}} |
| Critical $\frac{df}{dx} = 0$ | {{if(length(freeVariables(f)) >= 2, '—', try(solve(derivative(f, x) = 0, x), '—'))}} |
| Inflection $\frac{d^2 f}{dx^2} = 0$ | {{if(length(freeVariables(f)) >= 2, '—', try(solve(derivative(f, x, order: 2) = 0, x), '—'))}} |
| Local Minima on $[x_min, x_max]$ | {{if(length(freeVariables(f)) == 0 or freeVariables(f) == ['x'], try(extrema(f, x, range: min(xmin, xmax - 0.5)..xmax, kind: 'min'), '—'), '—')}} |
| Local Maxima on $[x_min, x_max]$ | {{if(length(freeVariables(f)) == 0 or freeVariables(f) == ['x'], try(extrema(f, x, range: min(xmin, xmax - 0.5)..xmax, kind: 'max'), '—'), '—')}} |

## Multivariable Calculus

| Operator | Result |
| --- | --- |
| Free Variables | {{freeVariables(f)}} |
| Gradient $\nabla f$ | {{if(length(freeVariables(f)) >= 2, try(gradient(f, freeVariables(f)), '—'), '—')}} |
| Laplacian $\Delta f$ | {{if(length(freeVariables(f)) >= 2, try(laplacian(f, freeVariables(f)), '—'), '—')}} |
| Hessian $H$ | {{if(length(freeVariables(f)) >= 2, try(hessian(f, freeVariables(f)), '—'), '—')}} |
| Hessian Determinant $\det(H)$ | {{if(length(freeVariables(f)) >= 2, try(determinant(hessian(f, freeVariables(f))), '—'), '—')}} |
| Stationary $\nabla f = 0$ | {{if(length(freeVariables(f)) >= 2, try(solveSystem(gradient(f, freeVariables(f)), freeVariables(f)), '—'), '—')}} |
| Iterated Integral | {{if(length(freeVariables(f)) >= 2, try(integrateMultiple(f, freeVariables(f)), '—'), '—')}} |

## Output and Bytecode VM

| Representation | Value |
| --- | --- |
| Canonical String | {{format(f)}} |
| LaTeX | {{latex(f)}} |

```math hide-code
try(bytecode(f), '—')
```
