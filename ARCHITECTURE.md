# Subsystem Architecture & Technical Specifications

This document describes the achieved architecture across all subsystems of `package:data`, detailing architectural rationale, invariants, design constraints, and internal interactions.

## 1. Core Design Philosophy & Memory Model

### 1.1 Eager Evaluation Model

- **Reasoning**: Deferred or lazy wrapper graphs (e.g. expression-template views for binary operations, matrix products, and transpositions) create anti-patterns in numeric kernels:
  - Deeply nested polymorphic call trees that destroy CPU cache locality and defeat VM inline caching.
  - Silent repeated recomputations whenever elements are accessed multiple times.
  - Hidden memory retention chains preventing garbage collection of intermediate buffers.
- **Implementation & Constraints**:
  - All arithmetic operators (`+`, `-`, `*`, `/`, `matrixMultiply`) across `Tensor`, `Matrix`, and `Vector` are strictly eager.
  - When an arithmetic operation is invoked, computation executes immediately into a pre-allocated target buffer or a newly allocated contiguous buffer.
  - Structural view operations (`transpose`, `reshape`, `getRange`, `flip`) remain zero-copy by manipulating `Layout` strides and offsets, without wrapping deferred computation logic.

### 1.2 Memory Buffer Architecture & Aliasing Safety

- **Reasoning**: Scientific computations frequently execute operations where target buffers overlap with operand memory (e.g. `a = a + b` or in-place mutations). Without explicit aliasing guards, in-place evaluation silently corrupts unread input elements.
- **Implementation & Constraints**:
  - Direct `ByteBuffer` memory inspection utilities reside in `lib/src/type/utils/memory.dart`.
  - `sharesMemory(List a, List b)` and `hasOverlap(TypedData a, TypedData b)` verify whether two storage arrays share underlying physical RAM via byte buffer pointer arithmetic and byte offset inspection.
  - In `Tensor.unaryOperation`, `binaryOperation`, `matrixMultiply`, and `reduction`, memory aliasing between inputs and output targets is detected prior to loop execution.
  - If hazardous overlap is detected (e.g., writing to a broadcast operand's buffer), intermediate calculations automatically route through a temporary copy buffer before writing to the target.

### 1.3 Unified Type System & Algebraic Fields

- **Reasoning**: Numeric and scientific operations require consistent algebraic structures (identities, field operations, numerical stability). Immutable defaults eliminate race conditions:
  - `DataType.index`: Static constant `DataType.uint32` for indexing collections, rows, and columns.
  - `DataType.integer`: Static constant `DataType.int32` for integer arithmetic.
  - `DataType.float`: Static constant `DataType.float64` for floating point arithmetic.
- **Implementation & Constraints**:
  - Container constructors (`Tensor`, `Matrix`, `Vector`) and `DataType.newList` automatically respect `DataType.float` and `DataType.integer` when no explicit type is specified.
  - `Field<T>` and `ExtendedField<T>` in `lib/src/type/models/field.dart` define algebraic contracts:
    - `Field<T>` defines core algebraic and analytic operations: identities (`additiveIdentity`, `multiplicativeIdentity`), arithmetic (`add`, `sub`, `mul`, `div`, `neg`, `inv`, `scale`), discrete algebra (`mod`, `division`, `remainder`, `pow`, `modPow`, `modInverse`, `gcd`), analytic functions (`abs`, `norm`, `sqrt`, `exp`, `log`, `conjugate`), and limits (`nan`, `infinity`, `negativeInfinity`). Non-core/discrete operations provide default throwing implementations via `unsupportedOperation(...)`, while `conjugate` defaults to identity.
    - `ExtendedField<T>` extends `Field<T>` as the base class for fields with extended analytical domains.
  - Implemented across all built-in data types: floating-point (`Float32DataType`, `Float64DataType`), integers (`Int8DataType` through `Int64DataType`, unsigned variants), `BigIntDataType`, `ComplexDataType`, `FractionDataType`, `QuaternionDataType`, `DateTimeDataType` (`DataType.dateTime`, UTC epoch microseconds), `DurationDataType` (`DataType.duration`, integer microseconds), `NumericDataType`, `StringDataType`, `BooleanDataType`, `ObjectDataType`, `DynamicDataType`, and `NullableDataType`.
  - Exact fractional scaling: `IntegerField.scale` uses `(a * f).round()`, and `BigIntField.scale` uses exact `Fraction.fromDouble` multiplication before truncation, eliminating rounding drift.
  - Robustness & edge-case invariants: `Equality.isClose` rejects `NaN` or negative `epsilon`; `NullableEquality` propagates non-null `isEqual`/`isClose` (preserving IEEE-754 `NaN` inequality); `ComplexField` uses exact power-of-2 scaling in `div` and `sqrt` alongside overflow- and underflow-safe `norm`/`inv` (matched by `QuaternionField`) to prevent spurious overflow or underflow at extreme magnitudes without rounding drift; `Float64ComplexList.fromData` validates even buffer lengths at runtime; `ObjectDataType.cast` throws `ArgumentError` on invalid inputs.
  - **Dart 3 Class Modifiers & Subsystem Encapsulation**:
    - `DataType<T>` is an `abstract base class`, with category hierarchies `abstract base class TypedDataType<T, L>`, `IntegerDataType<L>`, and `FloatDataType<L>`. Subclasses must adhere to inheritance rules (`base` or `final`), preventing uncoordinated interface mocking across libraries while avoiding `sealed` file-confinement limits.
    - All built-in concrete data types (`Float64DataType`, `Int32DataType`, `BigIntDataType`, `ComplexDataType`, `FractionDataType`, `NumericDataType`, `BooleanDataType`, `StringDataType`, `ObjectDataType`, `NullableDataType`, etc.) are `final class`.
    - `Field<T>` and `ExtendedField<T>` are declared `abstract class`, providing default implementations for optional and discrete operations to eliminate boilerplate. Concrete field classes (`FloatField`, `IntegerField`, `BigIntField`, `ComplexField`, `FractionField`, `NumericField`, `ExprField`) extend `ExtendedField<T>` as `final class`, while `QuaternionField` extends `Field<Quaternion>` as `final class`.
    - `Equality<T>` is `abstract interface class Equality<T>`, with canonical `base class NaturalEquality<T> implements Equality<T>`, and all specialized equality classes declared `final class`.

### 1.4 Zero-Cost Extension Types (`Float64Tensor`, `Float64Matrix`, `Float64Vector`, `Float32Matrix`, `Float32Vector`)

- **Reasoning**: Generic `Tensor<double>`, `Matrix<double>`, and `Vector<double>` incur polymorphic method dispatch and generic type parameter overhead, preventing direct non-virtual access to typed array buffers without downcasting.
- **Implementation & Constraints**:
  - `Float64Tensor` in `lib/src/tensor/float64_tensor.dart` (exported in `lib/tensor.dart`), `Float64Matrix` & `Float64Vector` (`lib/src/linear/float64_matrix.dart`, `float64_vector.dart`), and `Float32Matrix` & `Float32Vector` (`lib/src/linear/float32_matrix.dart`, `float32_vector.dart`) exported in `lib/linear.dart`:
    - Defined as Dart 3.3+ extension types wrapping `Tensor<double>`, `Matrix<double>`, and `Vector<double>` with zero runtime heap allocation overhead.
    - Expose `asTypedList` property providing direct, unboxed access to the underlying `Float64List` or `Float32List` storage buffer.
    - Fast contiguous element access: inlined indexers bypass generic checks and bounds-checking cascades.
    - Implement inlined arithmetic operators (`+`, `-`, `*`, `/`, `-()`, `scale`) that bypass generic field abstraction and execute contiguous vector loops directly on `Float64List`/`Float32List` buffers.
    - On `Float64Tensor`: mirror `Tensor` creation factories and conditional selection (`zeros`, `ones`, `identity`, `range`, `linearSpaced`, `select`), dispatch unboxed `matrixMultiply` (`Blas.dgemm`), `norm` (`Blas.dnrm2`), scalar reductions (`sumAll`, `meanAll`, `minAll`, `maxAll`, `varianceAll`, `standardDeviationAll`), axis reductions and cumulative scans (`sum`, `prod`, `mean`, `min`, `max`, `variance`, `standardDeviation`, `cumulativeSum`, `cumulativeProduct`), narrowed `Float64List` binary ops, and vectorized/inlined elementwise ops (`abs`, `sqrt`, `exp`, `log`, `sin`, `cos`, `tan`, `pow`, `powTensor`, `clamp`, `floor`, `ceil`, `round`) via `Vforce` or direct contiguous loops with clean strided fallbacks.
    - On `Float64Matrix`/`Float32Matrix`: matrix multiplication (`*`) routes directly to native BLAS `dgemm`/`sgemm`, `apply` to `dgemv`/`sgemv`, `symmetricRankKUpdate` to `dsyrk`/`ssyrk`, and `solve` to LAPACK `dgesv`/`sgesv`.
    - On `Float64Vector`/`Float32Vector`: algebraic inner product (`dot`) routes directly to BLAS `ddot`/`sdot`, and Euclidean norm (`norm({pNorm = 2})`) routes directly to BLAS `dnrm2`/`snrm2` when `p = 2`.
    - Seamless subtyping: `Float64Tensor implements Tensor<double>`, `Float64Matrix`/`Float32Matrix implement Matrix<double>`, and `Float64Vector`/`Float32Vector implement Vector<double>`, enabling them to pass transparently into any existing API accepting generic floating-point containers.

### 1.5 Cross-Cutting Shared Utilities (`lib/src/shared/`)

- **Reasoning**: Low-level mathematical primitives and generic type checks are needed across independent subsystems (`type`, `acceleration`, `linear`, `polynomial`, `symbolic`) without creating circular sub-library dependencies.
- **Implementation & Constraints**:
  - `lib/src/shared/math.dart`: Dependency-free numeric helpers (`hypot`, `givensRotation`, and `intGcd`) with overflow- and underflow-safe scaling, reused across LAPACK pure-Dart fallbacks, Schur/QZ decompositions, Krylov solvers (`minres`, `lsqr`), and symbolic/polynomial arithmetic.
  - `lib/src/shared/types.dart`: Generic type-reflection helpers (`typeOf<T>()` and `isGeneralType<T>()`) supporting nullable top-type detection (`Object`, `Object?`, `dynamic`) across `DataType` and `Polynomial`.

---

## 2. Tensor Subsystem (`package:data/tensor.dart`)

### 2.1 Unified N-D Strided `Layout`

- **Reasoning**: A single strided multidimensional representation unifies vectors, matrices, and N-dimensional tensors under identical memory indexing mathematics.
- **Implementation & Constraints**:
  - `Layout` (`lib/src/tensor/layout.dart`) models dimensions (`shape`), step sizes (`strides`), buffer displacement (`offset`), and whether storage is contiguous (`isContiguous`).
  - Zero-copy transformations produce new `Layout` instances referencing the same underlying `data` buffer:
    - `transpose({axes})` / `swapAxes(axis1, axis2)`: Reorder shape and strides arrays.
    - `squeeze({axis})` / `unsqueeze(axis)`: Remove or insert singleton axes of length `1`.
    - `reshape(newShape)`: Recomputes contiguous strides if layout permits; otherwise triggers a contiguous buffer copy.
    - `getRange({required int axis, int? start, int? end, int step = 1})`: Offsets the start pointer and truncates the dimension along `axis`.
    - `flip(axis)`: Negates the stride along `axis` and offsets the pointer to the end of the axis.
    - `isEmpty` / `isNotEmpty`: Reflect element count (`length == 0` / `length > 0`).

### 2.2 Contiguous Fast-Path Loops vs. Strided Iterators

- **Reasoning**: Generalized N-D multi-index translation (`toIndex(List<int> coords)`) requires loop overhead and coordinate allocation. Contiguous memory should run at raw array iteration speed.
- **Implementation & Constraints**:
  - All core operations (`unaryOperation`, `binaryOperation`) branch on `isContiguous`:
    - **Contiguous Path**: Directly loops over index range `0..length - 1` with a flat index counter, bypassing multi-index translation entirely. For `binaryOperation`, operands must share identical shapes, and if an explicit `target` is provided, it must also be contiguous and have matching dimension sizes.
    - **Strided / Non-Contiguous Path**: Uses `IndexIterator` to step through arbitrary non-contiguous and non-standard stride layouts.
  - **Target Shape Validation**: When a destination `target` is provided to `unaryOperation`, its shape must match `layout.shape` exactly; otherwise an `ArgumentError` is thrown, preventing memory overrun or corruption.

### 2.3 Broadcasting Semantics & Hazard Guards

- **Reasoning**: Multi-axis broadcasting enables element-wise operations between tensors of differing but compatible ranks/shapes (e.g. `[M, N] + [N]` or `[M, 1] * [1, N]`).
- **Implementation & Constraints**:
  - Shapes are aligned from trailing dimensions forward, inserting unit dimensions (`1`) for missing leading axes.
  - Dimensions match if they are equal or if either operand has size 1. Strides for broadcasted dimensions are set to 0.
  - Broadcaster guards detect when an in-place target matches an operand with stride 0 (broadcasted), forcing copy buffer allocation to prevent writing to memory shared across multiple coordinates.
  - **Broadcast Target Validation**: When an explicit `target` is provided to `binaryOperation`, its shape must exactly match the broadcasted output shape across all dimensions. If dimension lengths or ranks mismatch, an `ArgumentError` is thrown prior to evaluation, preventing truncated or corrupted writes.

### 2.4 Multi-Axis Reductions & Structural Manipulation

- **Reasoning**: Data science workflows require flexible axis aggregations and structural reshaping.
- **Implementation & Constraints**:
  - Standard creation & selection constructors on `Tensor<T>` (`zeros`, `ones`, `identity`, `range`, `linearSpaced`, `select`) construct numeric grids and perform 3-way broadcasted conditional selection.
  - Elementwise arithmetic, `Vforce`-accelerated transcendentals (`sqrt`, `exp`, `log`, `sin`, `cos`, `tan`, `pow`, `powTensor`), clamping (`clamp`), and rounding (`floor`, `ceil`, `round`) in `lib/src/tensor/operations/operation.dart` dispatch on `type` rather than runtime element values to guarantee identical VM and `dart2js`/`dart2wasm` semantics.
  - Reductions in `lib/src/tensor/operations/reduction.dart` (`sum`, `prod`, `mean`, `min`, `max`, `standardDeviation`, `variance`, `argMin`, `argMax`, `cumulativeSum`, `cumulativeProduct`, `sort`, `sortIndices`, and boolean quantifiers `all`, `any`) support arbitrary `axis`, `keepDims`, and `target` options, with overflow-safe Welford mean, `ScaledNormAccumulator` standard deviation / `L_p` norm fallbacks, unboxed `Float64List`/`Int64List`/`Int32List` in-place 3-way quicksort + insertion sort (with `NaN` placed last), and unboxed axis cumulative scans.
  - Axis reductions maintain accumulator buffers and stride directly along fibers without per-element coordinate allocation.
  - Element-wise comparisons include `equalTo` and `notEqualTo`; boolean operations include `~`, `&`, `|`, and `^`.
  - Structural & indexing operations in `lib/src/tensor/operations/manipulation.dart`:
    - `concatenate` / `concatenateAll`: Joins tensors along an existing axis using contiguous block copies or zero-allocation strided odometers.
    - `stack` / `stackAll`: Inserts a new dimension and concatenates along it.
    - `tile`: Replicates tensor dimensions periodically.
    - `pad`: Pads boundaries with specified constant fill values.
    - `split`: Divides a tensor along a specified axis into equal chunks as zero-copy views; validates positive chunk count and exact divisibility.
    - `splitWithSizes`: Partitions a tensor along a specified axis into chunks matching given partition sizes as zero-copy views; validates non-negative sizes and exact size sum matching.
    - `filter`: Selects elements where a matching-shape boolean mask is `true` into a flat 1D tensor.
    - `gather` / `scatter` / `take` / `repeat`: Axis-aware indexing, scattering, slice selection, and element repetition supporting negative indices wrapped modulo axis length.
  - Multi-axis strided slicing in `lib/src/tensor/layout.dart` and `lib/src/tensor/tensor.dart`:
    - `Slice({start, end, step})`: Specifies range and stride per axis, with `Slice.all` selecting all elements.
    - `Layout.slice(slices)` and `Tensor.slice(slices)`: Constructs zero-copy strided views recalculating `offset`, `shape`, `strides`, `length`, and `isContiguous`.
    - Conforms to Python/NumPy slicing rules: supports positive and negative steps (reversals), open-ended bounds (`null`), negative indices wrapping relative to dimension length, and boundary clamping for out-of-bounds indices. Missing trailing slices default to `Slice.all`.

### 2.5 Batched Matrix Multiplication

- **Reasoning**: Deep learning, graphics, and multivariate Kalman filters require batched matrix multiplication over arbitrary leading batch axes: `(..., M, K) x (..., K, N) -> (..., M, N)`.
- **Implementation & Constraints**:
  - `matrixMultiply` (`lib/src/tensor/operations/matmul.dart`) validates that inner dimensions match (`K`).
  - Evaluates outer batch iterations over the Cartesian product of leading batch dimensions via a zero-allocation strided batch odometer calling `Blas.dgemm`/`sgemm`/`zgemm` directly on contiguous 2D slices (with generic fallback for other element types and non-contiguous layouts).

### 2.6 Generalized Tensor Contraction & Einstein Summation (`tensorDot`, `einsum`)

- **Reasoning**: Scientific computing, quantum mechanics, and deep learning architectures require multi-axis tensor contractions and declarative index reductions.
- **Implementation & Constraints**:
  - `tensorDot` (`lib/src/tensor/operations/contraction.dart`): Contracts arbitrary subsets of axes between two tensors. Permutes free and contracted axes to form contiguous 2D block shapes, dispatches to accelerated 2D `matrixMultiply` (mapping to BLAS GEMM when float32/float64), and reshapes to output dimensions.
  - `innerProduct` and `outerProduct`: Specialized contractions representing full multi-axis inner products (yielding rank-0 scalar tensors) and zero-contraction outer products.
  - `einsum` (`lib/src/tensor/operations/einsum.dart`): Evaluates Einstein summation convention matching NumPy notation (e.g. `'ij,jk->ik'`, `'ii->'`, `'ij,ij->ij'`, `'bij,bjk->bik'`, `'i,j,k->ijk'`). Validates alphabetic subscript labels, strips arbitrary whitespace, parses explicit (`->`) and implicit output conventions, routes 2-operand Hadamard products to aligned element-wise multiplication and 2-operand contractions to `matrixMultiply`, and executes universal multi-index odometer evaluation for general contractions, diagonals, traces, and batched equations.

---

## 3. Linear Algebra & Sparse Subsystems (`package:data/linear.dart`)

### 3.1 Dense Matrix and Vector as Tensor Wrappers

- **Reasoning**: Rather than maintaining duplicate storage hierarchies, dense matrices and vectors are thin, zero-copy, rank-constrained wrappers around `Tensor<T>`.
- **Implementation & Constraints**:
  - `Matrix<T>` wraps a `Tensor<T>` where `rank == 2`. Dimensions are `rowCount = shape[0]` and `columnCount = shape[1]`.
  - `Vector<T>` wraps a `Tensor<T>` where `rank == 1`. Dimension is `length = shape[0]`.
  - `TensorLinearViewExtension` (`asMatrixView()`, `asVectorView()`) and `Float64TensorLinearViewExtension` in `lib/src/linear/tensor_view.dart` construct zero-copy rank-validated `Matrix<T>`/`Vector<T>` (and `Float64Matrix`/`Float64Vector`) views directly over strided tensors without copying.
  - Operations like `matrix.transposed`, `matrix.conjugateTranspose`, `matrix.row(i)`, `matrix.column(j)`, and `matrix.diagonal()` return views or conjugated adjoints backed by the underlying tensor elements (`Float64Matrix.conjugateTranspose` redeclares to `transposed`). Matrices expose `isEmpty`, `isNotEmpty`, `isSquare`, `isSymmetric`, `isHermitian`, `isDiagonal`, `isLowerTriangular`, and `isUpperTriangular`; vectors expose `isEmpty` and `isNotEmpty`.
  - **Trace & Diagonal Extraction**:
    - `matrix.diagonal()` returns a zero-copy 1D view of the main diagonal; `Matrix.identity` and `Matrix.diagonal` initialize diagonals in `O(N)` writes without per-element closures.
    - `matrix.trace` sums main diagonal elements `A_ii` for square matrices, returning `T` via `type.field.add` and throwing `ArgumentError` if non-square (`M != N`). The property is unified strictly on `Matrix<T>`, eliminating shadowing from `MatrixNormExtension`.
    - `matrix.conjugateTranspose` computes the Hermitian adjoint `A^* = conj(A)^T` mapping elements through `type.field.conjugate`.
  - **Direct Fast-Path Indexing**:
    - `Tensor.get2D(r, c)`, `Tensor.set2D(r, c, v)`, `Tensor.get1D(idx)`, and `Tensor.set1D(idx, v)` provide `@pragma('vm:prefer-inline')` unchecked scalar access without heap `List<int>` coordinate allocations.
    - `Matrix<T>` provides `getUnchecked(row, col)` and `setUnchecked(row, col, value)` for performance-critical inner loops (factorizations, transformations), alongside 2D indexing `matrix[r][c]`, bounds-checked `get(row, col)`, `set(row, col, value)`, and row assignment `operator []=(int, Vector<T>)`.
    - `Vector<T>` provides `getUnchecked(index)` and `setUnchecked(index, value)` alongside bounds-checked `operator [](index)` and `operator []=(index, value)`.
    - Direct linear buffer initialization in `Matrix.generate` and `Vector.generate` avoids coordinate list allocations.

### 3.2 The `LinearOperator<T>` Contract

- **Reasoning**: Iterative solvers (Conjugate Gradient, GMRES) only require matrix-vector products (`y = A x` and `y = Aᵀ x`), not direct entry access.
- **Implementation & Constraints**:
  - Defined in `lib/src/linear/operator.dart`:

    ```dart
    abstract interface class LinearOperator<T> {
      int get rowCount;
      int get columnCount;
      DataType<T> get type;
      Vector<T> apply(Vector<T> x);
      Vector<T> applyTranspose(Vector<T> x);
      Vector<T> applyConjugateTranspose(Vector<T> x);
      Matrix<T> matrixMultiply(Matrix<T> other);
    }
    ```

  - Implemented by `Matrix<T>`, `CsrMatrix<T>`, `CscMatrix<T>`, and `CooMatrix<T>`.

### 3.3 Canonical Sparse Storage, Algebra & Direct Solvers

- **Reasoning**: Large-scale scientific and graph problems contain `>99%` zero entries. Dense storage wastes memory and induces `O(N²)` operation costs.
- **Implementation & Constraints**:
  - **Compressed Sparse Row (`CsrMatrix`)**:
    - Stores non-zero elements in `values`, corresponding column indices in `columnIndices`, and row start pointers in `rowPointers` of size `M + 1`.
    - Optimal for row slicing, `O(log k)` binary-search element lookup (`get`), matrix-vector multiplication `y = A * x` (with unboxed `Float64List` fast paths), Gustavson row-wise sparse-sparse matrix multiplication (`CsrMatrix * CsrMatrix` with sorted unique column indices and explicit-zero filtering), unboxed `Float64List` forward/backward triangular solves (`solveLowerTriangular`, `solveUpperTriangular`, accelerating `IC(0)`/`ILU(0)` preconditioners), `O(nonZeroCount + m + n)` `transposed`, `conjugateTranspose`, and `toCsc()` conversion.
  - **Compressed Sparse Column (`CscMatrix`)**:
    - Stores column start pointers in `columnPointers` of size `N + 1`.
    - Optimal for column slicing, `O(log k)` binary-search element lookup (`get`), native column-wise Gustavson `CscMatrix * CscMatrix` (`operator *`, `matrixMultiply`), transposed products `y = A^T * x`, forward/backward triangular solves (`solveLowerTriangular`, `solveUpperTriangular`), symmetric row/column permutations (`permute`), and `O(nonZeroCount + m + n)` `transposed`, `conjugateTranspose`, and `toCsr()` conversion.
  - **Coordinate List (`CooMatrix`)**:
    - Flat triplets `(row, col, value)` with `transposed`, `conjugateTranspose`, and `operator *`. Ideal for dynamic assembly and incremental sparse matrix construction before converting to CSR/CSC via `toCsr()` or `toCsc()`.
  - **Shared Sparse Utilities & Fill-Reducing Orderings**:
    - `lib/src/linear/sparse/sparse_utils.dart` centralizes vector-dimension checks (`checkSparseVectorLength`) and column-by-column multiple-RHS dispatch (`solveMultipleRhs`) shared by `CooMatrix`, `CscMatrix`, `CsrMatrix`, `SparseCholeskyDecomposition`, and `SparseLuDecomposition`.
    - `SparseOrdering` (`natural`, `rcm`, `amd` via `rcmOrder` and `amdOrder` in `lib/src/linear/sparse/ordering.dart`) reduces bandwidth (Reverse Cuthill-McKee on symmetrized adjacency graphs) or symbolic fill-in (Approximate Minimum Degree via quotient-graph degree updates).
    - `SparseCholeskyDecomposition` (`lib/src/linear/sparse/sparse_cholesky.dart`): Up-looking sparse `L * D * L^T` / `P * A * P^T = L * L^T` Cholesky factorization with elimination tree and topological reach symbolic analysis on `CscMatrix`/`CsrMatrix`, supporting square single/multi-RHS `solveVector` and `solve`.
    - `SparseLuDecomposition` (`lib/src/linear/sparse/sparse_lu.dart`): Gilbert-Peierls left-looking sparse `P_r * A * P_c = L * U` factorization with DFS reachability, partial row pivoting with threshold, and optional column fill-reducing ordering (`SparseOrdering.amd`/`rcm`).

### 3.4 Tridiagonal, Preconditioner & Matrix-Free Krylov Solvers

- **Reasoning**: Solving `A x = b` for large sparse or structured banded systems (`N > 100,000`) via dense LU factorization is computationally infeasible (`O(N³)` time, `O(N²)` space), while unpreconditioned Krylov methods stagnate on ill-conditioned grids.
- **Implementation & Constraints**:
  - `solveTridiagonal`: Solves tridiagonal systems `A x = d` in `O(N)` time and `O(1)` auxiliary space beyond a single modified superdiagonal array using the Thomas algorithm. Contains contiguous buffer fast paths and handles singular zero-pivot validation.
  - **Preconditioners (`lib/src/linear/solvers/preconditioner.dart`)**:
    - `Preconditioner<T>` interface (`apply(Vector<T> x)`): right/split preconditioner `M^-1` usable with `solveIterative`.
    - Implementations: `JacobiPreconditioner<T>` (diagonal reciprocal for `Matrix`, `CsrMatrix`, `CscMatrix`, `CooMatrix`, and custom `LinearOperator`), `SsorPreconditioner` (Symmetric Successive Over-Relaxation), `IncompleteLuPreconditioner` (`ILU(0)` via `CsrMatrix.solveLowerTriangular`/`solveUpperTriangular`), and `IncompleteCholeskyPreconditioner` (`IC(0)` preserving exact sparsity pattern for SPD systems).
  - **Iterative Krylov Solvers (`solveIterative` with `IterativeMethod`)**:
    - `conjugateGradient`: Preconditioned Conjugate Gradient (PCG) for symmetric positive-definite systems (`M^-1` optional).
    - `gmres`: Right-preconditioned restarted `GMRES(m)` with Arnoldi modified Gram-Schmidt orthogonalization for general square systems.
    - `biCgStab`: Preconditioned Bi-Conjugate Gradient Stabilized solver for nonsymmetric square systems without transpose products.
    - `minres`: Preconditioned Minimal Residual Lanczos solver with Givens QR updates for symmetric indefinite square systems (enforces SPD preconditioner).
    - `lsqr`: Matrix-free Golub-Kahan bidiagonalization least-squares solver for rectangular `min ||A * x - b||_2^2 + lambda^2 ||x||_2^2` with `damping` parameter `lambda` and right preconditioning.
  - **Matrix-Free Sparse Eigensolver & Truncated SVD (`lib/src/linear/solvers/sparse_eigen.dart`)**:
    - `sparseEigen(operator, {count, target, symmetric, ...})`: Computes `count` extreme eigenvalues and eigenvectors (`EigenTarget.largestMagnitude`, `smallestMagnitude`, `largestReal`, `smallestReal`) over any `LinearOperator<double>` via thick-restart Lanczos (symmetric) or Implicitly Restarted Arnoldi (nonsymmetric), returning `SparseEigenResult`.
    - `truncatedSvd(operator, {count, ...})`: Computes `count` largest singular triplets of any rectangular `LinearOperator<double>` via Baglama-Reichel thick-restart Golub-Kahan-Lanczos bidiagonalization (IRLBA), returning `TruncatedSvdResult`.
  - Iterative solvers consume any `LinearOperator<T>`, executing without forming or modifying matrix entries.

### 3.5 Dense Matrix Decompositions & Matrix Functions (Modular Extensions)

- **Reasoning**: Direct matrix factorizations provide exact solutions, determinants, inverses, kernels, condition numbers, and transcendental matrix maps (`expm`, `sqrtm`, `logm`) for dense linear systems. Defining decompositions via modular typed extensions at the top of each algorithm file guarantees compile-time type safety while eliminating unsafe runtime downcasts and keeping `matrix.dart` decoupled from specific decomposition algorithms.
- **Implementation & Constraints**:
  - **Modular Type-Safe Extensions**: Factorization and matrix-function entry points are declared at the top of their dedicated files in `lib/src/linear/decomposition/` and exported via `package:data/linear.dart`:
    - `CholeskyMatrixExtension<T>` in `cholesky.dart` (`.cholesky`)
    - `LuMatrixExtension<T>` in `lu.dart` (`.lu`, `.determinant`, `.inverse`; `Matrix.inverse` delegates directly to `solve(identity)` for LAPACK `dgesv` acceleration)
    - `QrMatrixExtension<T>` in `qr.dart` (`.qr`)
    - `SvdMatrixExtension<T extends num>` in `svd.dart` (`.svd({computeVectors, fullMatrices})`, `.pseudoinverse({tolerance})`)
    - `EigenvalueMatrixExtension<T extends num>` and `ComplexEigenvalueMatrixExtension` in `eigenvalue.dart` (`.eigenvalue`)
    - `SchurMatrixExtension<T extends num>` in `schur.dart` (`.schur`)
    - `GeneralizedEigenvalueMatrixExtension<T extends num>` in `generalized_eigenvalue.dart` (`.generalizedEigenvalue(b)`)
    - `MatrixNormExtension<T extends num>` in `norm.dart` (`normFrobenius`, `norm1`, `norm2`, `normInfinity`, `conditionNumber`, `rank`, `nullSpace`)
    - `MatrixFunctionsExtension<T extends num>` in `matrix_functions.dart` (`expm`, `sqrtm`, `logm`)
  - **Generic Decomposition Classes**: `LuDecomposition<T>`, `QrDecomposition<T>`, and `CholeskyDecomposition<T>` execute specialized `Float64List`/`Float32List` fast-paths backed by LAPACK and BLAS (`dtrsm`/`strsm` triangular solves) and generic algebraic field operations via `type.field` for general scalar fields (including `Complex`).
  - **LU Decomposition (`LuDecomposition<T>`)**: Doolittle algorithm / LAPACK `dgetrf` & `sgetrf` with partial row pivoting (`P * A = L * U`) based on modulus norm (`field.norm`). Provides determinant computation, `inverse` (`dgetri`), and `dtrsm`/`strsm` triangular solves for real and complex fields.
  - **QR Decomposition (`QrDecomposition<T>`)**: Complex Householder reflector transformations / LAPACK `dgeqrf` & `dorgqr` yielding unitary/orthogonal `Q` (`Q^* * Q = I`) and upper-triangular `R`. Uses phase factor `mu = x_k / |x_k|` to guarantee numerical stability and provides full-rank least-squares solves (`dtrsm` on `float64`) via canonical `solve(Matrix<T> b)` and `solveVector(Vector<T> b)`.
  - **Cholesky Factorization (`CholeskyDecomposition<T>`)**: `A = L * L^*` via LAPACK `dpotrf`/`spotrf` for symmetric/Hermitian positive-definite matrices, executing in roughly one-third `N^3` operations (twice as fast as LU). Enforces strictly positive real diagonal entries `L_ii > 0`, verifies Hermitian symmetry `A_kj = conj(A_jk)`, and provides `inverse` and `solve`/`solveVector` (`dtrsm`/`strsm` on `float64`/`float32`).
  - **Singular Value Decomposition (`SingularValueDecomposition`)**: Golub-Reinsch / LAPACK divide-and-conquer `dgesdd` (falling back to `dgesvd`) computing full (`fullMatrices: true`) or economy/thin (`fullMatrices: false`, `jobu`/`jobvt: 'S'`) `A = U * Sigma * V^T` (returning defensive copies from `u`, `vt`, `v` and identity factors on `m == 0` or `n == 0`). Provides economy-SVD `pseudoinverse`, `rank`, `conditionNumber`, `norm2`, `solve`/`solveVector`, and orthonormal `nullSpace({double? tolerance})` extracted from trailing rows of full `V^T`.
  - **Eigenvalue Decomposition (`EigenvalueDecomposition`, `ComplexEigenvalueDecomposition`)**: Real symmetric inputs route through divide-and-conquer `dsyevd` (falling back to `dsyev`, avoiding dense Hessenberg scratch allocations); real general inputs route through `dgeev` (or Hessenberg + Francis double-shift QR fallback); complex matrices (`Matrix<Complex>.eigenvalue`) route through `Lapack.zgeev`. Exposes `isSymmetric`/`isHermitian`, defensive `v`, `d`, and real/imaginary/complex eigenvalues.
  - **Real Schur Decomposition (`SchurDecomposition`)**: Computes orthogonal `Q` and quasi-upper-triangular `T` (`A = Q * T * Q^T`, with `1x1` real eigenvalues and `2x2` standardized `dlanv2` complex-conjugate diagonal blocks) via Householder Hessenberg reduction and implicit Francis double-shift QR.
  - **Generalized Eigenvalue Decomposition (`GeneralizedEigenvalueDecomposition`)**: Solves the generalized pencil `A x = λ B x` (`alpha / beta`, handling singular `B` with infinite generalized eigenvalues) using Cholesky congruence reduction for symmetric positive-definite pencils and Moler-Stewart QZ factorization (`A = Q S Z^T`, `B = Q T Z^T`) with generalized Schur back-substitution for general pencils.
  - **Matrix Norms (`MatrixNormExtension`)**: Computes `normFrobenius` (`Blas.dnrm2`/`snrm2` on contiguous float buffers with `ScaledNormAccumulator` fallback), `norm1`, `normInfinity`, and delegates `norm2`, `conditionNumber`, `rank`, and `nullSpace` to `SingularValueDecomposition`.
  - **Transcendental Matrix Functions (`MatrixFunctionsExtension`)**:
    - `expm()`: Higham scaling-and-squaring with Padé approximants of degrees `3, 5, 7, 9, 13` using flat `Float64List` accumulation routed through `Blas.dgemm` and `Lapack.dgesv`.
    - `sqrtm()`: Spectral eigendecomposition (`V * diag(sqrt(lambda)) * V^T`) for symmetric PSD matrices, and log-determinant product-scaled Denman-Beavers iteration for general invertible real matrices.
    - `logm()`: Spectral eigendecomposition for SPD matrices and inverse scaling-and-squaring (`sqrtm` until `||B - I||_1 < 0.25`) with 8-point Gauss-Legendre quadrature on `[0, 1]` for general real matrices without non-positive eigenvalues.

### 3.6 Vector Operations, Cumulative Scans & Geometric Decompositions

- **Reasoning**: Geometric and functional operations on vectors are foundational across numerical analysis, optimization, and signal processing.
- **Implementation & Constraints**:
  - Generalized `L_p` norm: `norm({pNorm = 2.0})` supports `L_1` (Manhattan), `L_2` (Euclidean via BLAS / `ScaledNormAccumulator`), `L_inf` (Chebyshev maximum absolute), and max-abs scaled general `p >= 1`.
  - Cumulative prefix scans:
    - `cumulativeSum({Vector<T>? target})`: Computes prefix sum in `O(N)` single pass using `field.add`. Fast paths iterate contiguous buffers directly; supports in-place accumulation (`target: this`) and safe defensive copying for overlapping slice aliases.
    - `cumulativeProduct({Vector<T>? target})`: Computes prefix product in `O(N)` single pass starting from `field.multiplicativeIdentity` using `field.mul`.
  - Orthogonal decomposition (`VectorProjectionExtension<T extends num>` in `lib/src/linear/projection.dart`):
    - `project(onto)`: Computes `(<u, v> / ||v||_2^2) * v` using max-abs scaling across subnormal and near-overflow magnitudes. Throws `ArgumentError` if lengths mismatch or if `onto` is empty, zero, or contains non-finite elements.
    - `reject(from)`: Computes `u - proj_v(u)` via in-place reusable buffer update with zero extraneous allocations.
  - Utility operations: `normalized()`, dot product `u.dot(v)`, outer product `u.outer(v)`, in-place scaling `scaleInPlace(factor)`, and scaled addition `addScaled(v, factor)`.

---

## 4. Tabular Data & DataFrame Engine (`package:data/dataframe.dart`)

### 4.1 Apache Arrow-Aligned Columnar Architecture

- **Reasoning**: Row-oriented tabular storage wastes memory on heterogeneous object headers and exhibits poor cache locality during analytical queries. Columnar storage groups identical types contiguously in memory, enabling vectorization and high-throughput analytical scans.
- **Implementation & Constraints**:
  - `DataFrame` represents a collection of named `Series<T>` instances of identical length exposed through an unmodifiable `columns` list.
  - Column access (`df['col']`, `df.typedColumn<T>('col')`, `df.containsColumn('col')`) is `O(1)`.
  - Slicing and filtering operate column-by-column across independent series.

### 4.2 Null Tracking via Validity Bitmasks

- **Reasoning**: Storing boxed `null` values inside primitive numeric arrays degrades memory density and prevents unboxed typed storage.
- **Implementation & Constraints**:
  - `ValidityMask` (`lib/src/dataframe/bitmask.dart`) uses 1 bit per row entry packed into `Uint8List` byte buffers, matching the Apache Arrow specification (bit = 1 indicates valid, bit = 0 indicates null), exposing an unmodifiable `bytes` view alongside `and`, `validCount`, `[]`, and structural equality/hashing.
  - Null counts are queried in `O(1)` time via an internal `_nullCount` counter updated incrementally on bit state transitions (`setNull`, `setValid`). Bulk byte constructors compute null counts using 32-bit parallel Hamming weight via `int.bitCount` (`package:more/math.dart`) across word chunks with unused tail bits masked out.
  - Unboxed numeric series maintain contiguous `TypedData` lists (`Float64List`, `Int32List`) alongside a `ValidityMask`, ensuring data arrays remain primitive and unboxed.

### 4.3 Columnar Series Hierarchy & Zero-Allocation Operations

- **Reasoning**: Different data types require specialized memory structures. Numeric columns should achieve Arrow-grade performance without boxing primitives or thrashing garbage collection during query operations.
- **Implementation & Constraints**:
  - `Series<T>` (`lib/src/dataframe/series.dart`) provides default `null`-returning stubs for non-numeric aggregations (`sum`, `mean`, `standardDeviation`, `variance`, `median`, `quantile`) so non-numeric series inherit them without boilerplate while numeric series override them.
  - `TypedSeries<T>`: Backed by `TypedData` lists for high-performance numeric data.
    - Zero-allocation `filter` & `permute`: Precomputes matching row indices once across `DataFrame.filter`/`filterBy`, delegates to column `permute`, and uses null-free typed `Float64List`/`Int64List`/`Int32List` fast paths that copy unboxed elements directly without boxing primitives.
    - Zero-allocation `slice`: Slices underlying typed array directly via `data.sublist(start, end)` and slices validity mask via `ValidityMask.slice(start, end)`.
    - Zero-overhead scalar access: `getNonNull(int index)` retrieves non-null values (throwing `StateError` on missing entries) without requiring `!` assertions from callers; `getUnchecked(int index)` provides inline raw array access when `hasNulls == false`.
    - Shared overflow-safe reductions and `O(N)` expected-time selection (`lib/src/dataframe/numeric_stats.dart`) compute `mean`, `variance`, `standardDeviation`, `median`, `quantile`, `GroupBy` statistics, and `DataFrame.describe()` without intermediate full sorting or finite-input overflow.
  - `StringSeries`: Backed by Arrow-compatible UTF-8 byte and offset buffers for textual data (with direct `Uint8List.setRange` copying in `filter`/`permute` and UTF-8 byte-order comparisons for `sort`, `min`, and `max`).
  - `BoolSeries`: Boolean series backed by a `List<bool>` data buffer with an optional `ValidityMask` for null tracking.
  - `DateTimeSeries` & `DurationSeries` (`lib/src/dataframe/temporal_series.dart`): Columnar temporal storage backed by 64-bit integer microsecond buffers (`DataType.int64.emptyList` for Dart VM/Wasm/JS portability) and UTC normalization, paired with `DateTimeSeriesExtension` (`year`, `month`, `day`, `hour`, `minute`, `second`, `weekday`, comparisons, `+`/`-` with `Duration`) and `DurationSeriesExtension` (`inMicroseconds`, `inMilliseconds`, `inSeconds`, comparisons, arithmetic, `totalDuration`).
  - `CategoricalSeries` (`lib/src/dataframe/categorical_series.dart`): Dictionary-encoded string series backed by `Uint32List` index codes, an unmodifiable `categories` vocabulary, an optional `ValidityMask`, and an `ordered` flag controlling category ordering semantics.
  - `StructSeries` (`lib/src/dataframe/struct_series.dart`): Columnar composite record series backed by named child `Series` of equal length alongside an independent row-level `ValidityMask` (matching Apache Arrow `Struct` layout), supporting `StructSeries.fromRecords`, `StructSeries.fromDataFrame`, nested structs, zero-copy `unnest()`, and full Arrow IPC round-trip.
  - `ObjectSeries`: General object reference series for complex domain models and nested collections (such as `List` columns).
  - Vectorized operations & filtering (`lib/src/dataframe/series_operations.dart`, `lib/src/dataframe/window.dart`):
    - Eager element-wise `NumericSeriesExtension` (`+`, `-`, `*`, `/`, `<`, `<=`, `>`, `>=`, `equalTo`, `notEqualTo`, `shift`, `diff`, `cumulativeSum`, `cumulativeProduct`, `rank`), `BoolSeriesExtension` with Kleene 3-valued `&`, `|`, `~` logic, and `StringSeriesExtension` (`toLowerCase`, `toUpperCase`, `trim`, `contains`, `startsWith`, `endsWith`, `equalTo`, `notEqualTo`).
    - Canonical `DataFrame.filter(BoolSeries)` (treating `null` entries as `false`), multi-column `DataFrame.withColumns`, list-column `DataFrame.explode`, and window aggregations (`RollingSeries` with `O(N)` sliding sum/mean, `O(N)` monotonic-deque `min`/`max`, and Welford `variance`/`standardDeviation`; `ExpandingSeries` cumulative windowing).

### 4.4 Relational Hash Joins & GroupBy Aggregations

- **Reasoning**: Fast relational transformations require collision-free, type-safe composite keys and optimized indexing structures without string allocation overhead.
- **Implementation & Constraints**:
  - Safe composite keys (`lib/src/dataframe/tuple_key.dart`):
    - `RowKeyExtractor` performs specialized zero-allocation record-based key extraction for 1 column (direct scalar `key`), 2 columns (record `(a, b)`), and 3 columns (record `(a, b, c)`).
    - Falls back to `TupleKey` with cached hash code and `DeepCollectionEquality` for 4 or more key columns.
    - Prevents delimiter injection attacks and eliminates null-string collisions (`null` vs `'null'`) and numeric type erasure (`1` vs `'1'`).
  - Join engine (`lib/src/dataframe/join.dart`):
    - Supports hash join (`JoinMethod.hash`) and zero-copy pre-sorted sort-merge join (`JoinMethod.sortMerge`) across `inner`, `left`, `right`, and `outer` joins. Null and `NaN` keys never match in joins.
    - Supports ordered nearest-key time-series joins via `DataFrame.asofJoin` (`AsofDirection.backward`, `forward`, `nearest`) with optional exact `by` grouping, numeric or `Duration` `tolerance`, and `allowExactMatches` control.
  - `GroupBy` engine (`lib/src/dataframe/groupby.dart`):
    - Partitions row indices into buckets based on composite key objects (`Map<Object?, List<int>>`).
    - Aggregates groups across columns with `Aggregation.count`, `Aggregation.sum`, `Aggregation.mean`, `Aggregation.min`, `Aggregation.max`, `Aggregation.standardDeviation`, `Aggregation.variance`, `Aggregation.median`, `Aggregation.first`, and `Aggregation.last`, plus shorthand methods `mean()`, `sum()`, `min()`, `max()`, `standardDeviation()`, `variance()`, `median()`, and `count()`.
    - Overflow-safe single-pass Welford accumulators (with two-pass scaled fallback on huge finite inputs) for sample variance (`Aggregation.variance`, with Bessel's correction `n - 1`, returning `null` when `n < 2`) and sample standard deviation (`Aggregation.standardDeviation`).
    - In-place Dutch National Flag 3-way Quickselect for median (`Aggregation.median`) operating on a reused group scratch buffer without temporary heap allocations.

### 4.5 Tabular Parsing (PetitParser), CSV/TSV Serialization & Container Conversions

- **Reasoning**: Seamless, robust data ingestion and transfer into computational models with customizable delimiter, quoting, and escaping rules.
- **Implementation & Constraints**:
  - `TabularDefinition` (`lib/src/dataframe/csv/parser.dart`): Customizable PEG grammar definition powered by `package:petitparser`. Private to `lib/src/dataframe/csv/`.
    - Typed combinators: Uses `[...].toChoiceParser()`, `.skip(before: quote.not())`, and `plusString()` for zero-allocation field character repetitions.
    - Full linter compliance: Grammar passes PetitParser's `linter(parser)` with zero structural defects, verifying absence of left-recursion, unbounded loops, or unreachable rules.
    - Preconfigured definitions for `TabularDefinition.csv()` (RFC 4180 with `""` quote escaping) and `TabularDefinition.tsv()` (tab delimiters supporting both RFC 4180 quotes and Unix backslash escapes `\t`, `\n`, `\r`, `\\`), with support for arbitrary user-defined delimiters and delimiters passed dynamically.
  - `CsvReader` (`lib/src/dataframe/csv/csv_reader.dart`) & `DataFrame.fromTsv`:
    - Parses tabular records and lines via `TabularDefinition`, handling LF and CRLF newlines, multiline fields, and optional trailing line breaks without discarding valid empty rows or 1-column null data.
    - Automated columnar type inference (`int32` / `int64` -> `double` -> `bool` -> `String`) and null detection (`''`, `'null'`, `'NA'`).
    - Dedicated `CsvReader.parseTsv` and `DataFrame.fromTsv` helpers configured with `TabularDefinition.tsv()`.
  - `CsvWriter` (`lib/src/dataframe/csv/csv_writer.dart`):
    - Serializes DataFrames to delimited text.
    - Proper delimiter-aware escaping: quotes and doubles quotes for fields containing the active `separator` (regardless of whether `,`, `\t`, `;`, `|`, etc.), `"` quotes, `\n`, or `\r`.
  - Container conversions (`df.toMatrix()` and `df.toTensor()`):
    - Bulk column copy fast-path: For non-null `TypedSeries<double>` columns, single columns are copied via `Float64List.setRange`, while multi-column selections use sequential flat buffer indexing without heap `List<int>` coordinate allocations.
    - Fallback paths preserve compatibility for mixed integer types, nullable columns, and general series.

### 4.6 JSON Import & Export Serialization (`lib/src/dataframe/json/`)

- **Reasoning**: Web APIs, cloud data pipelines, and microservices exchange tabular data in standard JSON orientations. High-performance JSON interchange requires robust support for both array-of-objects, split columnar payloads, nested column-map orientations, and pure matrix values with clean null handling and type inference.
- **Implementation & Constraints**:
  - `JsonOrient` enumeration:
    - `records`: List of row objects `[{"col1": v1, "col2": v2}, ...]`.
    - `split`: Payload object `{"columns": ["col1", "col2"], "data": [[v1, v2], ...]}` separating schema from matrix data.
    - `columns`: Map of column arrays `{"col1": [v1, v2], ...}` or row-indexed maps `{"col1": {"0": v1, "1": v2}}` (supporting non-sequential indices and string index labels).
    - `array`: 2D array of rows `[[v1, v2], ...]`, defaulting column names to `col_0`, `col_1`, ... or custom names defined via `columnTypes`.
  - Auto-detection:
    - Automatically determines orientation when `orient` is omitted: root `List` of `Map` -> `records`, root `List` of `List` -> `array`, root `Map` with `'columns'` and 2D `'data'` -> `split`, other root `Map` -> `columns`.
  - Type-safe deserialization:
    - Automatic type inference (`Series.fromList`) with optional explicit `columnTypes: Map<String, DataType<dynamic>>` parameter. Non-null values are automatically coerced using `DataType.cast`.
    - Full null tracking preserved across all orientations with underlying `ValidityMask`.
  - Zero-overhead record extraction: `df.toRecords()` and `DataFrame.fromRecords` provide direct in-memory record conversions without JSON string encoding round-trips.

### 4.7 Apache Arrow IPC & C Data Interface Interoperability

- **Reasoning**: Interoperating zero-copy across analytic frameworks (DuckDB, Polars, PyArrow) and serialized Arrow streaming/file pipelines requires adherence to Arrow specifications and clean Dart typing without unconstrained `dynamic` APIs.
- **Implementation & Constraints**:
  - Apache Arrow C Data Interface: Standardized in-memory exchange via `DataFrame.exportTo({required outSchema, required outArray})`, `DataFrame.importFrom({required schema, required array})`, `Series.exportTo(...)`, and `Series.importFrom(...)`.
    - Pointers are typed as `Object` in cross-platform declarations and checked-cast to `ffi.Pointer<ArrowSchema>` / `ffi.Pointer<ArrowArray>` on Dart VM native platforms.
    - Low-level export/import functions are internal; `DataFrame` and `Series` methods form the single canonical entry point.
    - On Web/Wasm targets, invoking FFI Arrow C Data operations throws `UnsupportedError`.
  - Apache Arrow IPC (`lib/src/dataframe/arrow/arrow_ipc.dart`):
    - Supports both encapsulated IPC Streaming (`ArrowFormat.stream`) and random-access IPC File (`ArrowFormat.file`, `ARROW1` magic headers and FlatBuffer `Footer` + `Block` index) formats with auto-detection on `ArrowIpc.decode`, `DataFrame.toArrowIpc()`, and `DataFrame.fromArrowIpc()`.
    - Pure-Dart LZ4 Frame codec with xxHash32 checksums (`lib/src/dataframe/arrow/lz4.dart`) and RFC 8878 Zstandard codec with XXH64 checksums (`lib/src/dataframe/arrow/zstd.dart`) enabling `ArrowCompression.lz4Frame` and `ArrowCompression.zstd` alongside uncompressed IPC payloads across VM, JS, and Wasm.
    - Full type mapping across Arrow IPC and Arrow C Data (`DataType` numeric primitives including `float16` decode, UTF-8 strings, booleans, `Date32`/`Date64`, `Timestamp` s/ms/µs/ns, `Duration` s/ms/µs/ns, dictionary-encoded `CategoricalSeries` via `DictionaryBatch` / C Data `dictionary`, nested `StructSeries` via `Struct_`, and nested `List` columns).
  - Apache Parquet I/O (`lib/src/dataframe/parquet/parquet_codec.dart`, `thrift_compact.dart`):
    - Pure-Dart Apache Parquet file encoder and decoder (`ParquetCodec.encode`/`decode`, `DataFrame.toParquet`/`fromParquet`) using `PAR1` framing, Apache Thrift Compact Protocol metadata, `DATA_PAGE` (v1), `DATA_PAGE_V2` (read), `DICTIONARY_PAGE`, PLAIN and `RLE_DICTIONARY` encodings, RLE/bit-packing hybrid definition levels, configurable multi-RowGroup batching, and `ParquetCompression.uncompressed` / `ParquetCompression.zstd` page compression across VM, JS, and Wasm.

---

## 5. Hardware Acceleration & FFI Subsystem (`lib/src/acceleration/`)

### 5.1 Architecture & Domain Decomposition

- **Reasoning**: Hardware-tuned linear algebra and numerical signal processing routines must provide high-throughput SIMD and multi-core vendor execution on desktop and server environments while maintaining 100% portable, numerically identical pure Dart fallbacks on platforms without FFI (e.g., Web, Wasm).
- **Sub-Package Layout**: The acceleration subsystem is decomposed into focused mathematical domains, each following a uniform structure (`<domain>.dart` containing the public dispatch interface, `<domain>_dart.dart` for pure Dart fallbacks, and conditional FFI bindings via `<domain>_native.dart` and `<domain>_stub.dart`):
  - `lib/src/acceleration/blas/`: Unified Basic Linear Algebra Subprograms (Levels 1, 2, and 3) in `Blas`.
  - `lib/src/acceleration/lapack/`: Linear system solvers and matrix decompositions in `Lapack`.
  - `lib/src/acceleration/fft/`: In-place 1D and 2D complex Fast Fourier Transforms on interleaved complex `Float64ComplexList` buffers in `Fft`.
  - `lib/src/acceleration/vforce/`: Vectorized transcendental functions, reductions, and 1D convolutions in `Vforce`.
  - `lib/src/acceleration/utils/`: Shared dynamic library resolution and platform symbol probing (`library_loader_ffi.dart`), dispatch helpers (`dispatcher.dart`), and Blue/LAPACK scaled norm accumulation (`norm_accumulator.dart`).
- **Acceleration Coordination**: `AccelerationManager` serves as an `abstract final` coordinator controlling execution `mode` (`AccelerationMode.auto`, `AccelerationMode.accelerated`, `AccelerationMode.dart`) and reporting active hardware acceleration status (`isAccelerated`). Errors use the sealed hierarchy `AccelerationError` (`AccelerationUnavailableError`, `AccelerationFailedError`). Each domain module exposes its own `isAvailable` boolean flag.

### 5.2 Dynamic Library Discovery & Platform Detection

- **Reasoning**: High-performance linear algebra transparently leverages hardware-tuned BLAS, LAPACK, FFTW3, and Apple Accelerate vendor libraries available on the host OS.
- **Implementation & Constraints**:
  - `platformBlasLibraries`, `platformVdspLibraries`, and `platformFftLibraries` in `lib/src/acceleration/utils/library_loader_ffi.dart` dynamically query system libraries using a shared `_openLibraries` loader with platform-accurate POSIX flags (`RTLD_LAZY | RTLD_GLOBAL`: `0x1 | 0x8` on Darwin, `0x1 | 0x100` on Linux/Android):
    - macOS/iOS: Apple Accelerate framework (`Accelerate.framework/Accelerate`), `libBLAS.dylib`, `liblapack.dylib`, `libfftw3.dylib`.
    - Linux/Android: `libopenblas.so.0`, `libopenblas.so`, `liblapacke.so.3`, `liblapacke.so`, `libblas.so.3`, `liblapack.so.3`, `libfftw3.so.3`, `libfftw3.so`.
    - Windows: `openblas.dll`, `libopenblas.dll`, `liblapacke.dll`, `lapack.dll`, `libfftw3-3.dll`, `fftw3.dll`.
  - `hasSymbol(symbol, libraries)` tests symbol export availability across loaded handles via `providesSymbol(symbol)` with fallback probing across both C (`cblas_*`, `LAPACKE_*`) and Fortran (`*_`) symbol conventions on Linux and Windows, and `lookupSymbol(symbol, libraries)` resolves `Pointer<NativeFunction<T>>` handles directly from opened libraries.
  - Because `TypedData.address` is restricted to `@ffi.Native(..., isLeaf: true)` external calls in Dart, POSIX platforms (`!useDynamicLookup`) retain `@ffi.Native` zero-copy `.address` calls via `RTLD_GLOBAL`, whereas Windows (`useDynamicLookup == true`, since `DynamicLibrary.open` does not export DLL symbols globally) routes through cached `lookupSymbol(...).asFunction(isLeaf: true)` closures backed by `Arena` buffer copies (`copyFloat64ToArena`/`copyFloat32ToArena`).
  - CI enforces native backend loading (`Blas.isAvailable`, `Lapack.isAvailable`, `Fft.isAvailable`, plus `Vforce.isAvailable` on macOS) across macOS (`Accelerate.framework`), Linux (OpenBLAS/LAPACKE/FFTW3), and Windows (MSYS2 UCRT64 OpenBLAS/FFTW3) alongside pure-Dart JS and Wasm verification.
  - Platforms without FFI support conditionally compile against stubs (`*_stub.dart`) with zero runtime overhead or code bloat.

### 5.3 Unified BLAS Subsystem (`lib/src/acceleration/blas/`)

- **Reasoning**: Unifies vector-vector, matrix-vector, and matrix-matrix routines under a single, coherent `Blas` interface, replacing fragmented level-specific wrappers.
- **Routines**:
  - Level 1: `ddot`, `sdot` (dot products), `dnrm2`, `snrm2` (Euclidean norms via `ScaledNormAccumulator`), `daxpy`, `saxpy` (`y <- α * x + y`), `dscal`, `sscal` (vector scaling).
  - Level 2: `dgemv`, `sgemv`, `zgemv` (real and complex matrix-vector multiplication), `dsyr2`, `ssyr2` (symmetric rank-2 update with automatic upper/lower triangle mirroring), `dtrmv`, `strmv` (in-place triangular matrix-vector multiplication), `dtrsv`, `strsv` (in-place triangular linear solves).
  - Level 3: `dgemm`, `sgemm`, `zgemm` (real and complex general matrix multiplication), `dsyrk`, `ssyrk` (symmetric rank-`k` update with automatic upper/lower triangle mirroring), `dsymm`, `ssymm` (symmetric matrix multiplication), `dtrmm`, `strmm` (in-place triangular matrix multiplication), `dtrsm`, `strsm` (in-place triangular matrix solves).
- **Pure Dart Fallback (`BlasDart`)**: Provides high-efficiency pure Dart implementations with cache-blocked tiled GEMM (`32 x 32` block tiles fitting within L1 data caches) and `4x` loop unrolling across all four transposition combinations (`cblasNoTrans`, `cblasTrans`, `cblasConjTrans`) and accumulation scalings (`α`, `β`), zero-allocation dependency-ordered in-place triangular multiplies (`dtrmv`, `strmv`, `dtrmm`, `strmm`) and solves (`dtrsv`, `strsv`, `dtrsm`, `strsm`), triangle-strict symmetric indexing in `dsymm`/`ssymm`, and complex interleaved arithmetic in `zgemv`/`zgemm`.

### 5.4 LAPACK Solvers & Factorizations (`lib/src/acceleration/lapack/`)

- **Reasoning**: Production scientific systems rely on LAPACK for numerically stable factorizations and solves across `linear` decompositions and solvers (`LuDecomposition`, `QrDecomposition`, `CholeskyDecomposition`, `SingularValueDecomposition`, `EigenvalueDecomposition`, `ComplexEigenvalueDecomposition`, and `solveDirect`), as well as `tensor` contractions and `numeric` curve fitting.
- **Routines**:
  - `dgesv`, `sgesv`, `zgesv`: Real double, single-precision, and complex double-precision general linear system solvers `A * X = B` with partial pivoting. Multi-RHS matrices (`N x nrhs`) and strided RHS matrices transparently gather to column-major layout for Fortran LAPACK routines (`dgesv_`/`sgesv_`/`zgesv_`) or compacted LAPACKE buffers and scatter back to row-major format, with zero-copy fast paths for contiguous single RHS.
  - `dpotrf`, `spotrf`: Double and single-precision Cholesky factorization of symmetric positive-definite matrices, reading only the referenced triangle and validating finiteness before overwriting.
  - `dgetrf`, `sgetrf`, `dgetri`: LU factorization with partial pivoting (`0`-based `ipiv`) and in-place LU matrix inversion.
  - `dgeqrf`, `dorgqr`: Householder QR factorization and explicit orthonormal `Q` factor generation.
  - `dgels`, `sgels`: Double and single-precision linear least-squares solvers `min ||A * X - B||_2` via QR (overdetermined) and LQ (underdetermined) factorizations using scale-invariant relative rank tolerances (`10 * max(m, n) * eps * maxDiag`).
  - `dsyev`, `ssyev`, `dgeev`, `zgeev`: Real symmetric (`dsyev` backed by native divide-and-conquer `dsyevd` with `dsyev` fallback, `ssyev`), real non-symmetric (`dgeev`), and complex general (`zgeev`) eigenvalue solvers with optional left/right eigenvectors, using equilibrated pure-Dart Householder + QL/Hessenberg QR fallbacks and native LAPACKE/Fortran bindings when available.
  - `dgesvd`, `sgesvd`: Double and single-precision full (`'A'`) and economy/thin (`'S'`) Singular Value Decomposition `A = U * Σ * Vᵀ` without mutating input `A`, using shared argument, negative-offset, and matrix-finiteness validation in `lib/src/acceleration/lapack/lapack_validation.dart` (`SvdLayout`, `validateSvdArgs`, `isMatrixFinite64`, `isMatrixFinite32`), Golub-Reinsch bidiagonalization equilibrated by `max |A|` with `ScaledNormAccumulator` column/row norms in pure Dart, and native divide-and-conquer `dgesdd` (with `dgesvd` fallback) / LAPACKE/Fortran bindings when available.

### 5.5 Fast Fourier Transform Subsystem (`lib/src/acceleration/fft/`)

- **Reasoning**: Frequency-domain analysis requires high-performance, in-place Fourier transforms that eliminate parallel list allocations and unnecessary conversions.
- **Implementation & Constraints**:
  - `Float64ComplexList`: Dedicated interleaved complex typed data list implementing `TypedDataList<Complex>` backed by a single contiguous interleaved `Float64List data` storage array `[re0, im0, re1, im1, ...]`.
  - In-Place Execution: `Fft.fft` and `Fft.fft2` operate directly in-place on `Float64ComplexList` buffers without copying or intermediate allocations, accepting a boolean `inverse` flag (no redundant wrapper functions like `ifft`/`ifft2`).
  - Cross-Platform Native Acceleration (`FftNative`): Binds directly to Apple Accelerate's interleaved double-precision DFT routines (`vDSP_DFT_Interleaved_CreateSetupD`, `vDSP_DFT_Interleaved_ExecuteD`) for supported sizes `f * 2^p` (`f ∈ {1, 3, 5, 15}`) and native vDSP split-complex radix-2 FFT (`vDSP_create_fftsetupD`, `vDSP_fft_zipD`, `vDSP_ctozD`, `vDSP_ztocD`) for large power-of-2 sizes `N > 4096` on macOS/iOS, and directly to FFTW3 (`fftw_plan_dft_1d`, `fftw_plan_dft_2d`, `fftw_execute_dft`) for arbitrary 1D/2D sizes on Linux, Android, and Windows, delegating unsupported lengths to Bluestein's algorithm (`FftDart.bluestein`) and separable row/column passes (`FftDart.fft2Separable`).
  - Pure Dart Fallback (`FftDart`): Cooley-Tukey decimation-in-time radix-2 in-place 1D and separable 2D Fourier transforms using precomputed exact trigonometric twiddle tables without phase drift, Bluestein's chirp-Z algorithm for arbitrary sizes, and 32/64-bit safe `nextPowerOf2`.

### 5.6 Vectorized Functions & Signal Processing (`lib/src/acceleration/vforce/`)

- **Reasoning**: Bulk element-wise math and reductions benefit dramatically from vectorized hardware pipelines.
- **Routines**:
  - Element-wise Transcendental Math: `vsin`, `vcos`, `vexp`, `vlog`, `vsqrt`, `vpow` operating directly across input/output `Float64List` buffers, supporting zero-copy same-address in-place execution while automatically guarding shifted overlapping views via `hasOverlap` and `sameStartAddress`, with `Float64x2` SIMD `vsqrt` in `VforceDart` (and scalar `dart:math` for non-Apple transcendentals), delegated to by `Tensor.sqrt()`, `Tensor.exp()`, and `Tensor.log()` on contiguous `Float64List` buffers.
  - Vector Reductions: `sum`, `mean`, `variance` (sample and population) operating with native Apple vDSP vector reductions (`vDSP_sveD`, `vDSP_meanvD`, `vDSP_vsaddD`, `vDSP_svesqD`) and `Float64x2` SIMD-accelerated pure-Dart reductions (`VforceDart`) with overflow-safe Welford/scaled fallbacks when all-finite sums overflow IEEE-754 bounds, delegated to by `tensor`, `stats`, and `TypedSeries` (`dataframe`).
  - 1D Signal Processing: `convolve` (linear convolution) and `correlate` (cross-correlation) with `Float64x2` SIMD dot-product kernels in `VforceDart` and exact range-based overlap guards.

### 5.7 Zero-Copy Direct Memory Address & Leaf Calls

- **Reasoning**: Passing memory directly between Dart and native code avoids expensive off-heap memory management and copies, while dynamic discovery of system-installed libraries avoids `hook/build.dart` (`hooks` / `code_assets` / `native_toolchain_c`) build dependencies so pure-Dart, Flutter, and Web builds never break in constrained environments.
- **Implementation & Constraints**:
  - Direct Typed Data Addresses: Hardware acceleration routines bind to system-installed libraries dynamically at runtime (`Accelerate.framework` on macOS/iOS, OpenBLAS/LAPACKE/FFTW3 on Linux and Windows) via `@ffi.Native(isLeaf: true)` external declarations on POSIX and cached `DynamicLibrary.lookup` leaf functions (`useDynamicLookup`) on Windows, with zero `hook/build.dart` native-asset build hooks.
  - Zero-Copy Addresses: Standard `Float64List` and `Float32List` buffers pass directly to native routines via `.address` (or `Float64List.sublistView(list, offset).address` for offset slices), with static per-isolate 1-element typed-data scratch buffers avoiding per-call FFI heap allocations in `VforceNative`.
  - Leaf Calls: Native functions are marked `isLeaf: true`, allowing the Dart runtime to pin typed data memory during the call without garbage collector interference.
  - Strict Parameter Contracts: Internal native and fallback methods enforce strictly named, non-null, `required` parameters with zero optionals, guaranteeing unambiguous call signatures.

---

## 6. Numerical Analysis, ODEs & Optimization (`package:data/numeric.dart`)

### 6.1 Nonlinear & Linear Optimization Routines

- **Reasoning**: Finding minima of constrained nonlinear and linear objective functions is ubiquitous in machine learning, engineering design, operations research, and parameter fitting.
- **Implementation & Constraints**:
  - `minimize`: Unified entry point for univariate and multivariate optimization selecting algorithms via `OptimizationMethod` and returning an `OptimizationResult` (with value equality and `hashCode`); shared solver parameter validation (`initialPoint`, `tolerance`, `maxIterations`, `step`, `memorySize`, `boundsLength`) lives in `lib/src/numeric/validation.dart` (`validateSolverParams`) and is reused across optimizers and `solveSystem`:
    - `OptimizationMethod.brent`: Univariate golden-section search combined with parabolic interpolation, achieving superlinear convergence without derivative requirements.
    - `OptimizationMethod.nelderMead`: Multivariate derivative-free simplex method, resilient to non-smooth or noisy objective functions.
    - `OptimizationMethod.bfgs`: Quasi-Newton Broyden-Fletcher-Goldfarb-Shanno method utilizing numerical gradients and Armijo line search with `O(N²)` rank-2 updates to maintain a positive-definite Hessian approximation.
    - `OptimizationMethod.lbfgs`: Limited-memory BFGS storing a rolling history of `m` displacement vectors, enabling multivariate optimization over thousands of parameters with `O(m N)` memory.
    - `OptimizationMethod.differentialEvolution` (`lib/src/numeric/optimization/differential_evolution.dart`): Global stochastic box-bounded optimization using Latin-hypercube initialization, `best/1/bin` mutation with adaptive dithered scaling, binomial crossover, and L-BFGS-B local polishing for multimodal objectives.
  - Constrained optimization handling box bounds (`BoxBound`), general inequality constraints (`g_i(x) <= 0`), and equality constraints (`h_j(x) = 0`):
    - `OptimizationMethod.lbfgs` with `BoxBound` constraints routes directly to native active-set `lbfgsB` (`lib/src/numeric/optimization/lbfgs_b.dart`), utilizing Byrd-Lu-Nocedal-Zhu compact limited-memory matrices, piecewise generalized Cauchy-point search, Sherman-Morrison-Woodbury free-subspace minimization, and projected Armijo line search so boundary solutions are attained directly without asymptotic barrier distortion.
    - Non-L-BFGS box-bounded solvers (`bfgs`, `nelderMead`) utilize coordinate-wise smooth sigmoid variable transformations with chain-rule gradient scaling, strictly preventing out-of-bounds evaluations and domain violations.
    - General inequality and equality constraints are resolved via the Powell-Hestenes-Rockafellar Augmented Lagrangian Method (ALM) with adaptive penalty parameter scaling (`μ`) and multiplier updates (`λ_j <- max(0, λ_j + μ g_j(x))`, `ν_k <- ν_k + μ h_k(x)`), delegating inner box-bounded subproblems natively to `lbfgsB` when `OptimizationMethod.lbfgs` is selected.
    - Accepts objective closures `double Function(Vector<double>)` and constraint functions `List<double Function(Vector<double>)>` (which may be compiled from symbolic expressions via `expr.toVectorFunction()`), supporting both equality (`h(x) = 0`) and inequality (`g(x) <= 0`) constraints with automatic Lagrange multiplier updates.
  - `solveLinearProgram` (`lib/src/numeric/optimization/linear_program.dart`): Two-phase revised simplex linear programming solver with Bland's anti-cycling rule and `LuDecomposition` basis solves (`optimal`, `unbounded`, `infeasible`, `iterationLimit` via `LinearProgramResult`), supporting inequality (`A_ub x <= b_ub`), equality (`A_eq x = b_eq`), and general `BoxBound` constraints (fixed, lower-only, upper-only, two-sided, and free variables).
  - `solveQuadraticProgram` (`lib/src/numeric/optimization/quadratic_program.dart`): Primal active-set convex quadratic programming solver (`min 1/2 x^T H x + c^T x`) initialized via `solveLinearProgram` Phase I feasibility with exact KKT linear-system solves, blocking-constraint step limits, and Lagrange multiplier active-set drops (`QuadraticProgramResult` / `QuadraticProgramStatus`).

### 6.2 Adaptive & Stiff Ordinary Differential Equation (ODE) Solvers

- **Reasoning**: Physical dynamics, chemical kinetics, and orbital mechanics require stable, error-controlled numerical integration across non-stiff and stiff systems, continuous trajectory inspection, and exact boundary/switching detection.
- **Implementation & Constraints**:
  - `solveOde`: Unified ODE solver interface selecting methods via `OdeMethod`:
    - `OdeMethod.rk4`: Classical 4th order Runge-Kutta solver with fixed step size.
    - `OdeMethod.dormandPrince45`: Dormand-Prince 5(4) embedded adaptive Runge-Kutta solver. Computes 4th and 5th order step estimates with First-Same-As-Last (FSAL) efficiency, dynamically adjusting step size `h` to maintain local truncation error within user tolerances (`atol`, `rtol`).
    - `OdeMethod.bdf2`: Two-step Backward Differentiation Formula implicit solver for stiff systems using Newton-Raphson iterations and analytical or finite-difference Jacobians.
    - `OdeMethod.radau5` (`lib/src/numeric/ode/radau5.dart`): 3-stage 5th-order L-stable implicit Radau IIA Runge-Kutta solver with collocation predictor, cached Newton/LU stage solves (`LuDecomposition`), and Hairer-Wanner embedded error estimation for severely stiff systems (Robertson kinetics, Van der Pol).
  - Mass-Matrix & Index-1 DAE Support (`massMatrix` parameter on `solveOde`): Solves `M y' = f(t, y)` via LU transformation for non-singular `M` on explicit methods and native singular-safe mass-matrix formulations in `OdeMethod.radau5` and `OdeMethod.bdf2` for semi-explicit index-1 Differential-Algebraic Equations (`M` singular).
  - Boundary-Value Problem Solver (`solveBvp` / `BvpSolution` in `lib/src/numeric/ode/solve_bvp.dart`): Solves general two-point nonlinear ODE BVPs `y' = f(x, y)`, `bc(y(a), y(b)) = 0` via 4th-order Lobatto IIIA collocation, damped Newton iteration solved with `SparseLuDecomposition`, and residual-driven adaptive mesh refinement with continuous cubic Hermite `at(x)` / `derivativeAt(x)` evaluation.
  - Continuous Dense Output (`denseOutput: true` -> `OdeSolution.at(double t)` and `OdeSolution.hasDenseOutput`) backed by `lib/src/numeric/ode/dense_output.dart`: Shampine 4th-order DP5 continuous quartic polynomial for `dormandPrince45`, cubic collocation Lagrange interpolation for `radau5`, and `C¹` cubic Hermite interpolation for `rk4`/`bdf2`, plus optional `tEval` evaluation grids.
  - Root-Finding Event Detection (`events: List<OdeEvent>` -> `OdeSolution.events` of `OdeEventOccurrence`): Locates zero crossings `condition(t, y) == 0` along accepted solver steps to Brent root tolerance (`direction` filtering `-1`/`0`/`+1`, `terminal` stopping, chronological ordering) via the shared `recordStepEvents` / `detectStepEvents` helpers in `lib/src/numeric/ode/dense_output.dart`.

### 6.3 Numerical Calculus & Multi-Dimensional Quadrature

- **Reasoning**: Optimization, physics, and sensitivity workflows require both finite-difference operators and adaptive univariate/multivariate numerical integration.
- **Implementation & Constraints**:
  - `derivative`: Univariate differentiation supporting central and high-order finite-difference stencils (orders 1–6, up to 8 points) with adaptive step size selection.
  - `gradient`: Computes `∇f(x) ∈ ℝⁿ` for scalar multivariate functions via central differences.
  - `jacobian`: Computes `J ∈ ℝ^(M × N)` for vector-valued multivariate functions `F: ℝⁿ -> ℝᵐ`.
  - `hessian`: Computes symmetric second-order partial derivative matrix `H ∈ ℝ^(N × N)`.
  - `integrate`: Adaptive 1D Gauss-Kronrod 15-point (GK15) and Simpson quadrature with infinite domain substitutions and pole partitioning.
  - `integrate2D` & `integrateN` (`lib/src/numeric/integration/multi_integration.dart`): Iterated 2D quadrature over curved/variable `y` limits (`ay(x)..by(x)`) and adaptive N-D cubature using Genz-Malik (1980) degree-7/degree-5 rules (`2 <= n <= 10`) and degree-5/degree-3 Stroud rules (`n > 10`) prioritized via a subregion max-heap.

### 6.4 Fast Fourier Transform Suite & Signal Processing

- **Reasoning**: Spectral analysis, time-frequency decomposition, and digital filtering require fast Fourier, real-to-complex, cosine, and time-domain difference transforms that scale cleanly across arbitrary signal sizes.
- **Implementation & Constraints**:
  - Complex transforms & convolution in `lib/src/numeric/fft/fft.dart`:
    - `fft`: 1D complex-to-complex in-place transform on `List<Complex> buffer` with optional `inverse: true`. Leverages radix-2 Cooley-Tukey for power-of-2 lengths and Bluestein's Chirp-Z transform algorithm for arbitrary non-power-of-2 lengths in `O(N log N)` time.
    - `fft2`: 2D transforms executing row-column separable passes over 2D complex matrices with optional `inverse: true`.
    - `convolve`: 1D discrete signal convolution supporting `ConvolutionMode.full`, `ConvolutionMode.same`, and `ConvolutionMode.valid`.
    - `correlate`: 1D discrete cross-correlation supporting `ConvolutionMode.valid` (default), `ConvolutionMode.full`, and `ConvolutionMode.same`.
  - Real spectral transforms, windows, STFT & filters in `lib/src/numeric/signal/`:
    - `spectral.dart`: `rfft` / `irfft` (Hermitian half-spectrum packing built over `Fft.fft`), `window` (`WindowType.{rectangular, hann, hamming, blackman, kaiser}` with periodic/symmetric modes and `besselI` from `package:data/special.dart`), `dct` / `idct` (`type: 1..4`, orthonormal & unnormalized `O(n log n)` via `Fft.fft`), `stft` / `istft` overlap-add synthesis, and `welchPsd` (`PowerSpectrum`) Welch averaged periodogram PSD estimation.
    - `filter.dart`: `filterSignal` (causal Direct Form II Transposed FIR/IIR recurrence), `filterZeroPhase` (zero-phase forward-backward IIR/FIR filtering with odd-reflected boundary padding and steady-state initial state solved via `LuDecomposition`), `designButterworth` (bilinear-transformed analog Butterworth IIR returning `FilterCoefficients`), and `designFir` (linear-phase windowed-sinc FIR design) parameterized by `FilterType`.

### 6.5 Stable Interpolation & Curve Fitting

- **Reasoning**: Continuous estimation from discrete empirical samples.
- **Implementation & Constraints**:
  - `CubicSplineInterpolation`: `C²` continuous cubic spline interpolation supporting natural (`S''(x) = 0`) and clamped (`S'(x) = f'`) boundary conditions, with first (`derivative`) and second (`secondDerivative`) evaluation. Formulates spline second derivatives as a tridiagonal linear system solved in `O(N)` time via `solveTridiagonal`.
  - `PchipInterpolation`: Piecewise Cubic Hermite Interpolating Polynomial preserving monotonicity and preventing overshoot between data points, with exact piecewise first derivative evaluation (`derivative`).
  - `BilinearInterpolation` & `BicubicInterpolation`: 2D rectilinear grid interpolation using shared grid validation and cell lookup (`validateGrid2D`, `locateGridCell` in `lib/src/numeric/interpolation/search.dart`), providing four-point convex weighting (`BilinearInterpolation`) or `C¹` 16-coefficient bicubic patches (`A = M F Mᵀ`, `BicubicInterpolation`) with partial derivatives and continuous gradient extraction.
  - `leastSquares`: General linear regression using LAPACK `dgels` for full-rank systems and SVD fallback for rank-deficient systems.
  - `polynomialRegression`: Vandermonde polynomial fitting using QR decomposition with optional Tikhonov / Ridge L2 regularization (`lambda`) suppressing high-frequency Runge oscillations and conditioning rank-deficient systems.
  - `linearRegression` and `multipleLinearRegression`: Standard univariate and multivariate ordinary least-squares regression.
  - `curveFit` and `fitNonlinear`: Damped Gauss-Newton / Levenberg-Marquardt nonlinear least-squares curve fitting with optional parameter box bounds (`lowerBounds`, `upperBounds`), returning `CurveFitResult` (from `curveFit`) with parameter estimates, parameter covariance matrix (`(Jᵀ J)⁻¹ · RSE²`), and standard errors.

### 6.6 Precision in Numerical Solvers

- **Reasoning**: Complex iterative numerical routines (e.g. nonlinear optimizers, ODE integrators, curve fitting, FFT) require consistent precision profiles without invasive algorithm rewrites.
- **Implementation & Constraints**:
  - Routines allocate intermediate vectors and matrices via standard container constructors, using default double precision (`DataType.float` / `DataType.float64`).

### 6.7 Coordinate Grids & Adaptive Curve Sampling (`lib/src/numeric/sampling/sampling.dart`)

- **Reasoning**: Plotting and numerical discretization require both uniform/logarithmic coordinate grids and curvature-adaptive 1D function sampling that splits cleanly across vertical asymptotes, jump discontinuities, and out-of-domain intervals without drawing spurious vertical spikes.
- **Implementation & Constraints**:
  - Uniform and logarithmic grids: `linearSpaced`, `logarithmicSpaced`, and `geometricSpaced`.
  - `sampleCurve(f, a, b, {initialPoints = 65, maxPoints = 2048, tolerance = 1e-3})`: Evaluates `f` on a jittered initial grid, estimates a robust vertical scale, recursively bisects high-curvature and boundary intervals up to `maxPoints`, splits disjoint continuous `CurveSegment`s at vertical asymptotes (`1/x`, `tan(x)`) and step discontinuities (`floor(x)`, `sign(x)`), and computes a robust vertical range (`yMin`, `yMax`) clipped to the 2nd–98th percentile when discontinuities are present.

---

## 7. Statistics & Resampling (`package:data/stats.dart`)

### 7.1 Descriptive Statistics & Dimensionality Reduction

- **Reasoning**: Comprehensive summary profiles of empirical distributions.
- **Implementation & Constraints**:
  - Measures of location and dispersion: `mean`, `geometricMean`, `harmonicMean`, `quantile`, `quantiles`, `median`, `interquartileRange`, `medianAbsoluteDeviation`, scale-normalized sample `skewness`, and excess `kurtosis`.
  - Weighted statistics: `weightedMean`, `weightedVariance` (supporting observation weights and Bessel reliability weight correction with max-weight normalization), and `weightedStandardDeviation`.
  - Moving window aggregations: Simple moving average (`movingAverage`) over rolling windows in `O(N)` amortized time with periodic/spike-triggered exact refresh to prevent drift and `NaN` poisoning, and exponential moving average (`exponentialMovingAverage`) with smoothing parameter `α ∈ (0, 1]`.
  - Association matrices: `covarianceMatrix`, `correlationMatrix` (`pearsonCorrelationMatrix`, `spearmanCorrelationMatrix`, and `kendallCorrelationMatrix` / `kendallCorrelation` `τ_b` in `O(n log n)`).
  - Principal Component Analysis (`pca`): Computes economy/thin SVD (`fullMatrices: numComponents > nSamples`) directly on centered/standardized matrices for small-to-medium sample sizes (`n <= 512`) and symmetric covariance eigendecomposition for tall matrices, enforcing deterministic component sign orientation and returning `PcaResult` with `singularValues`, `explainedVariance`, `explainedVarianceRatio`, and `cumulativeExplainedVarianceRatio`.

### 7.2 Parametric Distributions & Maximum Likelihood Estimation (MLE)

- **Reasoning**: Closed-form probability modeling and parameter inference from data across univariate and multivariate domains.
- **Implementation & Constraints**:
  - 25 univariate distributions (16 continuous, 9 discrete) with `probability`, `logProbability`, `cumulativeProbability`, `survival`, `inverseCumulativeProbability`, `inverseSurvival`, and random sampling (`sample`, `samples`):
    - Continuous: `NormalDistribution`, `StudentDistribution`, `FDistribution`, `BetaDistribution`, `GammaDistribution`, `InverseGammaDistribution`, `ExponentialDistribution`, `ChiSquaredDistribution`, `UniformDistribution`, `CauchyDistribution`, `LaplaceDistribution`, `LogisticDistribution`, `LogNormalDistribution`, `ParetoDistribution`, `WeibullDistribution`, `DegenerateDistribution`.
    - Discrete: `BernoulliDistribution`, `BinomialDistribution` (exact Bernoulli, geometric gap, and Hörmann BTRS sampling), `CategoricalDistribution`, `GeometricDistribution`, `HypergeometricDistribution`, `NegativeBinomialDistribution`, `PoissonDistribution` (exact Knuth and Hörmann PTRD sampling), `RademacherDistribution`, `DiscreteUniformDistribution`.
  - 5 multivariate distributions (`MultivariateDistribution<T extends num>`, providing a default `probability(Vector<T> x)` implementation via `probabilityFromLog(logProbability(x))`):
    - `MultivariateNormalDistribution`: Correlated Gaussian density over `ℝ^k` parameterized by mean `μ ∈ ℝ^k` and covariance matrix `Σ ∈ ℝ^(k × k)`. Defensively copies parameter containers for strict immutability, computes Cholesky factor `Σ = L Lᵀ`, evaluates `ln PDF` via forward triangular solve (`L y = x - μ => (x - μ)ᵀ Σ⁻¹ (x - μ) = ||y||_2²`), fits MLE via `MultivariateNormalDistribution.fit`, and generates correlated random samples `x = μ + L z` with paired standard normal draws.
    - `DirichletDistribution`: Continuous probability distribution over the open `(k - 1)`-simplex parameterized by defensively copied concentration vector `α ∈ ℝ^k` (`α_i > 0`). Evaluates log multivariate beta function via `logGamma`, provides exact covariance matrix, fits MLE via Minka's `O(d)` Newton-Raphson `DirichletDistribution.fit`, and generates samples via normalized Gamma draws (with log-space fallback for small `α`).
    - `MultinomialDistribution`: Discrete distribution over `k` categories across `n` trials parameterized by defensively copied probability vector `p ∈ [0, 1]^k` (`∑ p_i = 1`). Evaluates log PMF via `logFactorial`, provides exact covariance matrix, and draws samples in `O(k)` via sequential conditional `BinomialDistribution` sampling.
    - `MultivariateStudentDistribution`: Heavy-tailed elliptical distribution over `ℝ^k` parameterized by location `μ ∈ ℝ^k`, positive-definite shape `Σ ∈ ℝ^(k × k)`, and degrees of freedom `ν > 0` (`MultivariateStudentDistribution.standard(d, ν)`), sampling via scaled Chi-squared normal mixtures.
    - `WishartDistribution`: Matrix-variate conjugate prior over `p × p` symmetric positive-definite matrices (`Matrix<double>`) parameterized by SPD scale `V` and degrees of freedom `ν > p - 1`, using Bartlett's Cholesky decomposition for exact `O(p³)` sampling and multivariate gamma `logProbability`.
  - Shared distribution utilities (`lib/src/stats/distributions/utils.dart`, kept package-internal) centralize Marsaglia polar normal sampling (`nextStandardNormalPair`, `nextStandardNormal`, `fillStandardNormal`), location-scale validation (`validateLocationScale`), MLE sample validation and summarization (`extractValidatedSamples`, `summarizeIntSamples` enforcing JS 53-bit safe integer bounds, `welfordSampleStats`, `sortedMedian`), `probabilityFromLog`, and Cholesky `mahalanobisSquared`.
  - All 25 univariate distributions plus `MultivariateNormalDistribution` and `DirichletDistribution` support analytical or numerical MLE fitting via `.fit(...)` constructors (`BernoulliDistribution`, `BetaDistribution`, `BinomialDistribution`, `CategoricalDistribution`, `CauchyDistribution`, `ChiSquaredDistribution`, `DegenerateDistribution`, `DirichletDistribution`, `ExponentialDistribution`, `FDistribution`, `GammaDistribution`, `GeometricDistribution`, `HypergeometricDistribution`, `InverseGammaDistribution`, `LaplaceDistribution`, `LogisticDistribution`, `LogNormalDistribution`, `MultivariateNormalDistribution`, `NegativeBinomialDistribution`, `NormalDistribution`, `ParetoDistribution`, `PoissonDistribution`, `RademacherDistribution`, `StudentDistribution`, `UniformDistribution`, `DiscreteUniformDistribution`, `WeibullDistribution`).

### 7.3 Hypothesis Testing & Multiple-Testing Suite

- **Reasoning**: Rigorous statistical inference for experimental hypothesis testing, goodness-of-fit validation, non-parametric paired testing, and family-wise / false-discovery-rate p-value multiplicity adjustment.
- **Implementation & Constraints**:
  - `oneSampleTTest`: Single-pass Welford Student's t-test comparing sample mean against hypothesized value.
  - `twoSampleTTest`: Two-sample t-test supporting Student's pooled variance and Welch's t-test for unequal variances with overflow-safe Satterthwaite degrees of freedom.
  - `pairedTTest`: Paired-difference t-test supporting hypothesized `difference`.
  - `oneWayAnovaTest`: One-way Analysis of Variance testing equality of two or more group means, reporting both numerator and denominator degrees of freedom.
  - `kruskalWallisTest`: Non-parametric k-sample rank test with tie correction against `χ²(k - 1)`.
  - `chiSquaredTest` and `chiSquaredContingencyTest`: Goodness-of-fit and contingency table test of independence with optional Yates' continuity correction for `2 x 2` tables.
  - `fisherExactTest`: Exact test for independence in `2 x 2` `Matrix<int>` contingency tables based on `HypergeometricDistribution` without large-sample approximations.
  - `shapiroWilkTest`: Normality test based on Royston's AS R94 with translation-invariant symmetric pairing.
  - `mannWhitneyUTest`: Non-parametric test for equality of two independent continuous distributions with exact small-sample permutation DP and tie-corrected normal approximation.
  - `kolmogorovSmirnovTest`: One-sample Kolmogorov-Smirnov test for `ContinuousDistribution` supporting `twoSided`, `greater`, and `less` alternatives with exact small-sample (`n <= 100`) Smirnov / Marsaglia-Tsang-Wang probabilities and asymptotics.
  - `kolmogorovSmirnovTwoSampleTest`: Two-sample Kolmogorov-Smirnov test supporting `twoSided`, `greater`, and `less` alternatives with exact untied lattice-path DP (`n_1 * n_2 <= 10000`) and asymptotic probabilities.
  - `jarqueBeraTest`: Normality test matching scaled central-moment skewness `S` and excess kurtosis `K - 3`, testing `JB = (n / 6) * (S² + (K - 3)² / 4) ~ χ²(2)`.
  - `wilcoxonSignedRankTest`: Non-parametric paired signed-rank test (or one-sample median against 0) with exact subset-sum DP for small untied samples (`n <= 25`) and tie-corrected normal approximation.
  - `adjustPValues` (`MultipleTestingMethod`): Family-wise error rate (`bonferroni`, `holm`) and false-discovery-rate (`benjaminiHochberg`, `benjaminiYekutieli`) adjustments with step-up/step-down monotonicity enforcement and `[0, 1]` clamping.

### 7.4 Non-Parametric & Parametric Bootstrap Resampling

- **Reasoning**: Estimating standard errors and confidence intervals without distribution assumptions.
- **Implementation & Constraints**:
  - `@immutable` `Bootstrap`: Defensively copies input samples, generates `B` non-parametric, custom-sampler (`Bootstrap.parametric`), or distribution-sampled (`Bootstrap.distribution<T>`) resamples.
  - `@immutable` `Jackknife`: Leave-one-out resampling computing unmodifiable `resamples`, `resampleEstimates`, `pseudoValues`, `influenceValues`, bias, standard error, and scale-normalized BCa `acceleration`.
  - Confidence interval algorithms on `Bootstrap`: `normalInterval`, `basicInterval`, `percentileInterval`, and `bcaInterval` (reusing `Jackknife.acceleration` and `NormalDistribution.standard()`).

### 7.5 Applied Regression Modeling (`lib/src/stats/regression/`)

- **Reasoning**: Linear, generalized linear, and penalized regression models built cleanly atop `package:data/linear.dart` decompositions without sacrificing numerical conditioning or out-of-sample hyperparameter tuning.
- **Implementation & Constraints**:
  - `OrdinaryLeastSquares.fit`: Economy/thin SVD OLS estimator (`Rank`-aware pseudoinverse via `SingularValueDecomposition(..., fullMatrices: false)`) providing `coefficients`, `standardErrors`, `tStatistics`, `pValues`, `rSquared`, `adjustedRSquared`, `fStatistic`, `fPValue`, `leverage`, `varianceInflationFactors` (computed via a single `k × k` correlation-matrix `Blas.dsyrk` + Cholesky `Lapack.dpotrf` upper-triangular inverse diagonal, with thin-SVD fallback for collinear predictors), `confidenceIntervals`, and `predict`.
  - `GeneralizedLinearModel.fit` (`GlmFamily`): Iteratively reweighted least squares (IRLS) with step-halving line search using normal-equation `Blas.dsyrk` + `Blas.dgemv` + Cholesky solves (falling back to economy SVD when ill-conditioned) for `GlmFamily.gaussian` (identity link), `GlmFamily.binomial` (logit link), `GlmFamily.poisson` (log link), `GlmFamily.gamma` (log link with Pearson dispersion), and `GlmFamily.negativeBinomial` (NB2 overdispersed count log link with configurable `dispersion`).
  - `RegularizedRegression.fitRidge`, `RegularizedRegression.fitLasso`, and `RegularizedRegression.fitElasticNet`: L2 shrinkage via single economy-SVD spectral filtering (`σ_j / (σ_j² + λ)`) with hoisted `Uᵀ y` projections across the cross-validation alpha grid, and L1/L1+L2 cyclic coordinate descent (`l1Ratio ∈ (0, 1]`) with warm-started regularization paths and deterministic k-fold cross-validation (`alphas`, `crossValidationFolds`, `standardize`).

### 7.6 Kernel Density Estimation & Time-Series Diagnostics

- **Reasoning**: Non-parametric density modeling and stationary autocorrelation diagnostics for residual and time-series validation.
- **Implementation & Constraints**:
  - `KernelDensity.fit` (`KernelType`): One-dimensional KDE supporting `KernelType.gaussian` (log-sum-exp `logDensity` for underflow safety) and `KernelType.epanechnikov`, defaulting to Silverman's robust rule-of-thumb bandwidth (`0.9 * min(σ, IQR / 1.34) * n^(-1/5)`).
  - `autocorrelation`, `partialAutocorrelation`, and `ljungBoxTest`: Sample autocorrelation using biased `n` normalization with automatic `Fft` Wiener-Khinchin acceleration (`n > 256 && maxLag > 32`), partial autocorrelation via Durbin-Levinson recursion, and the portmanteau Ljung-Box `Q` test evaluated against `χ²(h)`.

---

## 8. Polynomial Subsystem (`package:data/polynomial.dart`)

### 8.1 Scope Separation & Encapsulated Representation

- **Reasoning**: Mutable shared coefficient buffers invite aliasing bugs and unexpected state mutation across algebraic pipelines, while exposing internal concrete subclasses locks down storage layout across SemVer boundaries. Keeping storage immutable and encapsulated behind `Polynomial<T>` guarantees referential transparency without defensive copies on every read, and separates typed univariate rings `K[x]`/`K(x)` cleanly from `package:data/symbolic.dart`'s exact multivariate `Expr` trees.
- **Implementation & Constraints**:
  - `Polynomial<T>` is strictly immutable, backed internally by either an unmodifiable contiguous dense list (`DensePolynomial<T>`, degree `0..N`, hidden from `lib/polynomial.dart`) or sorted sparse `(exponent, coefficient)` arrays (`CompressedPolynomial<T>`, hidden from `lib/polynomial.dart`), constructed canonically via `Polynomial.fromCoefficients`, `Polynomial.sparse`, `Polynomial.compressed`, `Polynomial.generate`, `Polynomial.zero`, `Polynomial.fromRoots`, and `Polynomial.interpolate`.
  - All operations return newly allocated, canonicalized `Polynomial<T>` instances with trailing zero coefficients stripped and IEEE-754 negative zeros (`-0.0`) normalized.
  - Binary algebraic operations (`+`, `-`, `*`, `compose`, `divide`, `gcd`) enforce identical coefficient `DataType<T>` instances.

### 8.2 Orthogonal Polynomial Families & Clenshaw Recurrence

- **Reasoning**: Orthogonal polynomials are essential for spectral methods, approximation theory, and numerical quadrature.
- **Implementation & Constraints**:
  - Static factory generators (`Polynomial.chebyshevT`, `Polynomial.chebyshevU`, `Polynomial.legendreP`, `Polynomial.hermiteH`, `Polynomial.hermiteHe`, `Polynomial.laguerreL`) compute recurrence coefficients directly in reusable `Float64List` buffers in `O(n^2)` time without intermediate polynomial allocations or FFT rounding noise (distinct from top-level symbolic `chebyshevT`, `legendreP`, etc. in `package:data/symbolic.dart` which return `Expr`).
  - Single-point `O(n)` recurrence evaluation across all six families is provided via `evaluateOrthogonal(degree, x, family: ..., alpha: ...)` (`lib/src/polynomial/orthogonal.dart`).
  - Linear combinations are evaluated in `O(n)` time and `O(1)` auxiliary space via Clenshaw recurrence (`evaluateOrthogonalSeries`). Generalized Laguerre functions validate finite `alpha`.

### 8.3 Formal Polynomial Arithmetic, Interpolation, Composition & Root Isolation

- **Reasoning**: Exact algebraic manipulation, field-generic interpolation, composition, and numerically conditioned root finding across real and complex polynomials.
- **Implementation & Constraints**:
  - `Polynomial.fromRoots` expands linear root factors in a single in-place `O(n^2)` pass.
  - `Polynomial.interpolate(xs, ys, {type})` computes unique interpolating polynomials over any field `DataType<T>` via in-place Newton divided differences followed by `O(n^2)` Horner monomial expansion.
  - Queries and algebraic utilities include `isZero`, `isConstant`, `monic()`, and binary exponentiation `pow(exponent)`.
  - Formal division with remainder (`divide`, `/`, `%`) tracks per-coefficient cancellation magnitudes for floating-point operands so untouched small terms survive while leading-term residuals and genuine cancellation noise are eliminated cleanly across both dense and `SplayTreeMap`-backed sparse implementations.
  - Euclidean `gcd` validates finite floating-point coefficients and normalizes monic results while preserving sparse representation.
  - Composition: `poly.compose(other)` evaluates `(P ∘ Q)(x) = P(Q(x))` algebraically using Horner's recurrence (dense) or incremental binary exponentiation (sparse).
  - Differentiation (`derivative({int order = 1})`) and anti-differentiation (`integrate()`).
  - Root isolation (`roots`):
    - Rejects non-finite and non-numeric coefficients with `ArgumentError`.
    - Deflates zero roots (`x^k` factors) analytically prior to solving the reduced polynomial.
    - Effective degrees `1` and `2` use overflow-safe component-rescaled real and complex closed-form formulas.
    - Effective degree `>= 3` supports both real and complex coefficients up to degree `1000` by applying geometric power-of-2 root-radius rescaling and Parlett-Reinsch diagonal similarity balancing (`balanceMatrix`) before solving companion matrix eigenvalues via `EigenvalueDecomposition` (`dgeev`) or `ComplexEigenvalueDecomposition` (`zgeev`).

### 8.4 Rational Functions & Padé Approximation (`RationalFunction<T>`)

- **Reasoning**: Many scientific modeling and transfer function problems involve ratios of polynomials `R(x) = P(x) / Q(x)` or Padé rational approximants derived from power series.
- **Implementation & Constraints**:
  - `RationalFunction<T>` in `lib/src/polynomial/rational.dart` encapsulates numerator and denominator polynomials.
  - Automatic and explicit GCD simplification via `simplify()` canonicalizes zero numerators (`0 / 1`), divides out `gcd(P, Q)`, and normalizes invertible denominators to monic form using direct scalar division while preserving sparse representations.
  - `RationalFunction.pade(taylorCoefficients, numeratorDegree, denominatorDegree)` solves the Toeplitz Padé denominator equations via SVD (`SingularValueDecomposition`), automatically checking consistency and reducing over-specified denominator degrees to eliminate spurious Froissart doublets.
  - Properties and arithmetic include `isZero`, `isPolynomial`, `reciprocal()`, `pow(exponent)`, `+`, `-`, `*`, `/`, and unary negation `-`.
  - Evaluation (`evaluate`, `evaluateDouble`, `evaluateComplex`) handles pole zero-division with `UnsupportedError`.
  - Formal derivative (`derivative({int order = 1})`) computed iteratively using the quotient rule `(P' Q - P Q') / Q^2`.

### 8.5 Chebyshev Spectral Approximation (`ChebyshevSeries`)

- **Reasoning**: Approximating smooth functions on compact intervals `[a, b]` using Chebyshev polynomials avoids Runge instability and ill-conditioned high-degree monomial expansions.
- **Implementation & Constraints**:
  - `ChebyshevSeries` (`lib/src/polynomial/chebyshev_series.dart`) represents `∑ c_k T_k(u)` over finite `[a, b]` under affine coordinate transform `u = (2x - (a + b)) / (b - a)` using only `acceleration`, `linear`, and `type` dependencies.
  - `ChebyshevSeries.fromFunction` computes degree-`n` Chebyshev-Lobatto interpolants in `O(n log n)` time using even-extended `2n`-point Type-I DCT via `Fft.fft`.
  - Supports `O(n)` Clenshaw evaluation (`evaluate`), domain-checked addition/subtraction/scaling, linearization (`n < 64`) or `O(n log n)` real-packed 2-FFT even-extended convolution multiplication (`*`), zero-copy `Float64List.asUnmodifiableView()` coefficient views, `O(n)` spectral `derivative({int order = 1})` and `integrate([double constant = 0.0])` (anchored at `x = a`), power-basis conversion (`toPolynomial()`), and `realRoots({double tolerance = 1e-12})` via Parlett-Reinsch balanced colleague matrices with guarded Newton refinement.

---

## 9. Symbolic Computation Engine (`package:data/symbolic.dart`)

### 9.1 Unified Functional AST Hierarchy, Canonical Arithmetic & Exact Number Tower

- **Reasoning**: Mathematical expressions require a compact, uniform abstract syntax tree (AST) for analytical manipulation, canonical simplification, calculus transformations, and high-performance compilation. Consolidating functions behind `Call`/`FunctionSpec`/`FunctionId`, relations behind `Relational`, bound operators behind `BinderExpr`, and numbers on an exact unboxed safe-int / `BigInt` tower eliminates combinatorial class explosion across algebra and calculus rules.
- **Implementation & Constraints**:
  - Base class `Expr` (`lib/src/symbolic/ast/expr.dart`) is an immutable `sealed class` defining foundational properties: `flags` bitmask (including structural subtree bits masked via `kStructuralFlagsMask` and `kFlagSimplified` for O(1) idempotent empty-assumption `.simplify()` short-circuiting), `nodeCount`, `structuralTag`, `isReal`, `dependsOn`, `freeVariables`, `substitute`, generic child traversal (`mapChildren`, `anyNode`), and operator overloads (`+`, `-`, `*`, `/`, `-()`, `pow`).
  - Cached Structural Hashing & Bitmask Flags: Composite AST nodes cache structural `hashCode` and precompute structural `flags` and `nodeCount` at construction time, enabling O(1) hash short-circuiting and zero-allocation structural pruning.
  - Native arbitrary-precision combinatorics (`lib/src/symbolic/number/combinatorics.dart`): provides `factorial`, `binomial`, `isPrime`, `divisors`, and related integer helpers directly on `BigInt` and `int`.
  - Modularized across `lib/src/symbolic/ast/`:
    - `number.dart`: Atomic `Number` tower (`sealed class Number extends Expr`):
      - `RealNumeric` (`sealed class RealNumeric extends Number`): `RationalNumber` (`IntegerNumber` when `q = 1`, `FractionNumber` when `q > 1`) uses unboxed platform-safe `int` storage within `[-(2^53 - 1), 2^53 - 1]` (plus a `-16..256` small-integer singleton cache) with transparent `BigInt` overflow promotion and `package:more/number.dart` continued-fraction `fromDouble`, alongside finite `RealNumber` (`-0.0` normalized to `0.0`; non-finite doubles mapped via `RealNumber.fromDouble` to `Constant.infinity`, `-Constant.infinity`, or `Constant.undefined`). `RealNumber` values represent IEEE-754 floating-point numbers: they are strictly numeric, never treated as symbols, and always simplify down to numeric results without automatic guessing to rationals or exact constants. Real-to-rational conversion is performed solely via explicit `.rationalize()`.
      - `ComplexNumber(RealNumeric real, RealNumeric imaginary)`: Atomic Gaussian/complex numeric node with `imaginary != 0`, auto-demoting to `real` via `ComplexNumber.of(real, imaginary)` when `imaginary.isZero`. Canonical imaginary unit is `ComplexNumber.i`.
    - `constant.dart`: Opaque leaf `Constant(name, value, {latex, mathMl})` (not a `Number`) with built-ins `pi`, `e`, `infinity`, and `undefined` (NaN). `Constant.value` is a `Complex` used only for numeric evaluation, `approximate()`, and sign queries; symbolic transformations never fold constants into floats unless `.approximate()` is called.
    - `variable.dart`: `Variable(name)` representing a named symbolic variable whose active `VariableDomain` (`unknown`, `complex`, `real`, `positive`, `integer`) and bounds are resolved via `Assumptions`.
    - `arithmetic.dart`: Canonical-by-construction n-ary arithmetic operators (`Add.of`/`Add.binary`/`Add.canonical`, `Mul.of`/`Mul.binary`/`Mul.canonical`, `Pow.of`/`Pow.canonical`; `Sub`, `Div`, `Neg`, and `Exp` are omitted):
      - `Add`: Flat sum with canonical `Add.of`/`Add.binary` folding (flattening nested `Add`, merging zero/numeric identity terms). Subtraction `a - b` is `a + (-b)`.
      - `Mul`: Flat product with canonical `Mul.of`/`Mul.binary` folding (flattening nested `Mul`, absorbing zero, folding leading `Number` scalars). Unary negation `-x` is `-1 * x`, and division `a / b` is `Mul.binary(a, Pow.of(b, -1))` (or reduced `RationalNumber` when both operands are `RationalNumber`).
      - `Pow`: Exponentiation with canonical `Pow.of` folding (`x^0 -> 1`, `x^1 -> x`, `1^y -> 1`, exact numeric power evaluation). Square roots `sqrt(x)` are `Pow.of(x, FractionNumber.half)`, reciprocals `1 / x` are `Pow.of(x, IntegerNumber.negativeOne)`, and natural exponentials `exp(x)` are `Pow.of(Constant.e, x)`.
    - `call.dart`, `function_spec.dart`, `lib/src/symbolic/functions/fn.dart`: Unified `Call(FunctionSpec spec, List<Expr> args)` AST node parameterized by typed function descriptors rather than per-function subclasses. Built-in functions (`sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `sinh`, `cosh`, `tanh`, `asinh`, `acosh`, `atanh`, `ln`, `abs`, `re`, `im`, `arg`, `conj`, `erf`, `erfc`, `erfi`, `fresnelS`, `fresnelC`, `ei`, `li`, `si`, `ci`, `shi`, `chi`, `gamma`, `upperGamma`, `lowerGamma`, `logGamma`, `zeta`, `digamma`, `polygamma`, `polylog`, `beta`, `besselJ`, `besselY`, `besselI`, `besselK`, `ellipticK`, `ellipticE`, `ellipticF`, `ellipticPi`, `factorial`, `binomial`, `floor`, `ceil`, `round`, `sign`, `mod`, `lambertW`, `tuple`) carry typed `FunctionId` semantics, arity, evaluation, direct unary chain-rule derivatives (`unaryDerivative`), and formatting on `FunctionSpec` descriptors and are constructed canonically via static factories on `Fn` (`Fn.sin(x)`, `Fn.lambertW(x)`, `Fn.tuple([...])`). Uninterpreted symbolic functions are constructed via `Call.symbolic(name, args)`.
    - `binder.dart`: Sealed `BinderExpr` hierarchy unifying `Integral(integrand, variable, {lower, upper})`, `Derivative(expr, variable, {order = 1})`, `Limit(expr, variable, point, {direction = LimitDirection.both})`, `Sum(expr, variable, lower, upper)`, `Product(expr, variable, lower, upper)`, and `RootSum(polynomial, variable, body)`. Definite `Integral` nodes evaluate numerically via 16-point Gauss-Legendre quadrature; `RootSum` evaluates complex/real sums over polynomial roots via `Polynomial.roots` (and Aberth-Ehrlich iteration) and supports implicit differentiation via `dt/dx = -(dP/dx)/(dP/dt)`. All binders exclude their bound variable from `freeVariables` and alpha-rename automatically during substitution to prevent variable capture.
    - `relational.dart`, `piecewise.dart`, and `order_term.dart`: Unified `Relational(RelationalOp op, Expr left, Expr right)` (`lt`, `le`, `gt`, `ge`, `eq`, `ne`), conditional `Piecewise(List<PiecewiseBranch> branches, {Expr? otherwise})` (`typedef PiecewiseBranch = ({Relational relation, Expr expr})`), and asymptotic `OrderTerm` (`O((x - a)^n)`).

### 9.2 Exact Polynomial Rings (`lib/src/symbolic/poly/`) & Container Integration

- **Reasoning**: Symbolic CAS workflows require both fast exact rational/integer polynomial arithmetic without expression-tree blowup and seamless integration with `Matrix<Expr>`, `Vector<Expr>`, and multivariable calculus containers.
- **Implementation & Constraints**:
  - `PolyZ` and `PolyQ` (`lib/src/symbolic/poly/univariate.dart`): High-speed dense univariate polynomial rings over `Z[x]` and `Q[x]` with exact `content`, `primitivePart`, `pseudoDivide`, `divRem`, `exactDivide`, `gcd`, `extendedGcd`, `lcm`, Yun's `squareFreeDecomposition` (accelerated by a fast finite-field square-free certificate over `F_32749[x]`), and Sylvester `resultant`.
  - Exact Factorization & AST Bridge (`lib/src/symbolic/poly/factor.dart`, `bridge.dart`): Zassenhaus/rational univariate factorization (`factorPolyZ`, `factorPolyQ`) and bidirectional AST conversion (`exprToPolyQ`, `polyQToExpr`, `polyZToExpr`, `exprToSymbolicPolynomial`) powering algebraic factoring, partial fractions, integration, resultant elimination, and univariate solving.
  - Multivariate Polynomial Engine (`lib/src/symbolic/poly/multivariate.dart`): Sparse `Monomial`, `MonomialOrder` (lexicographic, graded reverse lexicographic), and `MultivariatePolynomial` representations backing Gröbner basis (`buchberger.dart`), FGLM (`fglm.dart`), and polynomial systems (`polynomial_system.dart`).
  - `ExprDataType`, `ExprEquality`, and `ExprField` (`lib/src/symbolic/type/expr_data_type.dart`) implement `DataType<Expr>`, `Equality<Expr>`, and `ExtendedField<Expr>`.
  - Symbolic linear algebra & container extensions (`lib/src/symbolic/linear/`): `BareissEngine` (`bareiss.dart`, accelerating `n >= 3` rational-polynomial determinants directly in `MultivariatePolynomial` space via `tryFromExpr` and `tryDivideExact`), `FaddeevLeVerrierEngine` (`faddeev_leverrier.dart`), and `SymbolicMatrixExtension` / `SymbolicVectorExtension` (`matrix.dart`) providing exact symbolic determinants, row echelon reduction, rank, nullspace, characteristic polynomials, eigenpairs, matrix inverses, matrix powers, element-wise calculus/algebra, and String/LaTeX/MathML formatting.
  - Multivariable calculus (`lib/src/symbolic/calculus/multivariable.dart`) provides `gradient` (`Vector<Expr>`), `hessian` (`Matrix<Expr>`), `laplacian` (`Expr`), `jacobian` (`Matrix<Expr>`), `divergence` (`Expr`), and `curl` (`Vector<Expr>`).

### 9.3 Exact Analytical Calculus, Puiseux Series, Hermite Reduction & Closed-Form Integration

- **Reasoning**: Exact symbolic calculus requires arbitrary-order differentiation, formal Laurent and Puiseux series expansions, asymptotic limits, Hermite rational reduction, and analytical anti-differentiation.
- **Implementation & Constraints**:
  - `DifferentiationExtension on Expr` (`lib/src/symbolic/calculus/differentiation.dart`): Arbitrary-order analytical differentiation across AST nodes, FTC/Leibniz integral rules, and unevaluated `Derivative` fallback.
  - `IntegrationExtension on Expr` (`lib/src/symbolic/calculus/integration/`):
    - Modularized into `integration.dart` (including general-base `F^g` unification with placeholder log-base substitution and shared-denominator `.together()` fallback), `integration_elementary.dart` (`zeta`, `digamma`, `polygamma`, and `polylog` power-product IBP rules), `integration_power_mul.dart`, `hermite.dart` (`hermiteReduce` over `Q[x]`, parametric `hermiteReduceExpr` over `K[x]` with constant-atom abstraction, square-free partial fraction integration, and Rothstein-Trager resultant interpolation), `rational.dart` (including higher-power `Si`/`Ci`/`Shi`/`Chi` IBP reduction), `rational_binomial.dart`, `rational_partial_fractions.dart` (including exact real cyclotomic binomial factorizations for `a + b*x^n`, `n ∈ {5, 6, 8, 10, 12}`), `parts.dart`, `trigonometric.dart` (trig/hyperbolic products, Chebyshev shift-angle trig power identities, `(cos +- sin) * F(sin(2x))`, sum-to-product rewrites, Weierstrass substitution), `trigonometric_helpers.dart`, `radical.dart` (including branch-exact monomial and perfect-power radicand pulling), `radical_binomial.dart` (including general `_2F_1` hypergeometric binomials and canonical Legendre `ellipticF`/`ellipticE` forms), `algebraic.dart` (exact algebraic rational-part ansatz, fast `PolyQ` pseudo-elliptic `atan`/`atanh` substitution search, and Euler quadratic-radical rationalization), `substitution.dart` (including symbolic `erf`/`erfi` Gaussians, `Ei`/`upperGamma` linear-power exponentials, and `w = lambertW(...)` substitutions), `transcendental.dart` (multi-level Risch tower, `MultivariatePolynomial`-accelerated exponential tower matching and cancellation, and exponential ODE solver), `definite.dart`, and `definite_tables.dart`.
    - Computes closed-form antiderivatives, definite/improper integrals `integrate(variable, {from, to, assumptions})`, and iterated multiple integrals `integrateMultiple`, returning an unevaluated `Integral` node when no elementary or special-function antiderivative exists.
  - `SeriesExtension` (`lib/src/symbolic/calculus/series.dart`, `series_functions.dart`) & `PuiseuxSeriesExtension` (`lib/src/symbolic/calculus/puiseux_series.dart`):
    - `toPowerSeries` / `series` compute formal Laurent/Maclaurin series in `Q[[x - a]]`; `toPuiseuxSeries` computes formal fractional-exponent `PuiseuxSeries` backed by `SplayTreeMap<RationalNumber, Expr>` with generalized Euler recurrences and Horner Taylor composition over fractional valuations.
  - `LimitExtension on Expr` (`lib/src/symbolic/calculus/limit.dart`, `limit_gruntz.dart`, `limit_asymptotic.dart`):
    - Evaluates finite and infinite limits using direct substitution, `expandSeriesForLimit` (`PowerSeries` fast path with `PuiseuxSeries` branch-point fallback), Gruntz MRV rewriting, Squeeze Theorem bounds, and `DomainOracle` constant sign resolution.
  - `SummationExtension on Expr` (`lib/src/symbolic/calculus/summation.dart`, `summation_infinite.dart`, `product.dart`):
    - Concrete/closed-form finite and infinite sums and products (`Faulhaber`, Gosper polynomial-geometric/factorial recurrences, telescoping, zeta/eta/beta/polylog families, Wallis, Euler sine/cosine/sinh/cosh, Viete dyadic cosine) integrated with `DomainOracle` bounds/sign queries.
  - `LaplaceTransformExtension on Expr` (`lib/src/symbolic/calculus/laplace.dart`):
    - Unilateral `laplaceTransform` (linearity, powers, exponentials, trig/hyperbolic, frequency shift, frequency differentiation, definite-integral fallback returning unevaluated `Integral` when unsolvable) and `inverseLaplaceTransform` (partial fractions via `apart`, linear poles, distinct/repeated quadratic denominators, repeated complex-conjugate quadratics, and `Piecewise` time-shift steps).
  - `FourierTransformExtension on Expr` (`lib/src/symbolic/calculus/fourier.dart`):
    - Non-unitary angular-frequency `fourierTransform` (`∫_{-∞}^{∞} f(t) exp(-i ω t) dt`) and `inverseFourierTransform` (`1/(2π) ∫_{-∞}^{∞} F(ω) exp(i ω t) dω`) via duality, supporting Gaussians, bilateral/one-sided exponentials, Lorentzians, `sinc`, modulated signals, polynomial derivatives, time shifts, and unevaluated `Integral` fallback.
  - Coupled Linear ODE Systems (`lib/src/symbolic/solver/ode_system.dart`):
    - `OdeSystemMatrixExtension.expm(t)` computes exact symbolic matrix exponentials `exp(A * t)` via Putzer's algorithm over symbolic eigenvalues of `A`.
    - `OdeSystemMatrixExtension.solveOdeSystem` and `OdeSystemIterableExtension.solveOdeSystem` solve coupled first-order constant-coefficient linear ODE systems `x'(t) = A x(t) + b(t)` via variation of parameters (`x(t) = exp(A t) c + exp(A t) ∫ exp(-A t) b(t) dt`) with optional initial conditions `x(t0) = x0`.

### 9.4 Modular Algebraic Simplification, Cost-Guided Normalization & Rewriting

- **Reasoning**: Algebraic transformations produce unreduced expression trees requiring confluent reduction into minimal canonical normal forms alongside cost-guided normalization for expressions with mixed rational, factored, and trigonometric structure.
- **Implementation & Constraints**:
  - `SimplifierExtension on Expr` (`lib/src/symbolic/algebra/simplify.dart`) executes bottom-up rewriting (short-circuiting in O(1) when `expr.isSimplified` under empty assumptions) and provides `normalize({assumptions})`, `toRectangular({assumptions})`, and `toPolar({assumptions})`, decomposed across `lib/src/symbolic/algebra/simplify/` (`additive.dart`, `multiplicative.dart`, `power.dart`, `transcendental.dart`, `exact_constants.dart`, `special.dart`, `special_integrals.dart`, `complex.dart` including `decomposeComplex`, and `discrete.dart`) and `term_accumulator.dart`.
  - `normalize.dart`: Structural complexity scoring (`expressionCost`, `pickCheapestExpr`, `normalizeAlgebraic`, `normalizeExpression`) comparing simplified, cancelled, factored, and trigonometric normal forms cleanly within node budgets (`exceedsNodeBudget`).
  - `ApproximationExtension` (`approximate.dart`), `ExpandExtension` (`expand.dart`, including packed mixed-radix integer-exponent polynomial arithmetic and `expandMulDiff`), `FactorExtension` (`factor.dart`, `factor/fraction.dart`, `factor/multivariate.dart`), `RationalFunctionExtension` (`rational.dart`), and `TrigRewriteExtension` (`trig.dart`) handle numeric approximation/rationalization, polynomial expansion, `PolyQ`-backed factorization, rational normal forms (`together`, `cancel`, `collect`, `polynomialDivide`, `apart`), and trig/hyperbolic identities.

### 9.5 Flat 3-Address Register Bytecode VM & Multi-Target Evaluator

- **Reasoning**: Inner simulation loops, numerical optimizers, ODE integrators, and direct evaluation require high-throughput zero-allocation execution without stack-frame indirection.
- **Implementation & Constraints**:
  - `compileToBytecode` (`lib/src/symbolic/compiler/bytecode.dart`) and `BytecodeEvaluator` (`lib/src/symbolic/compiler/evaluator.dart`, `evaluator_helpers.dart`):
    - Compiles an `Expr` (via postorder DAG CSE) into a compact 30-opcode flat `Int32List` 3-address register program (package-internal `Op` instructions encoding opcode, destination register, and source registers/pool indices) alongside typed constant, variable, jump, and auxiliary node pools.
    - `BytecodeEvaluator` executes directly over preallocated `Float64List` real/imaginary register banks (unboxed complex execution without allocating per-op `Complex` objects) across `evaluate1D`, `evaluateList`, `evaluateVector`, `evaluateMap`, `evaluateTensor`, `evaluateComplex1D`, `evaluateComplexList`, and `evaluateComplexMap`.
  - `CompilerExtension on Expr` (`lib/src/symbolic/compiler.dart`) exposes direct evaluation (`evaluate`, `evaluateComplex`, `toBytecode`, `toFunction1D`, `toComplexFunction1D`, `toVectorFunction`, `compile`, `compileComplex`, and `compileTensorKernel`) backed by `BytecodeEvaluator`.

### 9.6 Symbolic Equation & System Solving

- **Reasoning**: Analytical resolution of algebraic equations, polynomial roots, differential equations, and simultaneous linear and nonlinear polynomial systems.
- **Implementation & Constraints**:
  - Univariate `Expr.solve(variable, {assumptions = Assumptions.none})` (`lib/src/symbolic/solver/univariate.dart`, `polynomial.dart`, `transcendental.dart`, `trigonometric.dart`, `transcendental_helpers.dart`): solves linear, rational, quadratic/cubic/quartic/cyclotomic/biquadratic polynomials, `factorPolyQ` factored equations, invertible trig/hyperbolic/transcendental/LambertW forms, and filters solutions via `DomainOracle`.
  - Univariate inequalities (`lib/src/symbolic/solver/inequality.dart`): `InequalitySolverExtension.solveInequality` solves real-valued `Relational` expressions (`<`, `<=`, `>`, `>=`, `==`, `!=`) into minimal disjoint `List<VariableBounds>` intervals, supporting parametric linear signs, polynomial/rational pole exclusion, `abs`/`ln`/even-root domain boundaries, and intersection with existing `Assumptions` bounds.
  - Simultaneous systems (`lib/src/symbolic/solver/system.dart`, `polynomial_system.dart`, `resultant.dart`, `buchberger.dart`, `fglm.dart`): clears rational denominators, tracks pole exclusions, uses exact `PolyQ.resultant` for univariate polynomial pairs and Bareiss determinants for bivariate symbolic elimination, and handles general polynomial ideals via Buchberger Gröbner basis + FGLM lexicographic conversion.
  - Ordinary differential equations (`lib/src/symbolic/solver/ode.dart`): `Expr.solveOde` solves first-order and constant-coefficient linear ODEs up to order 6 expressed with first-class `Derivative` and `Relational` nodes.

### 9.7 Zero-Alias Extensible Parser & Presentation-Aware Textualization

- **Reasoning**: Standardized mathematical output across human consoles, academic LaTeX documents, and web applications, paired with canonical zero-alias syntax and clean opt-in aliases for external CAS benchmarks.
- **Implementation & Constraints**:
  - Presentation-aware rendering (`lib/src/symbolic/textualization/`): shared helpers (`formatting.dart`), plain text (`string.dart`), LaTeX (`latex.dart`), and MathML (`mathml.dart`) format canonical `Add`/`Mul`/`Pow`/`Call`/`Relational`/`BinderExpr` AST nodes cleanly (`a - b`, `-x`, fractions, `\sin^{2}(x)`, radicals, Leibniz derivatives, slanted integrals, and under-stacked sums/limits).
  - `ExprSyntax` (`lib/src/symbolic/parser.dart`): `ExprSyntax.standard` uses zero built-in aliases, mapping every canonical identifier directly to `Constant` or `Fn.*`; callers such as CAS corpora supply custom bindings/aliases explicitly via `ExprSyntax({aliases, constants, unaryFunctions, binaryFunctions, variadicFunctions})` or `ExprSyntax.empty({...})`. Built atop strictly case-sensitive PetitParser `ExpressionBuilder<Expr>`, exposing `identifierTokenParser` and `numberTokenParser` for web app tokenizers.

### 9.8 Domain Assumptions (`Assumptions`, `VariableBounds`) & `DomainOracle`

- **Reasoning**: Sound simplification, series, summation, integration, and equation solving require composable variable properties, inequality bounds, and interval-certified constant sign/zero proofs without floating-point unsoundness or async zone state.
- **Implementation & Constraints**:
  - `Assumptions` and `VariableBounds` (`lib/src/symbolic/assumptions.dart`): immutable value classes supporting bitmask variable properties (`withPositive`, `withNegative`, `withNonNegative`, `withNonPositive`, `withNonZero`, `withEven`, `withOdd`, `withReal`, `withComplex`, `withInteger`), `withDomain`, `withBounds`, `withRelation`, presets (`Assumptions.none`, `Assumptions.real`, `Assumptions.positive`, `Assumptions.complex`), and hierarchical parent chaining.
  - Symbolic Oracle Subsystem (`lib/src/symbolic/oracle/`):
    - `interval.dart` (`RealInterval`): outward-rounded IEEE-754 interval arithmetic using portable 32-bit `ByteData` `nextUp`/`nextDown` rounding across VM and JS/Wasm web targets.
    - `domain_oracle.dart` (`DomainOracle`, `Sign`): memoized domain, parity, bound, and sign engine combining structural rules, `Assumptions`/`VariableBounds`, and certified `RealInterval` evaluation over arbitrary constant expressions.
    - `sign.dart` & `zero_equivalence.dart`: canonical symbolic sign/realness/integrality predicates (`isProvenReal`, `isPositiveExpr`, `isNegativeExpr`, `isNonNegativeExpr`, `isNonPositiveExpr`, `isNonZero`, `isIntegerExpr`, `isEvenIntegerExpr`, `isOddInteger`) and zero/equivalence predicates (`testZero`, `isZeroExpr`, `areEquivalent`).

---

## 10. Special Functions Subsystem (`package:data/special.dart`)

### 10.1 High-Precision Transcendental Function Architecture

- **Reasoning**: Applied physics, engineering, and probability theory require numerically stable implementations of non-elementary transcendental functions across both real and complex domains that avoid underflow/overflow and preserve 15–16 digits (53-bit IEEE-754) of precision.
- **Implementation & Constraints**:
  - Pure Dart mathematical functions in `lib/src/special/`, exported directly via `lib/special.dart` (with internal helpers `expIntegralE1Complex`, `logAbsGammaWithSign`, and `utils.dart` kept package-internal).
  - Depends only on `dart:math` and `package:more/number.dart` (`Complex`); routines rely strictly on IEEE-754 floating-point operations with analytical reflection formulas, continued fractions, quadrature, and asymptotic expansions.

### 10.2 Gamma, Beta & Factorial Families (`lib/src/special/gamma.dart`, `beta.dart`, `digamma.dart`, `zeta.dart`, `factorial.dart`, `binomial.dart`, `permutation.dart`)

- **Gamma Functions**:
  - `gamma(x)` and `gammaComplex(z)`: Complete gamma function `Γ(x)` computed via exact lookup for integers `1..23`, 15-term Lanczos approximation (`g = 607 / 128`) yielding 15–16 digits of relative precision, and Euler's reflection formula `Γ(1 - z) * Γ(z) = π / sin(π * z)` with log-space overflow protection for `x < -100`.
  - `logGamma(x)` and `logGammaComplex(z)`: Logarithm of `Γ(z)`, using overflow-free `logSinPiComplex` in the left half-plane and preventing overflow up to `x ≈ 10^300`.
  - `gammaP(a, x)` and `gammaQ(a, x)`: Lower `P(a, x) = γ(a, x) / Γ(a)` and upper `Q(a, x) = Γ(a, x) / Γ(a)` regularized incomplete gamma functions. Evaluated via power series when `x < a + 1`, and Legendre's continued fraction via modified Lentz's method when `x >= a + 1`.
  - `lowerGamma(s, x)`, `lowerGammaComplex(s, z)`, `upperGamma(s, x)`, and `upperGammaComplex(s, z)`: Unregularized incomplete gamma functions with iterative negative-`s` recurrence.
  - `inverseGammaP(a, p)` and `inverseGammaQ(a, q)`: Inverses of the regularized incomplete lower and upper gamma functions (shape `a` first, probability second), using Wilson-Hilferty / asymptotic initial approximations refined by bracketed Halley iterations with probability-scaled convergence tolerances.
- **Beta Functions**:
  - `beta(a, b)`, `betaComplex(a, b)`, `logBeta(a, b)`, and `logBetaComplex(a, b)`: Euler's beta function `B(a, b) = Γ(a) * Γ(b) / Γ(a + b)` and log-beta `ln B(a, b)`, guarding asymmetric overflow when `a + b > 150`.
  - `incompleteBeta(x, a, b)`: Regularized incomplete beta function `I_x(a, b) = B(x; a, b) / B(a, b)`, evaluated via continued fraction with symmetry transformation `I_x(a, b) = 1 - I_{1-x}(b, a)` when `x >= (a + 1) / (a + b + 2)`.
  - `inverseIncompleteBeta(p, a, b)`: Inverse incomplete beta function `x` such that `I_x(a, b) = p` using asymptotic approximations refined by bracketed Halley steps with relative tail tolerance.
- **Logarithmic Derivatives & Zeta Functions**:
  - `digamma(x)` and `digammaComplex(z)`: Logarithmic derivative `ψ(z) = Γ'(z) / Γ(z)`, evaluated via recurrence shifted to `|z| >= 10`, 14th-order Bernoulli asymptotic expansion, and overflow-free `cotPiComplex` reflection.
  - `polygamma(m, x)` and `polygammaComplex(m, z)`: Order-`m` logarithmic derivative `ψ^(m)(z)` with incremental 10-term Bernoulli asymptotic expansion and log-space factorial scaling for `m > 150`.
  - `zeta(s)` and `zetaComplex(s)`: Riemann zeta function `ζ(s)`, computed via Borwein's accelerated alternating series (`n = 21`) near the real axis, adaptive Euler–Maclaurin summation for larger `|Im(s)|`, and log-space Riemann reflection for `Re(s) < 0.5`.
  - `hurwitzZeta(s, a)` and `hurwitzZetaComplex(s, a)`: Hurwitz zeta function `ζ(s, a)` via exact Bernoulli polynomials `-B_{n+1}(a) / (n + 1)` at non-positive integers `s = -n` and shifted Euler–Maclaurin summation elsewhere.
- **Combinatorics**:
  - `factorial`, `factorialComplex`, `logFactorial`, `binomial`, `binomialComplex`, `logBinomial`, `permutation`, `permutationComplex`, and `logPermutation` with exact safe-integer / `BigInt` fast paths, generalized real/complex extensions, and cancellation-free small-`k` log-sums.

### 10.3 Gaussian Error & Fresnel Functions (`lib/src/special/erf.dart`, `fresnel.dart`)

- **Reasoning**: Fundamental to cumulative normal distributions, Brownian motion, diffusion equations, and wave diffraction.
- **Implementation & Constraints**:
  - `erf(x)` and `erfc(x)`: Error and complementary error functions `(2 / √π) ∫_0^x exp(-t^2) dt` and `1 - erf(x)`, computed via Cody's rational Chebyshev minimax approximations preserving subnormal tail precision down to `x ≈ 27.3`.
  - `erfComplex(z)` and `erfcComplex(z)`: Complex error and complementary error functions via Salzer's windowed series (A&S 7.1.29) and right-half-plane Lentz continued fractions.
  - `erfi(x)` and `erfiComplex(z)`: Imaginary error function `erfi(z) = -i * erf(i * z)` using power series for `|x| < 7` and split-exponential asymptotic expansion for `|x| >= 7`.
  - `inverseErf(p)` and `inverseErfc(p)`: Inverse error functions combining minimax/asymptotic tail initializations with Halley root refinement.
  - `fresnelS(x)`, `fresnelSComplex(z)`, `fresnelC(x)`, and `fresnelCComplex(z)`: Normalized Fresnel sine `S(z) = ∫_0^z sin(π/2 * t^2) dt` and cosine `C(z) = ∫_0^z cos(π/2 * t^2) dt` integrals via power series, Lentz continued fraction with modular phase reduction, and `erfComplex` continuation.

### 10.4 Cylindrical, Modified Bessel & Airy Functions (`lib/src/special/bessel.dart`, `airy.dart`)

- **Reasoning**: Solutions to Bessel's differential equation `x^2 y'' + x y' + (x^2 - ν^2) y = 0` and Airy's turning-point equation `y'' - x y = 0` in cylindrical wave propagation, quantum WKB approximations, and optics.
- **Implementation & Constraints**:
  - `besselJ(nu, x)` and `besselJComplex(nu, z)`: Bessel functions of the first kind of arbitrary real/complex order `ν`, achieving 15–16 digits via power series (`x <= 2`), unified Miller backward recurrence and directional recurrence (`2 < x <= max(25, ν^2)`), and Hankel's asymptotic expansion (`x > max(25, ν^2)`).
  - `besselY(nu, x)` and `besselYComplex(nu, z)`: Bessel functions of the second kind (Neumann functions), evaluated via Temme's small-`x` series (`x < 2`), Miller + Steed's CF2 Wronskian solver (`2 <= x <= max(25, ν^2)`), and Hankel asymptotics (`x > max(25, ν^2)`), eliminating near-integer `sin(πν)` cancellation.
  - `besselI(nu, x)` and `besselIComplex(nu, z)`: Modified Bessel functions of the first kind via positive-term power series, asymptotic expansion, and `I_{-ν} = I_ν + (2/π) sin(πν) K_ν` for negative non-integer orders.
  - `besselK(nu, x)` and `besselKComplex(nu, z)`: Modified Bessel functions of the second kind (Macdonald functions) via exponentially scaled trapezoidal quadrature for `|μ| <= 0.5` paired with unconditionally stable upward recurrence, small-`x` series, and asymptotic expansion.
  - `airy(x)`, `airyAi(x)`, `airyAiPrime(x)`, `airyBi(x)`, and `airyBiPrime(x)` (`lib/src/special/airy.dart`): Real Airy functions `Ai(x)`, `Bi(x)` and their derivatives `Ai'(x)`, `Bi'(x)` achieving ~15-digit precision via Taylor power series for small `|x|`, direct Bessel-order `±1/3`, `±2/3` connection formulas for intermediate arguments, and Hankel/Poincaré asymptotic expansions for large `|x|`.

### 10.5 Complete, Incomplete Elliptic Integrals & Jacobi Elliptic Functions (`lib/src/special/elliptic.dart`)

- **Reasoning**: Exact arc length of ellipses, planetary orbits, nonlinear pendulum dynamics, and elliptic filter design.
- **Implementation & Constraints**:
  - `ellipticK(k)` and `ellipticKComplex(k)`: Complete Legendre elliptic integral of the first kind `K(k) = ∫_0^(π/2) dθ / √(1 - k^2 sin^2 θ)` in modulus `k` (`-1 <= k <= 1`), evaluated via the Arithmetic-Geometric Mean (AGM) for real `k` and Carlson's `R_F` for complex `k`.
  - `ellipticE(k, {phi})` and `ellipticEComplex(k, {phi})`: Complete (`phi` omitted) and incomplete (`phi` provided) Legendre elliptic integrals of the second kind in modulus `k`, evaluated via AGM or Carlson's `R_F` and `R_D` with quasi-periodicity reduction.
  - `ellipticF(phi, k)` and `ellipticFComplex(phi, k)`: Incomplete Legendre elliptic integral of the first kind `F(φ, k)` via Carlson's `R_F`.
  - `ellipticPi(n, k, {phi})` and `ellipticPiComplex(n, k, {phi})`: Complete and incomplete Legendre elliptic integrals of the third kind `Π(n, k)` and `Π(n, φ, k)` via Carlson's `R_F` and `R_J`.
  - `jacobiElliptic(u, k)`, `jacobiSn(u, k)`, `jacobiCn(u, k)`, and `jacobiDn(u, k)`: Real Jacobi elliptic functions `sn(u, k)`, `cn(u, k)`, `dn(u, k)` and amplitude `am(u, k)` in modulus `k ∈ [-1, 1]` via AGM descending Landen transformation and backward amplitude recurrence.

### 10.6 Generalized Hypergeometric Series (`lib/src/special/hypergeometric.dart`)

- **Reasoning**: Unifying framework subsuming exponential, trigonometric, Bessel, and orthogonal polynomial series.
- **Implementation & Constraints**:
  - `hypergeometric1F1(a, b, z)` and `hypergeometric1F1Complex(a, b, z)`: Kummer confluent hypergeometric function `1F1(a; b; z)` with terminating polynomial detection, Kummer's first transformation, and log-gamma asymptotic expansion for large negative `z`.
  - `hypergeometric2F1(a, b, c, z)` and `hypergeometric2F1Complex(a, b, c, z)`: Gauss hypergeometric function `2F1(a, b; c; z)`, utilizing parameter symmetry, Pfaff/Euler linear transformations, and logarithmic `1 - z` series for integer `c - a - b` near `z = 1`.
  - `hypergeometricPFQ(a, b, z)` and `hypergeometricPFQComplex(a, b, z)`: Generalized hypergeometric series `pFq(a; b; z)` with pole precedence checking and closed-form delegation for `0F0`, `1F0`, `1F1`, and `2F1`.
  - `appellF1(a, b1, b2, c, x, y)` and `appellF1Complex(a, b1, b2, c, x, y)`: Two-variable Appell hypergeometric function `F_1(a; b_1, b_2; c; x, y)` evaluated via terminating polynomial summation, 1D `2F1` reductions, Appell Pfaff analytic continuations, and Picard's Euler integral quadrature.

### 10.7 Lambert W Function (`lib/src/special/lambert_w.dart`)

- **Reasoning**: Solutions to transcendental equations of the form `W(z) exp(W(z)) = z`, appearing in tree enumeration, diode physics, enzyme kinetics, and delay differential equations.
- **Implementation & Constraints**:
  - `lambertW(z, {branch = 0})` and `lambertWComplex(z, {branch = 0})`: Principal (`branch: 0`, `z >= -1/e`) and secondary (`branch: -1`, `-1/e <= z <= 0` with `W_{-1}(0) = -∞`) branches initialized via branch-point Taylor series, Padé, or asymptotic logarithmic expansions and refined by standard or log-space Halley iterations.

### 10.8 Exponential, Trigonometric, Hyperbolic Integrals & Polylogarithm (`lib/src/special/exp_integral.dart`, `trig_integral.dart`, `polylog.dart`)

- **Reasoning**: Non-elementary antiderivatives of rational-exponential, rational-trigonometric, and rational-hyperbolic kernels, plus polylogarithms appearing in Bose-Einstein/Fermi-Dirac statistics and dilogarithm identities.
- **Implementation & Constraints**:
  - `expIntegral(x)`, `expIntegralComplex(z)`, `expIntegralE(n, x)`, `expIntegralEComplex(n, z)`, `logIntegral(x)`, and `logIntegralComplex(z)`: Exponential, generalized exponential `E_n`, and logarithmic integrals evaluated via power series, modified Lentz continued fractions, upward recurrence, and split-exponential asymptotics.
  - `sinIntegral(x)`, `sinIntegralComplex(z)`, `cosIntegral(x)`, `cosIntegralComplex(z)`, `sinhIntegral(x)`, `sinhIntegralComplex(z)`, `coshIntegral(x)`, and `coshIntegralComplex(z)`: Sine, cosine, hyperbolic sine, and hyperbolic cosine integrals with branch-consistent continuation across negative real and imaginary axes.
  - `polylog(s, z)` and `polylogComplex(s, z)`: Polylogarithm `Li_s(z)` with exact Eulerian rational forms for negative integer orders, Landen/duplication acceleration near `z = -1`, singular logarithmic expansion near `z = 1`, and inversion for `|z| > 1`.

---

## 11. Interactive Web Application & Shared Web Infrastructure (`web/`)

### 11.1 Shared Web Utilities & Styling (`web/shared/`)

- **Reasoning**: The root library showcase (`web/index.html`) and standalone Nabla application (`web/nabla/`, with curated example and presentation notebooks consolidated under `web/nabla/notebooks/`) share theme tokens, layout primitives, error-safe evaluation, and interactive 2D/3D graphing.
- **Implementation & Constraints**:
  - `web/shared/style.css` & `web/shared/theme.js`: Unified dark/light design tokens, top navigation header, collapsible sidebar, form controls, syntax tokens, and MathML typography rules; `web/nabla/style.css` defines Nabla-specific styling.
  - `web/shared/safe_eval.dart`: Domain-error guard (`safeEval<T>`) isolating `UnsupportedError`, `ArgumentError`, `StateError`, and `Exception` when evaluating user-supplied or out-of-domain mathematical expressions.
  - `web/shared/utils.dart` & `web/shared/html.dart`: Shared clipboard/toast helpers, viewport/sidebar toggles, file download utility, fractional pointer coordinate accessors, and HTML escaping.
  - `web/shared/graph/`: Unified 2D Canvas/WebGL2 and 3D WebGL2 plotting engine:
    - `model/axis.dart`: Linear and base-10 logarithmic tick generation guarding degenerate/infinite spans.
    - `model/style.dart`: `PointShape` (`circle`, `square`, `diamond`, `triangle`, `cross`), `Colormap` (`viridis`, `plasma`, `inferno`, `coolwarm`, etc.), `LineSwatch`/`GradientSwatch`/`PhaseSwatch`, `parseColorToRgb`, and `finiteValueRange`.
    - `model/dataset_2d.dart`: `Function2DDataset`, `Parametric2DDataset`, `Field2DDataset`, `Points2DDataset` (per-point colors/sizes/opacities/strokes/labels and shapes), `Shape2DDataset` (rectangles, circles), `ReferenceLine` and `ReferenceBand` (with left/right `yAxis` placement), and `Scene2D` (`references`, `bands`).
    - `model/dataset_3d.dart`: `Surface3DDataset`, `VectorField3DDataset`, `Mesh3DDataset`, `Curve3DDataset`, `Points3DDataset`, `Dataset3D.contributesToBounds`, `Scene3D.equalAspect`, and per-axis explicit bound merging in `Scene3D.computeBounds()` combining optional `xAxis`/`yAxis`/`zAxis` limits with bounded dataset extents.
    - `sampling/`: Adaptive 2D/3D samplers (`sampler_2d.dart` including `buildRectangle2D`/`sampleCircle2D`, `sampler_3d.dart` including `sampleParametricCurve3D`, `sampleParametricSurface3D`, spherical/cylindrical `samplePolar3D`, `sampleComplexLandscape3D`, `buildSphereMesh3D`, `buildBoxMesh3D`, `buildClippedPlaneMesh3D`, `buildHistogram3DMesh`, area-weighted triangle-normal accumulation with scale-invariant periodic U/V seam and collapsed-pole welding guarded against opposite degenerate poles, and `oklch.dart` phase domain coloring).
    - `render/renderer_2d.dart`: Hybrid Canvas2D + WebGL2 raster renderer with `uAlpha` texture blending, `Points2DDataset` shape rendering, `Shape2DDataset`, left/right-axis `ReferenceLine`/`ReferenceBand` support, and finite-coordinate / non-positive log-axis projection guards shared with SVG export.
    - `render/renderer_3d.dart`: Two-pass WebGL2 renderer (opaque `depthMask(true)` then translucent `BLEND`/`depthMask(false)` with back-to-front triangle sorting across translucent 3D meshes and midpoint subdivision of large faces, plus translucent lines and dashed/solid 3D curves), `POLYGON_OFFSET_FILL` during solid mesh draws when wireframe overlays are present to prevent depth z-fighting, hardware depth-tested `gl.POINTS` SDF shader for `Points3DDataset`, `equalAspect` uniform `maxSpan` scaling with inverse-transpose normal transform `(nx * xSpan, ny * ySpan, nz * zSpan)` and inverse-span 3D vector arrow direction scaling for non-equal aspect, and Canvas2D HUD for axes and optional point labels.
    - `ui/graph_widget.dart`: Interactive pan/zoom/orbit, hover probe readouts, and legend HUD.
  - `web/nabla/` plotting API: Two pure scene-container commands (`plot` for 2D, `plot3D` for 3D) owning viewport/axis/layout options (with bare expressions and distributions supported as auto-inferred shorthands) paired with 14 2D (`curve`, `parametric`, `polar`, `scatter`, `line`, `histogram`, `vectorField`, `scalarField`, `complex`, `ode`, `vertical`, `horizontal`, `rectangle`, `circle`) and 12 3D (`surface`, `parametric3D`, `polar3D`, `scatter3D`, `line3D`, `histogram3D`, `vectorField3D`, `complex3D`, `ode3D`, `plane`, `box`, `sphere`) dedicated layer commands owning variable bindings, domain ranges, and sampling resolutions. `Command.plotLayerDim` (`PlotLayerDim.d2`/`d3`) drives context-aware autocomplete inside `plot([...])` and `plot3D([...])`. Layers are modeled as a 17-class sealed `PlotLayer` hierarchy (with `PlotLayer.commandName`) inside `PlotValue` (tracking `autoX`/`autoY`/`autoZ` for 2D auto-bounds padding and partial 3D axis bounds) in `web/nabla/src/model/value.dart`, with tagged JSON serialization in `serialization.dart` and unified SVG/scene builders in `plot_svg.dart`. Per-point styling (`color`, `size`, `opacity`) accepts constants, lists/vectors, named functions (including CSS-color-returning callbacks), or symbolic expressions evaluated via `EvaluatorContext.evalCallbackFunction`. Multi-statement cells mixing interactive controls with a trailing plot are rejected with an explicit error.

### 11.2 Nabla UI Helpers (`web/nabla/src/ui/ui_helpers.dart`)

- **Reasoning**: Nabla views (`MathCellView`, `MarkdownCellView`, `LeftSidebar`, `RightSidebar`, `ControlView`, `CommandPalette`, `FindBar`) build large DOM trees dynamically via `package:web`.
- **Implementation & Constraints**:
  - `web/nabla/src/ui/ui_helpers.dart` provides typed DOM element builders (`createDiv`, `createSpan`, `createButton`, `createInput`, `createElement`), toggle switch controls (`buildToggleSwitch`), anchor highlight flashing (`flashElement`), draggable cell brackets (`buildCellBracket`), segmented sidebar tab wiring (`createSidebarTabPanel`, `buildSidebarTabsBar`, `activateSidebarTab`), and command filtering/grouping (`groupFilteredCommands`).
