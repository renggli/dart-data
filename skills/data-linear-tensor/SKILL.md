---
name: data-linear-tensor
description: N-dimensional strided Tensor, unboxed Float64Tensor, Matrix, Vector, sparse direct/Krylov solvers, and dense matrix decompositions in package:data/tensor.dart and package:data/linear.dart.
---

# Linear Algebra & N-Dimensional Tensors

Import `package:data/tensor.dart` for strided N-D arrays and `package:data/linear.dart` for matrices, vectors, decompositions, and solvers.

## Multi-Dimensional Tensors (`package:data/tensor.dart`)

- **Factories**: `Tensor.filled`, `Tensor.generate`, `Tensor.fromIterable`, `Tensor.fromObject`, `Tensor.zeros`, `Tensor.ones`, `Tensor.identity(rows, cols: ..., offset: ...)`, `Tensor.range(start, stop, step: ...)`, `Tensor.linearSpaced(start, stop, count: ..., endpoint: ...)`, and broadcasted `Tensor.select(condition, onTrue, onFalse)`.
- **Zero-Copy Views**: `reshape`, `transpose`, `swapAxes`, `squeeze`, `unsqueeze`, `flip`, `getRange`, and `slice(const [Slice(...), Slice.all])` share memory (`sharesMemoryWith`).
- **Elementwise & Math (`Vforce` on contiguous `Float64List`)**: `+`, `-`, `*`, `/`, unary `-`, `<`, `<=`, `>`, `>=`, `equalTo`, `notEqualTo`, `abs`, `sqrt`, `exp`, `log`, `sin`, `cos`, `tan`, `pow`, `powTensor`, `clamp`, `floor`, `ceil`, `round`.
- **Indexing, Sorting & Reductions**: `filter(mask)`, `gather(axis, indices)`, `scatter(axis, indices, values)`, `take(indices, axis: ...)`, `repeat`, `sort(axis: ..., ascending: true)`, `sortIndices`, `cumulativeSum`, `cumulativeProduct`, `sum`, `product`, `mean`, `min`, `max`, `variance`, `standardDeviation`, `norm`, `argMin`, `argMax`, `all`, `any`.
- **Contractions**: `matrixMultiply` (2D & batched), `tensorDot`, `innerProduct`, `outerProduct`, and `einsum('ij,jk->ik', [a, b])`.
- **Unboxed `Float64Tensor`**: Mirrored extension type exposing `.asTypedList` and unboxed fast paths (`sumAll`, `meanAll`, `minAll`, `maxAll`, `varianceAll`, `standardDeviationAll`, `norm`, `matrixMultiply`, `sin`, `cos`, `exp`, `log`, `sqrt`, `pow`, `clamp`, axis scans/reductions).

## Linear Algebra (`package:data/linear.dart`)

- **Zero-Copy Tensor Bridge**: Convert rank-2 and rank-1 tensors to matrices and vectors without copying via `tensor.asMatrixView()` and `tensor.asVectorView()`.
- **Containers**: `Matrix<T>`, `Vector<T>`, and zero-cost `Float64Matrix`, `Float64Vector`, `Float32Matrix`, `Float32Vector` extension types (with `.fromString`, `.fromPackedRows`, `.fromPackedColumns`, `distanceTo`, `Matrix.diagonal(offset: ...)`, and `IterableMatrixExtension` for `rows`/`columns`/`diagonals`/`rowMajor`/`columnMajor`/`spiral`/`zigZag`). Use `matrix.getUnchecked(r, c)` / `matrix[r][c]` and `matrix.scale(alpha)` (not `matrix * scalar`).
- **Decompositions & Functions**: `.lu`, `.qr`, `.cholesky`, `.svd()` (supporting `fullMatrices: false`, `computeVectors: false`, `.pseudoinverse()`, `.nullSpace()`, `.rank`, `.conditionNumber`), `.eigenvalue` (real and `Complex`), `.schur` (`A = Q T Q^T`), `.generalizedEigenvalue(b)` (`A x = λ B x`), `.expm()`, `.sqrtm()`, `.logm()`, `.determinant`, `.inverse()`, `.trace`.
- **Sparse & Iterative Solvers**: `CooMatrix`, `CsrMatrix`, `CscMatrix`, `SparseOrdering` (`rcm`, `amd`), `SparseCholeskyDecomposition`, `SparseLuDecomposition`, `solveTridiagonal`, `solveIterative` (`conjugateGradient`, `gmres`, `biCgStab`, `minres`, `lsqr`), matrix-free `sparseEigen` / `truncatedSvd` over `LinearOperator`, and preconditioners (`JacobiPreconditioner`, `SsorPreconditioner`, `IncompleteLuPreconditioner`, `IncompleteCholeskyPreconditioner`).

```dart
import 'package:data/linear.dart';
import 'package:data/tensor.dart';

void main() {
  final t = Float64Tensor.fromIterable([4.0, 1.0, 1.0, 3.0], shape: [2, 2]);
  final mat = t.asMatrixView();
  final b = Float64Vector.fromList([1.0, 2.0]);
  final x = mat.cholesky.solveVector(b);
  assert(mat.determinant == 11.0 && x.length == 2);
}
```
