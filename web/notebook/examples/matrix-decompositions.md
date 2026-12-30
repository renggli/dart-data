# Decompositions, Matrix Functions & Log Plots

Numerical linear algebra relies on specialized matrix factorizations to solve linear systems, measure sensitivity, and evaluate transcendental functions of matrices.

## Factorizations, Indexing & Conditioning

Define a symmetric positive-definite (SPD) 2×2 matrix $P$ and an overdetermined rectangular 3×2 matrix $M$. SPD matrices admit a fast **Cholesky** factorization $P = L * L^T$, while **SVD** and **QR** extend cleanly to rectangular matrices to compute the Moore–Penrose **pseudoinverse** `pinv(M)`:

```math
P := [[4, 1], [1, 3]]
```

```math
M := [[3, 1], [1, 2], [0, 1]]
```

```math
P[0, 1]
```

```math
P[0]
```

```math
cholesky(P)
```

```math
svd(M)
```

```math
qr(M)
```

```math
lu(P)
```

```math
pinv(M)
```

```math
cond(P)
```

The off-diagonal entry $P[0, 1]$ is {{r[3]}}, and the condition number `cond(P)` is {{r[10]}} — close to `1`, meaning linear systems involving $P$ are very well conditioned and insensitive to rounding error.

## Matrix Exponential, Square Root & Logarithm

Just as scalar functions generalize via power series and eigenvalues, `expm`, `sqrtm`, and `logm` lift the exponential, square root, and logarithm to matrices (for example, `expm(A * t)` solves the coupled linear ODE system `x' = A * x`):

```math
expm(P)
```

```math
sqrtm(P)
```

```math
logm(P)
```

Verify directly that squaring `sqrtm(P)` and exponentiating `logm(P)` both recover $P$:

```math
sqrtm(P) * sqrtm(P)
```

```math
expm(logm(P))
```

## Semi-Log & Log-Log Scaling Plots

Logarithmic axes convert multiplicative relationships into straight lines: exponential decay `exp(-x)` becomes linear on a **semi-log** plot (`yscale: 'log'`), while a power law `y = x^2` becomes a line of slope `2` on a **log-log** scatter plot (`xscale: 'log', yscale: 'log'`):

```math
plot(exp(-x), x, x: 0..8, yscale: 'log', title: 'Exponential Decay (Semi-Log Scale)')
```

```math
scatter([1, 2, 4, 8, 16], [1, 4, 16, 64, 256], xscale: 'log', yscale: 'log', title: 'Quadratic Power Law (Log-Log)')
```
