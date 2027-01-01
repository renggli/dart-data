---
title: Matrix Factorizations & Least Squares
description: RREF, LU elimination, Cholesky SPD factorization, interactive condition-number explosion, and overdetermined QR, SVD, and Moore-Penrose pseudoinverses.
---

# Matrix Factorizations & Least Squares

Solving linear systems $A x = b$ cleanly and stably depends on exploiting matrix structure. Square general systems factor via **LU** elimination, symmetric positive-definite (SPD) matrices admit a fast **Cholesky** factorization `P = L · Lᵀ`, and overdetermined rectangular systems are projected onto their closest least-squares solution via **QR**, **SVD**, and the Moore–Penrose **pseudoinverse**.

## Exact Elimination: RREF, LU & Coupled Systems

Row-reduced echelon form (`rowEchelon`) and symbolic linear solving (`solveSystem`) find the exact solution to a coupled 3×3 linear system, while `lu` factors the coefficient matrix into lower- and upper-triangular factors:

```math
rowEchelon([[1, 2, -1, 3], [2, -1, 3, 7], [-1, 1, 2, 4]])
```

```math
solveSystem([x + 2 * y - z = 3, 2 * x - y + 3 * z = 7, -x + y + 2 * z = 4], [x, y, z])
```

```math
B := [[2, 1, 0], [1, 3, 1], [0, 1, 2]]
```

```math
lu(B)
```

```math
B * inverse(B)
```

## Symmetric Positive-Definite Systems & Cholesky

When $P$ is symmetric and positive definite (`xᵀ P x > 0` for all $x \ne 0$), Cholesky factorization `P = L · Lᵀ` computes a unique lower-triangular square root in half the operations of LU without needing pivoting:

```math
P := [[4, 1], [1, 3]]
```

```math
L := cholesky(P)
```

```math
L * transpose(L)
```

Zero-based indexing extracts individual entries (`P[0, 1]` = {{P[0, 1]}}) or full rows (`P[0]` = {{P[0]}}), and multiplying `L · Lᵀ` reconstructs $P$ exactly.

## Conditioning & Near-Singularity Sensitivity

The 2-norm **condition number** `κ(H) = σ_max / σ_min` measures how severely small perturbations in $b$ get amplified in `x = H⁻¹ b`. Consider the nearly collinear 2×2 matrix `H(ε) = [[1, 1], [1, 1 + ε]]`. Slide $\epsilon$ toward zero below to watch numerical sensitivity explode:

```math
eps := slider(0.01..1, initial: 0.1, step: 0.01, label: 'Perturbation ε')
```

```math
H := [[1, 1], [1, 1 + eps]]
```

```math
inverse(H)
```

At $\epsilon$ = {{eps}}, the condition number `conditionNumber(H)` = {{conditionNumber(H)}} — growing inversely with $\epsilon$ as the two rows approach linear dependence.

## Overdetermined Systems: QR, SVD & Pseudoinverse

A tall 3×2 matrix $M$ has more equations than unknowns, so $M x = b$ rarely has an exact solution. Orthogonal **QR** factorization ($M = Q R$) and the **Singular Value Decomposition** (`M = U Σ Vᵀ`) both yield the unique minimum-norm least-squares solution via the Moore–Penrose pseudoinverse `M⁺ = (Mᵀ M)⁻¹ Mᵀ`:

```math
M := [[3, 1], [1, 2], [0, 1]]
```

```math
qr(M)
```

```math
svd(M)
```

```math
Mpinv := pseudoinverse(M)
```

```math
Mpinv * M
```

Multiplying the pseudoinverse `M⁺` on the left recovers the 2×2 identity matrix, confirming that `M⁺` projects 3D observations cleanly onto the 2D column space of $M$.
