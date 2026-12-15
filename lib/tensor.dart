/// Multi-dimensional array (Tensor) engine with arbitrary ranks, generalized
/// stride layouts, and tensor contractions.
///
/// Generalizes 1D vectors and 2D matrices to N-dimensional arrays. Provides
/// zero-copy views (reshaping, slicing, transposing, swapping, squeezing,
/// unsqueezing, broadcasting) backed by flat memory buffers and arbitrary
/// stride arithmetic.
///
/// ## Key Capabilities
///
/// - **Arbitrary Rank & Shape**: [Tensor] supports rank-0 (scalars), rank-1
///   (vectors), rank-2 (matrices), and higher-dimensional tensors.
/// - **Generalized Stride Layouts ([Layout])**: Strided indexing mapping
///   N-dimensional coordinates `(k_0, ..., k_{r-1})` to flat buffer offsets in
///   `O(1)` time.
/// - **Creation Factories & Selection**: [Tensor.zeros], [Tensor.ones],
///   [Tensor.identity], [Tensor.range], [Tensor.linearSpaced], and
///   [Tensor.select].
/// - **Zero-Copy Views**: [Tensor.reshape], [Tensor.transpose],
///   [Tensor.swapAxes], [Tensor.squeeze], [Tensor.unsqueeze], [Tensor.flip], and
///   [Tensor.slice] manipulate stride metadata without copying data.
/// - **Broadcasting & Operations**: [OperationTensorExtension] handles
///   element-wise arithmetic (`+`, `-`, `*`, `/`), transcendentals (`sqrt`,
///   `exp`, `log`, `sin`, `cos`, `tan`, `pow`, `powTensor`), clamping and
///   rounding (`clamp`, `floor`, `ceil`, `round`), comparisons, and automatic
///   broadcasting following NumPy semantics across matching or singleton axes.
/// - **Manipulations & Indexing**: [ManipulationTensorExtension] provides
///   concatenation, stacking, tiling, padding, splitting, boolean filtering
///   (`filter`), `gather`, `scatter`, `take`, and `repeat`.
/// - **Contractions & Einstein Summation**: [einsum],
///   [ContractionTensorExtension.tensorDot],
///   [ContractionTensorExtension.innerProduct], and
///   [ContractionTensorExtension.outerProduct] perform multi-tensor
///   contractions specified by index strings or axis indices.
/// - **Hardware-Accelerated Math, Scans & Sorting**: Fast batch matrix
///   multiplication ([MatrixMultiplyTensorExtension.matrixMultiply]), unboxed [Float64Tensor]
///   math and reductions (`sumAll`, `meanAll`, `minAll`, `maxAll`, `varianceAll`,
///   `standardDeviationAll`, `norm`), axis reductions ([ReductionTensorExtension.sum],
///   [ReductionTensorExtension.product], [ReductionTensorExtension.mean],
///   [ReductionTensorExtension.min], [ReductionTensorExtension.max],
///   [LogicalReductionTensorExtension.all],
///   [LogicalReductionTensorExtension.any]), cumulative scans (`cumulativeSum`,
///   `cumulativeProduct`), and sorting (`sort`, `sortIndices`, stable on
///   indices and matching `double.compareTo` signed-zero/NaN ordering).
///
/// ## Example
///
/// ```dart
/// import 'package:data/tensor.dart';
///
/// void main() {
///   // Create a 2x3 tensor filled with 1.0
///   final t = Tensor<double>.filled(1.0, shape: [2, 3]);
///   print('Shape: ${t.shape}, Rank: ${t.rank}');
///
///   // Matrix multiplication via Einstein summation: C_ik = A_ij * B_jk
///   final a = Tensor<double>.fromIterable(
///     [1.0, 2.0, 3.0, 4.0],
///     shape: [2, 2],
///   );
///   final b = Tensor<double>.fromIterable(
///     [5.0, 6.0, 7.0, 8.0],
///     shape: [2, 2],
///   );
///   final c = einsum('ij,jk->ik', [a, b]);
///   print('Einsum result:\n$c');
/// }
/// ```
///
/// @docImport 'src/tensor/float64_tensor.dart';
/// @docImport 'src/tensor/layout.dart';
/// @docImport 'src/tensor/operations/contraction.dart';
/// @docImport 'src/tensor/operations/einsum.dart';
/// @docImport 'src/tensor/operations/manipulation.dart';
/// @docImport 'src/tensor/operations/matmul.dart';
/// @docImport 'src/tensor/operations/operation.dart';
/// @docImport 'src/tensor/operations/reduction.dart';
/// @docImport 'src/tensor/tensor.dart';
library;

export 'src/tensor/float64_tensor.dart';
export 'src/tensor/layout.dart' hide areShapesEqual;
export 'src/tensor/operations/contraction.dart' hide isIdentityPermutation;
export 'src/tensor/operations/einsum.dart';
export 'src/tensor/operations/manipulation.dart';
export 'src/tensor/operations/matmul.dart';
export 'src/tensor/operations/operation.dart';
export 'src/tensor/operations/reduction.dart';
export 'src/tensor/tensor.dart';
