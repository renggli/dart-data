# Design: Sparse Linear Algebra, Preconditioned Krylov & Dense Extensions

## 1. Context & Current State

`package:data/linear.dart` (`lib/src/linear/`) provides dense and sparse linear algebra:

- Dense containers: `Vector<T>`, `Matrix<T>` (implementing `LinearOperator<T>`), plus unboxed extension types `Float64Vector` and `Float64Matrix`.
- Decompositions (`lib/src/linear/decomposition/`): `CholeskyDecomposition`, `LUDecomposition`, `QRDecomposition`, `SingularValueDecomposition`, `EigenvalueDecomposition`, and `MatrixNormExtension` (`cond`, `norm`, `rank`, `pseudoInverse`, `rref`, `trace`, `det`).
- Direct & iterative solvers (`lib/src/linear/solvers/`): `direct.dart` (LAPACK `dgesv`/`dgels`), `tridiagonal.dart`, and `iterative.dart` (`solveIterative` with `IterativeMethod.conjugateGradient` and `IterativeMethod.gmres` over `LinearOperator<T>`).
- Sparse matrices (`lib/src/linear/sparse/`): `CooMatrix<T>`, `CsrMatrix<T>`, `CscMatrix<T>` implementing `LinearOperator<T>` with conversions (`toCsr`, `toCsc`, `toCoo`, `toDense`), transpose, addition/subtraction/scaling, and `apply(Vector<T>)`.

## 2. Problem & Gaps

1. **Incomplete sparse algebra & solvers**:
   - No sparse-sparse matrix multiplication (`CsrMatrix * CsrMatrix -> CsrMatrix`, `CscMatrix * CscMatrix -> CscMatrix`).
   - No sparse triangular solves (`solveLowerTriangular` / `solveUpperTriangular`) and no sparse direct solvers (simplicial Cholesky / LDLᵀ or sparse LU with fill-reducing ordering).
2. **Unpreconditioned Krylov solvers**:
   - `solveIterative` (`lib/src/linear/solvers/iterative.dart`) lacks a `Preconditioner<T>` abstraction (Jacobi, SSOR, ILU(0), IC(0)), causing poor convergence on ill-conditioned sparse PDE/graph systems.
   - Only `conjugateGradient` (SPD) and `gmres` (general) are supported—missing `biCgStab` (low-memory nonsymmetric), `minres` (symmetric indefinite), and `lsqr` (sparse rectangular least squares).
3. **Dense LAPACK & precision gaps**:
   - `LUDecomposition` (`lib/src/linear/decomposition/lu.dart`) and `QRDecomposition` (`lib/src/linear/decomposition/qr.dart`) do not delegate `Float64List` factorizations to LAPACK (`dgetrf`/`dgeqrf`); `EigenvalueDecomposition` only accelerates symmetric matrices (`dsyev`), not general matrices (`dgeev`).
   - No `Float32Matrix` / `Float32Vector` extension types despite `Blas.sgemm`/`sgemv`/`sdot` existing in `acceleration`.
   - Missing `nullSpace` (from SVD) and matrix functions (`expm`, `sqrtm`, `logm`).

## 3. Proposed API & Architecture

### 3.1 Sparse Multiplication & Direct Solvers (`lib/src/linear/sparse/`)

- Add Gustavson's row-by-row `CsrMatrix<T> operator *(CsrMatrix<T> other)` (and matching `CscMatrix` / `CooMatrix` delegation) with zero-entry pruning.
- Add `SparseLU` (Gilbert-Peierls left-looking sparse LU on `CscMatrix<double>`) and `SparseCholesky` (up-looking/supernodal simplicial LDLᵀ on symmetric `CscMatrix<double>`), paired with Approximate Minimum Degree (`amdOrder`) or Reverse Cuthill-McKee (`rcmOrder`) permutation utilities.

### 3.2 Preconditioners & Extended Krylov Solvers (`lib/src/linear/solvers/`)

```dart
abstract interface class Preconditioner<T> {
  Vector<T> apply(Vector<T> x);
}

class JacobiPreconditioner<T> implements Preconditioner<T> { ... }
class IncompleteLuPreconditioner implements Preconditioner<double> { ... } // ILU(0)
class IncompleteCholeskyPreconditioner implements Preconditioner<double> { ... } // IC(0)
```

Extend `IterativeMethod` with `biCgStab`, `minres`, and `lsqr`, and add `Preconditioner<T>? preconditioner` to `solveIterative`:

```dart
Vector<T> solveIterative<T>(
  LinearOperator<T> a,
  Vector<T> b, {
  IterativeMethod method = IterativeMethod.gmres,
  Preconditioner<T>? preconditioner,
  Vector<T>? x0,
  int restart = 30,
  double tolerance = 1e-10,
  int maxIterations = 1000,
});
```

### 3.3 `Float32Matrix` / `Float32Vector` & Dense Completions

- Add `Float32Matrix` and `Float32Vector` extension types mirroring `Float64Matrix` and `Float64Vector`, routing through `Blas.sgemm`, `Blas.sgemv`, `Blas.sdot`, and `Blas.saxpy`.
- Wire `LUDecomposition` and `QRDecomposition` on `Float64List` to `Lapack.dgetrf` / `Lapack.dgeqrf`.
- Add `MatrixNormExtension.nullSpace({double? tolerance})` via `SingularValueDecomposition`.
- Add `MatrixExponentialExtension` (`expm()` using Higham's scaling-and-squaring Padé(13), `sqrtm()` using Schur-Parlett / Denman-Beavers).

## 4. Implementation Plan / Phases

- **Phase 1 (1.0 Must-Have)**:
  1. Add `Preconditioner<T>` (`JacobiPreconditioner`, `IncompleteLuPreconditioner`) and `IterativeMethod.biCgStab` to `solveIterative`.
  2. Implement `CsrMatrix` *`CsrMatrix` (SpMM) and `CscMatrix`* `CscMatrix`.
  3. Add `nullSpace` on `Matrix<num>` via SVD and wire `LUDecomposition` / `QRDecomposition` to LAPACK (`dgetrf` / `dgeqrf`) once `acceleration` exposes them.
- **Phase 2 (Sparse Direct & Matrix Functions)**:
  1. Implement `SparseCholesky` (LDLᵀ) and `SparseLU` with RCM/AMD ordering.
  2. Add `IterativeMethod.minres` and `IterativeMethod.lsqr`.
  3. Add `expm()` and `sqrtm()`.
- **Phase 3 (`Float32` Extension Types)**:
  1. Add `Float32Matrix` and `Float32Vector` with full `Blas.s*` / `Lapack.s*` parity.

## 5. Verification & Benchmarks

- Verify sparse-sparse multiplication and `SparseLU`/`SparseCholesky` against dense `Matrix.solve` on SuiteSparse-style banded/Laplacian matrices (`n = 500..5000`).
- Verify preconditioned CG/GMRES/BiCGSTAB iteration-count reductions on 2D Poisson and convection-diffusion operators.
- Benchmark `LUDecomposition`, `QRDecomposition`, SpMM, and `expm` in `bin/benchmark_runner.dart`.

## 6. Open Decisions / Risks

- **Sparse return type of `CooMatrix.matmul`**: `CooMatrix` currently exposes `LinearOperator<T> matmul(LinearOperator<T> other)`; unify sparse `operator *` so `CsrMatrix * CsrMatrix` returns `CsrMatrix<T>` without breaking `LinearOperator` polymorphism.
- **`IterativeResult` vs `Vector<T>`**: `solveIterative` returns `Vector<T>` directly; if convergence diagnostics (iterations, residual norm, converged flag) are desired for 1.0 without changing `solveIterative`, consider adding `solveIterativeResult` or throwing/callback on non-convergence cleanly.
