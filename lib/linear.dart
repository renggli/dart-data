/// Linear algebra system providing vectors, matrices, sparse formats, matrix
/// decompositions, and solvers.
///
/// Combines a natural, mathematical syntax for operations like addition (`+`),
/// subtraction (`-`), multiplication (`*`), and inversion with high-performance
/// underlying algorithms and transparent hardware acceleration.
///
/// ## Core Data Structures
///
/// - [Vector]: 1-dimensional mathematical vector supporting dot product, cross
///   product, L1, L2, and L-infinity norms, and projections
///   ([VectorProjectionExtension]).
/// - [Matrix]: 2-dimensional matrix supporting matrix multiplication,
///   transposition, inversion, determinant, trace, block slicing, and
///   row/column/diagonal/element traversal ([IterableMatrixExtension]).
/// - [Float64Matrix], [Float64Vector], [Float32Matrix], and [Float32Vector]:
///   Zero-cost extension types providing direct unboxed buffer access and
///   optimized operations for double- and single-precision floats, alongside
///   zero-copy [TensorLinearViewExtension] (`asMatrixView`, `asVectorView`)
///   bridges from tensors.
/// - Sparse matrices: [CsrMatrix] (Compressed Sparse Row), [CscMatrix]
///   (Compressed Sparse Column), and [CooMatrix] (Coordinate list) with sparse
///   matrix multiplication, triangular solves, and bandwidth/fill-reducing
///   orderings ([SparseOrdering]).
/// - [LinearOperator]: Abstract linear map between vector spaces.
///
/// ## Matrix Factorizations, Functions & Sparse Direct Solvers
///
/// - [LuDecomposition] (`P * A = L * U`), [QrDecomposition] (`A = Q * R`), and
///   [CholeskyDecomposition] (`A = L * L^*`): Dense direct factorizations.
/// - [SingularValueDecomposition] (`A = U * Sigma * V^T`): Low-rank
///   approximations, pseudo-inverses, and orthonormal
///   [SingularValueDecomposition.nullSpace].
/// - [EigenvalueDecomposition], [ComplexEigenvalueDecomposition],
///   [SchurDecomposition] (`A = Q * T * Q^T`), and
///   [GeneralizedEigenvalueDecomposition] (`A * v = lambda * B * v`):
///   Eigenvalues, Schur forms, and eigenvectors of real, complex, and
///   generalized matrix pencils.
/// - Matrix functions ([MatrixFunctionsExtension]): Computes matrix exponential
///   `expm`, principal square root `sqrtm`, and principal logarithm `logm`.
/// - Matrix norms ([MatrixNormExtension]): Induced L1, L2, L-infinity,
///   Frobenius norms, condition numbers, rank, and `nullSpace`.
/// - Sparse direct solvers: [SparseCholeskyDecomposition] (for SPD systems) and
///   [SparseLuDecomposition]
///   (for general square sparse systems) with RCM and AMD orderings.
///
/// ## Solvers & Preconditioners
///
/// - [Preconditioner]: [JacobiPreconditioner], [SsorPreconditioner],
///   [IncompleteLuPreconditioner], and [IncompleteCholeskyPreconditioner].
/// - [solveIterative]: Iterative Krylov solvers
///   ([IterativeMethod.conjugateGradient], [IterativeMethod.gmres],
///   [IterativeMethod.biCgStab], [IterativeMethod.minres], and
///   [IterativeMethod.lsqr]) with optional preconditioning and damping.
/// - [sparseEigen] and [truncatedSvd]: Matrix-free partial eigensolver (thick-restart Lanczos
///   and Implicitly Restarted Arnoldi) and truncated SVD (IRLBA) over arbitrary
///   [LinearOperator]s.
/// - [solveTridiagonal]: Fast `O(n)` Thomas algorithm for tridiagonal
///   systems.
///
/// ## Example
///
/// ```dart
/// import 'package:data/linear.dart';
///
/// void main() {
///   // Create a 2x2 matrix
///   final a = Matrix<double>.fromRows([
///     [4.0, 1.0],
///     [1.0, 3.0],
///   ]);
///   final b = Vector<double>.fromList([1.0, 2.0]);
///
///   // Solve A * x = b
///   final x = a.cholesky.solveVector(b);
///   print('Solution: $x');
/// }
/// ```
///
/// @docImport 'src/linear/decomposition/cholesky.dart';
/// @docImport 'src/linear/decomposition/eigenvalue.dart';
/// @docImport 'src/linear/decomposition/generalized_eigenvalue.dart';
/// @docImport 'src/linear/decomposition/lu.dart';
/// @docImport 'src/linear/decomposition/matrix_functions.dart';
/// @docImport 'src/linear/decomposition/norm.dart';
/// @docImport 'src/linear/decomposition/qr.dart';
/// @docImport 'src/linear/decomposition/schur.dart';
/// @docImport 'src/linear/decomposition/svd.dart';
/// @docImport 'src/linear/float32_matrix.dart';
/// @docImport 'src/linear/float32_vector.dart';
/// @docImport 'src/linear/float64_matrix.dart';
/// @docImport 'src/linear/float64_vector.dart';
/// @docImport 'src/linear/iterable.dart';
/// @docImport 'src/linear/matrix.dart';
/// @docImport 'src/linear/operator.dart';
/// @docImport 'src/linear/projection.dart';
/// @docImport 'src/linear/solvers/iterative.dart';
/// @docImport 'src/linear/solvers/preconditioner.dart';
/// @docImport 'src/linear/solvers/sparse_eigen.dart';
/// @docImport 'src/linear/solvers/tridiagonal.dart';
/// @docImport 'src/linear/sparse/coo_matrix.dart';
/// @docImport 'src/linear/sparse/csc_matrix.dart';
/// @docImport 'src/linear/sparse/csr_matrix.dart';
/// @docImport 'src/linear/sparse/ordering.dart';
/// @docImport 'src/linear/sparse/sparse_cholesky.dart';
/// @docImport 'src/linear/sparse/sparse_lu.dart';
/// @docImport 'src/linear/tensor_view.dart';
/// @docImport 'src/linear/vector.dart';
library;

export 'src/linear/decomposition/cholesky.dart';
export 'src/linear/decomposition/eigenvalue.dart'
    show
        ComplexEigenvalueDecomposition,
        ComplexEigenvalueMatrixExtension,
        EigenvalueDecomposition,
        EigenvalueMatrixExtension;
export 'src/linear/decomposition/generalized_eigenvalue.dart';
export 'src/linear/decomposition/lu.dart';
export 'src/linear/decomposition/matrix_functions.dart';
export 'src/linear/decomposition/norm.dart';
export 'src/linear/decomposition/qr.dart';
export 'src/linear/decomposition/schur.dart';
export 'src/linear/decomposition/svd.dart';
export 'src/linear/float32_matrix.dart';
export 'src/linear/float32_vector.dart';
export 'src/linear/float64_matrix.dart';
export 'src/linear/float64_vector.dart';
export 'src/linear/iterable.dart';
export 'src/linear/matrix.dart';
export 'src/linear/operator.dart';
export 'src/linear/projection.dart';
export 'src/linear/solvers/iterative.dart';
export 'src/linear/solvers/preconditioner.dart';
export 'src/linear/solvers/sparse_eigen.dart';
export 'src/linear/solvers/tridiagonal.dart';
export 'src/linear/sparse/coo_matrix.dart';
export 'src/linear/sparse/csc_matrix.dart';
export 'src/linear/sparse/csr_matrix.dart';
export 'src/linear/sparse/ordering.dart' show SparseOrdering;
export 'src/linear/sparse/sparse_cholesky.dart';
export 'src/linear/sparse/sparse_lu.dart';
export 'src/linear/tensor_view.dart';
export 'src/linear/vector.dart';
