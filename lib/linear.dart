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
/// - [LUDecomposition] (`P * A = L * U`), [QRDecomposition] (`A = Q * R`), and
///   [CholeskyDecomposition] (`A = L * L^*`): Dense direct factorizations.
/// - [SingularValueDecomposition] (`A = U * Sigma * V^T`): Low-rank
///   approximations, pseudo-inverses, and orthonormal
///   [SingularValueDecomposition.nullSpace].
/// - [EigenvalueDecomposition] and [ComplexEigenvalueDecomposition]
///   (`A * V = V * Lambda`): Eigenvalues and eigenvectors of real and complex
///   square matrices.
/// - Matrix functions ([MatrixFunctionsExtension]): Computes matrix exponential
///   `expm`, principal square root `sqrtm`, and principal logarithm `logm`.
/// - Matrix norms ([MatrixNormExtension]): Induced L1, L2, L-infinity,
///   Frobenius norms, condition numbers, rank, and `nullSpace`.
/// - Sparse direct solvers: [SparseCholesky] (for SPD systems) and [SparseLU]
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
library;

import 'src/linear/decomposition/cholesky.dart';
import 'src/linear/decomposition/eigenvalue.dart';
import 'src/linear/decomposition/lu.dart';
import 'src/linear/decomposition/matrix_functions.dart';
import 'src/linear/decomposition/norm.dart';
import 'src/linear/decomposition/qr.dart';
import 'src/linear/decomposition/svd.dart';
import 'src/linear/float32_matrix.dart';
import 'src/linear/float32_vector.dart';
import 'src/linear/float64_matrix.dart';
import 'src/linear/float64_vector.dart';
import 'src/linear/iterable.dart';
import 'src/linear/matrix.dart';
import 'src/linear/operator.dart';
import 'src/linear/projection.dart';
import 'src/linear/solvers/iterative.dart';
import 'src/linear/solvers/preconditioner.dart';
import 'src/linear/solvers/tridiagonal.dart';
import 'src/linear/sparse/coo_matrix.dart';
import 'src/linear/sparse/csc_matrix.dart';
import 'src/linear/sparse/csr_matrix.dart';
import 'src/linear/sparse/ordering.dart';
import 'src/linear/sparse/sparse_cholesky.dart';
import 'src/linear/sparse/sparse_lu.dart';
import 'src/linear/tensor_view.dart';
import 'src/linear/vector.dart';

export 'src/linear/decomposition/cholesky.dart';
export 'src/linear/decomposition/eigenvalue.dart'
    show
        ComplexEigenvalueDecomposition,
        ComplexEigenvalueMatrixExtension,
        EigenvalueDecomposition,
        EigenvalueMatrixExtension;
export 'src/linear/decomposition/lu.dart';
export 'src/linear/decomposition/matrix_functions.dart';
export 'src/linear/decomposition/norm.dart';
export 'src/linear/decomposition/qr.dart';
export 'src/linear/decomposition/svd.dart';
export 'src/linear/float32_matrix.dart';
export 'src/linear/float32_vector.dart';
export 'src/linear/float64_matrix.dart';
export 'src/linear/float64_vector.dart';
export 'src/linear/iterable.dart';
export 'src/linear/matrix.dart';
export 'src/linear/operator.dart';
export 'src/linear/projection.dart';
export 'src/linear/solvers/direct.dart';
export 'src/linear/solvers/iterative.dart';
export 'src/linear/solvers/preconditioner.dart';
export 'src/linear/solvers/tridiagonal.dart';
export 'src/linear/sparse/coo_matrix.dart';
export 'src/linear/sparse/csc_matrix.dart';
export 'src/linear/sparse/csr_matrix.dart';
export 'src/linear/sparse/ordering.dart';
export 'src/linear/sparse/sparse_cholesky.dart';
export 'src/linear/sparse/sparse_lu.dart';
export 'src/linear/tensor_view.dart';
export 'src/linear/vector.dart';
