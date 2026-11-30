import '../tensor/float64_tensor.dart';
import '../tensor/tensor.dart';
import 'float64_matrix.dart';
import 'float64_vector.dart';
import 'matrix.dart';
import 'vector.dart';

/// Zero-copy conversions from rank-constrained [Tensor] instances into
/// [Matrix] and [Vector] views.
extension TensorLinearViewExtension<T> on Tensor<T> {
  /// Returns a zero-copy [Matrix] view sharing this rank-2 tensor's
  /// underlying [data] buffer and [layout].
  ///
  /// Throws an [ArgumentError] if [rank] is not `2`.
  Matrix<T> asMatrixView() {
    if (rank != 2) {
      throw ArgumentError.value(
        rank,
        'rank',
        'asMatrixView requires a rank-2 tensor, got rank $rank',
      );
    }
    return Matrix<T>(this);
  }

  /// Returns a zero-copy [Vector] view sharing this rank-1 tensor's
  /// underlying [data] buffer and [layout].
  ///
  /// Throws an [ArgumentError] if [rank] is not `1`.
  Vector<T> asVectorView() {
    if (rank != 1) {
      throw ArgumentError.value(
        rank,
        'rank',
        'asVectorView requires a rank-1 tensor, got rank $rank',
      );
    }
    return Vector<T>(this);
  }
}

/// Zero-copy conversions from rank-constrained [Float64Tensor] instances into
/// [Float64Matrix] and [Float64Vector] views.
extension Float64TensorLinearViewExtension on Float64Tensor {
  /// Returns a zero-copy [Float64Matrix] view sharing this rank-2 tensor's
  /// underlying buffer and [layout].
  ///
  /// Throws an [ArgumentError] if [rank] is not `2`.
  Float64Matrix asMatrixView() {
    if (rank != 2) {
      throw ArgumentError.value(
        rank,
        'rank',
        'asMatrixView requires a rank-2 tensor, got rank $rank',
      );
    }
    return Float64Matrix(Matrix<double>(this));
  }

  /// Returns a zero-copy [Float64Vector] view sharing this rank-1 tensor's
  /// underlying buffer and [layout].
  ///
  /// Throws an [ArgumentError] if [rank] is not `1`.
  Float64Vector asVectorView() {
    if (rank != 1) {
      throw ArgumentError.value(
        rank,
        'rank',
        'asVectorView requires a rank-1 tensor, got rank $rank',
      );
    }
    return Float64Vector(Vector<double>(this));
  }
}
