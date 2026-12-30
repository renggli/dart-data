# Linear Algebra & Spectral Analysis

Define a symmetric 2×2 matrix $A$ and inspect its trace, determinant, transpose, and exact inverse:

```math
A := [[5, 2], [2, 2]]
```

```math
trace(A)
```

```math
det(A)
```

```math
inv(A)
```

With determinant {{r[3]}} and trace {{r[2]}}, the inverse is {{r[4]}}.

## Characteristic Polynomial & Cayley-Hamilton

Compute the characteristic polynomial and exact eigenvalues of $A$:

```math
charpoly(A, lambda)
```

```math
eigenvals(A)
```

Verify the Cayley-Hamilton theorem directly by substituting $A$ into $A^2 - trace(A) * A + det(A) * I$:

```math
A * A - trace(A) * A + det(A) * [[1, 0], [0, 1]]
```

## 3×3 Rank & Coupled Linear Systems

Inspect row-reduced echelon form and solve a coupled 3×3 system simultaneously:

```math
rref([[1, 2, -1, 3], [2, -1, 3, 7], [-1, 1, 2, 4]])
```

```math
solvesystem([x + 2*y - z = 3, 2*x - y + 3*z = 7, -x + y + 2*z = 4], [x, y, z])
```

Verify a 3×3 matrix product with its inverse:

```math
B := [[2, 1, 0], [1, 3, 1], [0, 1, 2]]
```

```math
B * inv(B)
```
