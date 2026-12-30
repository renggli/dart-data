# Orthogonal Polynomials & Special Functions

Explore classical orthogonal polynomials interactively in degree $n$ and verify exact $L^2$ orthogonality.

## Legendre & Chebyshev Families

Adjust degree $n$ to compare the Legendre polynomial $P_n(x)$ and Chebyshev polynomial $T_n(x)$ side-by-side:

```math
n := slider(0..8, default: 3, step: 1, label: 'order n')
```

$P_n(x)$ = {{legendreP(n, x)}}, $T_n(x)$ = {{chebyshevT(n, x)}}.

```math
plot([legendreP(n, x), chebyshevT(n, x)], x, x: -1..1, title: 'Legendre Pₙ(x) vs. Chebyshev Tₙ(x)')
```

Legendre polynomials are mutually orthogonal on `-1..1`:

```math
integrate(legendreP(2, x) * legendreP(3, x), x, -1..1)
```

```math
integrate(legendreP(3, x)^2, x, -1..1)
```

## Bessel Functions & Gamma / Beta Values

Compare cylindrical Bessel waves $besselJ(0, x)$, $besselJ(1, x)$, and $besselJ(2, x)$:

```math
plot([besselJ(0, x), besselJ(1, x), besselJ(2, x)], x, x: 0..15, title: 'Bessel Functions of the First Kind')
```

Verify exact values of the Euler Gamma and Beta functions:

```math
gamma(1/2)
```

```math
beta(3, 4)
```

```math
approx(erf(1))
```
