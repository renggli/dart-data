# Symbolic Integration & Numerical Quadrature

Integration reverses differentiation to accumulate area, probability mass, and physical flux. While symbolic algorithms (`integrate`) compute exact closed-form antiderivatives via partial fractions, substitution, and integration by parts, adaptive numerical quadrature (`nintegrate`) delivers high-precision estimates even when no elementary antiderivative exists.

## 1. Antiderivatives & the Fundamental Theorem

Integration by parts evaluates products of polynomials and exponentials exactly. Compute an indefinite antiderivative and verify by differentiation that $\frac{dF}{dx}$ recovers the original integrand:

```math
F := integrate(x^2 * exp(-x), x)
```

```math
recovered := simplify(expand(diff(F, x)))
```

For rational functions with reducible denominators, partial-fraction decomposition (`apart`) splits the integrand into elementary logarithms:

```math
apart(1 / (x^2 - 1), x)
```

```math
integrate(1 / (x^2 - 1), x)
```

## 2. Definite Integrals & Signed Area

Compare the exact definite integral $\int_0^{\pi} x \sin(x) \, dx$ against adaptive numerical quadrature over `[0, π]`:

```math
exactSine := integrate(x * sin(x), x, 0..pi)
```

```math
numSine := nintegrate(x * sin(x), x, 0..pi)
```

Symbolic integration yields exact area {{exactSine}}, matching adaptive quadrature {{numSine}}.

## 3. The Gaussian Integral & Finite-Window Convergence

The Gaussian bell $g(x) = exp(-a * x^2)$ has no elementary antiderivative, yet its improper integral over the entire real line evaluates cleanly to:

$$
\int_{-\infty}^{\infty} e^{-a x^2} \, dx = \sqrt{\frac{\pi}{a}}
$$

Verify the standard $a = 1$ improper integral symbolically first:

```math
gaussExact := integrate(exp(-x^2), x, -infinity..infinity)
```

Now vary the decay rate $a$ and symmetric truncation window `[-L, L]` directly above the bell curve and numerical integral to see how quickly finite quadrature saturates the exact total area $\sqrt{\frac{\pi}{a}}$:

```math
a := slider(0.25..3, default: 1, step: 0.25, label: 'width parameter a');
L := slider(0.5..5, default: 3, step: 0.25, label: 'truncation window L');
```

```math
plot(exp(-a * x^2), x, x: -L..L, y: 0..1.1, title: 'Gaussian Bell Curve e^(-a·x²) Over [-L, L]', height: 360)
```

```math
numWindow := nintegrate(exp(-a * x^2), x, -L..L)
```

```math
exactTotal := approx(sqrt(pi / a))
```

Over `[-L, L]` with $L$ = {{L}}, the captured area is {{numWindow}} compared against the infinite-line limit $\sqrt{\frac{\pi}{a}}$ ≈ {{exactTotal}} (with exact $a = 1$ value {{gaussExact}}).

## 4. Damped Oscillatory Improper Integrals

Exponentially damped waves converge absolutely on `[0, ∞)` despite oscillating infinitely many times between positive and negative lobes:

```math
dampedExact := integrate(exp(-x) * sin(x), x, 0..infinity)
```

```math
dampedNum := nintegrate(exp(-x) * sin(x), x, 0..20)
```

Symbolic integration gives exact net area {{dampedExact}}, in full agreement with numerical quadrature {{dampedNum}}.
