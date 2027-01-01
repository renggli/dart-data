---
title: Orthogonal Polynomials: Legendre & Chebyshev
description: Interactive degree explorer for Legendre and Chebyshev families, exact L² orthogonality, trigonometric equioscillation, and Gauss-Legendre quadrature nodes.
---

# Orthogonal Polynomials: Legendre & Chebyshev

The monomial basis `1, x, x², x³, ...` becomes nearly linearly dependent on `[-1, 1]` at high degree, making least-squares fitting and interpolation numerically ill-conditioned. Classical **orthogonal polynomials** cure this by constructing mutually perpendicular polynomial bases with sharply localized oscillations and clustered roots.

## Interactive Legendre & Chebyshev Explorer

Both families coincide for degrees $0$ and $1$ ($P_0 = T_0 = 1$ and $P_1 = T_1 = x$) before separating sharply at degree $n \ge 2$. Sweep the polynomial degree $n$ below to compare the **Legendre** polynomial $P_n(x)$ (orthogonal with uniform weight $1$) against the **Chebyshev** polynomial of the first kind $T_n(x)$ (orthogonal with weight $(1 - x^2)^{-1/2}$):

```math
n := slider(2..8, default: 4, step: 1, label: 'Degree n')
```

At degree $n$ = {{n}}: $P_n(x)$ = {{legendreP(n, x)}} and $T_n(x)$ = {{chebyshevT(n, x)}}.

```math
plot(
  [
    layer(legendreP(n, x), label: 'Legendre Pₙ(x)', color: '#3b82f6'),
    layer(chebyshevT(n, x), label: 'Chebyshev Tₙ(x)', dashed: true, color: '#ef4444')
  ],
  x,
  x: -1..1,
  y: -1.15..1.15,
  title: 'Legendre Pₙ(x) vs. Chebyshev Tₙ(x) on [-1, 1]',
  height: 420
)
```

Both families satisfy $P_n(1) = T_n(1) = 1$, yet every peak and valley of $T_n(x)$ touches ±1 with identical amplitude (**equioscillation**), whereas the interior peaks of $P_n(x)$ stay visibly smaller than its boundary values.

## Exact L² Orthogonality of Legendre Polynomials

Legendre polynomials satisfy the exact $L^2$ orthogonality relation on `[-1, 1]`:

$$
\int_{-1}^{1} P_m(x) P_n(x) \, dx = \begin{cases} 0 & m \ne n \\ \frac{2}{2 n + 1} & m = n \end{cases}
$$

Verify both a vanishing cross-product and exact squared norms symbolically:

```math
integrate(legendreP(2, x) * legendreP(3, x), x, -1..1)
```

```math
integrate(legendreP(3, x)^2, x, -1..1)
```

```math
integrate(legendreP(4, x)^2, x, -1..1)
```

## Chebyshev Equioscillation & Trigonometric Identity

Chebyshev polynomials are cosines viewed on the horizontal projection $x = \cos(\theta)$:

$$
T_n(\cos(\theta)) = \cos(n \theta)
$$

Verify directly that expanding $\cos(4 \theta)$ in powers of $\cos(\theta)$ matches $T_4(\cos(\theta))$ identically:

```math
expandTrig(cos(4 * theta))
```

```math
chebCheck := simplify(expand(rewrite(chebyshevT(4, cos(theta)) - cos(4 * theta), 'exp')))
```

Because $abs(T_n(x)) \le 1$ everywhere on `[-1, 1]` and hits ±1 at $n + 1$ alternating points, the monic scaled polynomial $2^{1 - n} T_n(x)$ minimizes the maximum deviation from zero among all monic degree-$n$ polynomials.

## Gauss–Legendre Nodes & Boundary Clustering

The zeros of $P_n(x)$ serve as the optimal abscissas for $n$-point **Gauss–Legendre quadrature**, integrating all polynomials up to degree $2 n - 1$ exactly. Solve for the exact nodes of $P_4(x)$:

```math
solve(legendreP(4, x) = 0, x)
```

Because $P_4(x)$ is even, its four nodes sit symmetrically at ±{{numericSolve(legendreP(4, x) = 0, x, range: 0..0.6)}} and ±{{numericSolve(legendreP(4, x) = 0, x, range: 0.6..1)}} — clustering closer to the endpoints ±1 than evenly spaced points, which eliminates Runge's oscillation in high-order polynomial interpolation.
