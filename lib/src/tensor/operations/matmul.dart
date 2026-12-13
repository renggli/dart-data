import 'dart:typed_data';

import '../../acceleration/blas/blas.dart';
import '../../acceleration/blas/cblas_constants.dart';
import '../../type/models/field.dart';
import '../../type/types/complex.dart';
import '../../type/utils/memory.dart';
import '../layout.dart';
import '../tensor.dart';

/// Matrix multiplication and batched matrix multiplication operations on
/// tensors.
extension MatrixMultiplyTensorExtension<T> on Tensor<T> {
  /// Multiplies this tensor with [other] using matrix multiplication semantics.
  ///
  /// Conceptually, this performs standard matrix multiplication by computing
  /// the dot product of rows from the first matrix and columns from the second.
  /// For 3D or higher tensors, it performs the multiplication on each matrix in
  /// the stack (batch).
  ///
  /// Formally, this calculates `C = A * B` where `C_ij = ∑_k A_ik * B_kj`,
  /// generalized across broadcasted batch dimensions:
  /// `(..., M, K) x (..., K, N) -> (..., M, N)`.
  ///
  /// Supports 2D and batched N-D matrix multiplication.
  ///
  /// ```dart
  /// final a = Tensor<int>.fromObject([[1, 2], [3, 4]]);
  /// final b = Tensor<int>.fromObject([[2, 0], [1, 2]]);
  /// final c = a.matrixMultiply(b);
  /// // c is [[4, 4], [10, 8]]
  /// ```
  Tensor<T> matrixMultiply(Tensor<T> other, {Tensor<T>? target}) {
    if (rank < 2 || other.rank < 2) {
      throw ArgumentError(
        'matrixMultiply requires tensors of rank >= 2, got $rank and ${other.rank}',
      );
    }

    final mRows = layout.shape[rank - 2];
    final kDim = layout.shape[rank - 1];
    final otherK = other.layout.shape[other.rank - 2];
    final nCols = other.layout.shape[other.rank - 1];

    if (kDim != otherK) {
      throw ArgumentError('Inner dimensions must match: $kDim != $otherK');
    }

    final thisBatch = layout.shape.sublist(0, rank - 2);
    final otherBatch = other.layout.shape.sublist(0, other.rank - 2);
    final batchShape = _broadcastBatchShapes(thisBatch, otherBatch);
    final outShape = [...batchShape, mRows, nCols];

    if (target != null) {
      if (target.rank != outShape.length) {
        throw ArgumentError(
          'Target rank ${target.rank} does not match output rank ${outShape.length}',
        );
      }
      for (var i = 0; i < outShape.length; i++) {
        if (target.layout.shape[i] != outShape[i]) {
          throw ArgumentError(
            'Target shape ${target.layout.shape} does not match output shape $outShape',
          );
        }
      }
    }

    final field = type.field;

    // When the contracted inner dimension is zero, matrix multiplication
    // is an empty sum, producing the additive identity everywhere.
    if (kDim == 0) {
      final result =
          target ??
          Tensor<T>.filled(field.additiveIdentity, shape: outShape, type: type);
      if (target != null) {
        _fillTensor(result, field.additiveIdentity);
      }
      return result;
    }

    if (mRows == 0 || nCols == 0) {
      return target ??
          Tensor<T>.filled(field.additiveIdentity, shape: outShape, type: type);
    }

    final hasHazard =
        target != null &&
        (sharesMemory(target.data, data) ||
            sharesMemory(target.data, other.data));
    final result = (target != null && !hasHazard)
        ? target
        : Tensor<T>.filled(type.defaultValue, shape: outShape, type: type);

    // Fast 2D path
    if (rank == 2 && other.rank == 2) {
      _gemm2D(this, other, result, mRows, kDim, nCols, field);
      if (hasHazard) {
        result.copy(target: target);
        return target;
      }
      return result;
    }

    // Batched path: fast zero-allocation strided BLAS loop when trailing 2D
    // slices are BLAS-compatible Float64List / Float32List / Float64ComplexList.
    final aRowStride = layout.strides[rank - 2];
    final aColStride = layout.strides[rank - 1];
    final bRowStride = other.layout.strides[other.rank - 2];
    final bColStride = other.layout.strides[other.rank - 1];
    final cRowStride = result.layout.strides[result.rank - 2];
    final cColStride = result.layout.strides[result.rank - 1];
    final blasParams = _resolveBlas2D(
      aRowStride: aRowStride,
      aColStride: aColStride,
      bRowStride: bRowStride,
      bColStride: bColStride,
      cRowStride: cRowStride,
      cColStride: cColStride,
      rowsA: mRows,
      innerDim: kDim,
      colsB: nCols,
    );

    if (blasParams != null &&
        ((data is Float64List &&
                other.data is Float64List &&
                result.data is Float64List) ||
            (data is Float32List &&
                other.data is Float32List &&
                result.data is Float32List) ||
            (data is Float64ComplexList &&
                other.data is Float64ComplexList &&
                result.data is Float64ComplexList))) {
      final batchRank = batchShape.length;
      final aBatchStrides = Int32List(batchRank);
      final bBatchStrides = Int32List(batchRank);
      final cBatchStrides = Int32List(batchRank);
      var totalBatches = 1;
      for (var d = 0; d < batchRank; d++) {
        totalBatches *= batchShape[d];
        cBatchStrides[d] = result.layout.strides[d];
        final aIdx = d - (batchRank - thisBatch.length);
        if (aIdx >= 0 && thisBatch[aIdx] > 1) {
          aBatchStrides[d] = layout.strides[aIdx];
        }
        final bIdx = d - (batchRank - otherBatch.length);
        if (bIdx >= 0 && otherBatch[bIdx] > 1) {
          bBatchStrides[d] = other.layout.strides[bIdx];
        }
      }

      final coords = Int32List(batchRank);
      var aOff = offset;
      var bOff = other.offset;
      var cOff = result.offset;
      var allSucceeded = true;

      for (var batch = 0; batch < totalBatches; batch++) {
        final bool ok;
        if (data is Float64List) {
          ok = Blas.dgemm(
            transA: blasParams.transA,
            transB: blasParams.transB,
            m: mRows,
            n: nCols,
            k: kDim,
            alpha: 1.0,
            a: data as Float64List,
            aOffset: aOff,
            lda: blasParams.lda,
            b: other.data as Float64List,
            bOffset: bOff,
            ldb: blasParams.ldb,
            beta: 0.0,
            c: result.data as Float64List,
            cOffset: cOff,
            ldc: blasParams.ldc,
          );
        } else if (data is Float32List) {
          ok = Blas.sgemm(
            transA: blasParams.transA,
            transB: blasParams.transB,
            m: mRows,
            n: nCols,
            k: kDim,
            alpha: 1.0,
            a: data as Float32List,
            aOffset: aOff,
            lda: blasParams.lda,
            b: other.data as Float32List,
            bOffset: bOff,
            ldb: blasParams.ldb,
            beta: 0.0,
            c: result.data as Float32List,
            cOffset: cOff,
            ldc: blasParams.ldc,
          );
        } else {
          ok = Blas.zgemm(
            transA: blasParams.transA,
            transB: blasParams.transB,
            m: mRows,
            n: nCols,
            k: kDim,
            a: data as Float64ComplexList,
            aOffset: aOff,
            lda: blasParams.lda,
            b: other.data as Float64ComplexList,
            bOffset: bOff,
            ldb: blasParams.ldb,
            c: result.data as Float64ComplexList,
            cOffset: cOff,
            ldc: blasParams.ldc,
          );
        }
        if (!ok) {
          allSucceeded = false;
          break;
        }
        // Advance batch odometer.
        for (var d = batchRank - 1; d >= 0; d--) {
          coords[d]++;
          aOff += aBatchStrides[d];
          bOff += bBatchStrides[d];
          cOff += cBatchStrides[d];
          if (coords[d] < batchShape[d]) break;
          aOff -= batchShape[d] * aBatchStrides[d];
          bOff -= batchShape[d] * bBatchStrides[d];
          cOff -= batchShape[d] * cBatchStrides[d];
          coords[d] = 0;
        }
      }

      if (allSucceeded) {
        if (hasHazard) {
          result.copy(target: target);
          return target;
        }
        return result;
      }
    }

    // General batched fallback
    final batchLayout = Layout(shape: batchShape);
    for (final batchKey in batchLayout.keys) {
      final aKey = _mapBatchKey(batchKey, thisBatch);
      final bKey = _mapBatchKey(batchKey, otherBatch);

      final aSlice = _slice2D(this, aKey, mRows, kDim);
      final bSlice = _slice2D(other, bKey, kDim, nCols);
      final cSlice = _slice2D(result, batchKey, mRows, nCols);

      _gemm2D(aSlice, bSlice, cSlice, mRows, kDim, nCols, field);
    }

    if (hasHazard) {
      result.copy(target: target);
      return target;
    }
    return result;
  }

  static ({int transA, int lda, int transB, int ldb, int ldc})? _resolveBlas2D({
    required int aRowStride,
    required int aColStride,
    required int bRowStride,
    required int bColStride,
    required int cRowStride,
    required int cColStride,
    required int rowsA,
    required int innerDim,
    required int colsB,
  }) {
    int? transA;
    int? lda;
    if (aColStride == 1 && (aRowStride >= innerDim || rowsA == 1)) {
      transA = cblasNoTrans;
      lda = rowsA == 1 ? innerDim : (aRowStride > 0 ? aRowStride : 1);
    } else if (aRowStride == 1 && (aColStride >= rowsA || innerDim == 1)) {
      transA = cblasTrans;
      lda = innerDim == 1 ? rowsA : (aColStride > 0 ? aColStride : 1);
    }

    int? transB;
    int? ldb;
    if (bColStride == 1 && (bRowStride >= colsB || innerDim == 1)) {
      transB = cblasNoTrans;
      ldb = innerDim == 1 ? colsB : (bRowStride > 0 ? bRowStride : 1);
    } else if (bRowStride == 1 && (bColStride >= innerDim || colsB == 1)) {
      transB = cblasTrans;
      ldb = colsB == 1 ? innerDim : (bColStride > 0 ? bColStride : 1);
    }

    int? ldc;
    if (cColStride == 1 && (cRowStride >= colsB || rowsA == 1)) {
      ldc = rowsA == 1 ? colsB : (cRowStride > 0 ? cRowStride : 1);
    }

    if (transA == null ||
        lda == null ||
        transB == null ||
        ldb == null ||
        ldc == null) {
      return null;
    }
    return (transA: transA, lda: lda, transB: transB, ldb: ldb, ldc: ldc);
  }

  static void _gemm2D<T>(
    Tensor<T> tensorA,
    Tensor<T> tensorB,
    Tensor<T> tensorC,
    int rowsA,
    int innerDim,
    int colsB,
    Field<T> field,
  ) {
    // Transparent hardware acceleration when contiguous or transposed row-major
    int? transA;
    int? lda;
    if (tensorA.layout.strides[1] == 1 &&
        (tensorA.layout.strides[0] >= innerDim || rowsA == 1)) {
      transA = cblasNoTrans;
      lda = rowsA == 1
          ? innerDim
          : (tensorA.layout.strides[0] > 0 ? tensorA.layout.strides[0] : 1);
    } else if (tensorA.layout.strides[0] == 1 &&
        (tensorA.layout.strides[1] >= rowsA || innerDim == 1)) {
      transA = cblasTrans;
      lda = innerDim == 1
          ? rowsA
          : (tensorA.layout.strides[1] > 0 ? tensorA.layout.strides[1] : 1);
    }

    int? transB;
    int? ldb;
    if (tensorB.layout.strides[1] == 1 &&
        (tensorB.layout.strides[0] >= colsB || innerDim == 1)) {
      transB = cblasNoTrans;
      ldb = innerDim == 1
          ? colsB
          : (tensorB.layout.strides[0] > 0 ? tensorB.layout.strides[0] : 1);
    } else if (tensorB.layout.strides[0] == 1 &&
        (tensorB.layout.strides[1] >= innerDim || colsB == 1)) {
      transB = cblasTrans;
      ldb = colsB == 1
          ? innerDim
          : (tensorB.layout.strides[1] > 0 ? tensorB.layout.strides[1] : 1);
    }

    int? ldc;
    if (tensorC.layout.strides[1] == 1 &&
        (tensorC.layout.strides[0] >= colsB || rowsA == 1)) {
      ldc = rowsA == 1
          ? colsB
          : (tensorC.layout.strides[0] > 0 ? tensorC.layout.strides[0] : 1);
    }

    if (transA != null &&
        lda != null &&
        transB != null &&
        ldb != null &&
        ldc != null) {
      if (tensorA.data is Float64List &&
          tensorB.data is Float64List &&
          tensorC.data is Float64List) {
        final success = Blas.dgemm(
          transA: transA,
          transB: transB,
          m: rowsA,
          n: colsB,
          k: innerDim,
          alpha: 1.0,
          a: tensorA.data as Float64List,
          aOffset: tensorA.offset,
          lda: lda,
          b: tensorB.data as Float64List,
          bOffset: tensorB.offset,
          ldb: ldb,
          beta: 0.0,
          c: tensorC.data as Float64List,
          cOffset: tensorC.offset,
          ldc: ldc,
        );
        if (success) return;
      } else if (tensorA.data is Float32List &&
          tensorB.data is Float32List &&
          tensorC.data is Float32List) {
        final success = Blas.sgemm(
          transA: transA,
          transB: transB,
          m: rowsA,
          n: colsB,
          k: innerDim,
          alpha: 1.0,
          a: tensorA.data as Float32List,
          aOffset: tensorA.offset,
          lda: lda,
          b: tensorB.data as Float32List,
          bOffset: tensorB.offset,
          ldb: ldb,
          beta: 0.0,
          c: tensorC.data as Float32List,
          cOffset: tensorC.offset,
          ldc: ldc,
        );
        if (success) return;
      } else if (tensorA.data is Float64ComplexList &&
          tensorB.data is Float64ComplexList &&
          tensorC.data is Float64ComplexList) {
        final success = Blas.zgemm(
          transA: transA,
          transB: transB,
          m: rowsA,
          n: colsB,
          k: innerDim,
          a: tensorA.data as Float64ComplexList,
          aOffset: tensorA.offset,
          lda: lda,
          b: tensorB.data as Float64ComplexList,
          bOffset: tensorB.offset,
          ldb: ldb,
          c: tensorC.data as Float64ComplexList,
          cOffset: tensorC.offset,
          ldc: ldc,
        );
        if (success) return;
      }
    }

    // Cache-friendly i -> kIdx -> j loop for row-major layouts (pure Dart
    // fallback)
    for (var i = 0; i < rowsA; i++) {
      for (var kIdx = 0; kIdx < innerDim; kIdx++) {
        final aVal = tensorA.get2D(i, kIdx);
        for (var j = 0; j < colsB; j++) {
          final prod = field.mul(aVal, tensorB.get2D(kIdx, j));
          final cur = kIdx == 0 ? field.additiveIdentity : tensorC.get2D(i, j);
          tensorC.set2D(i, j, field.add(cur, prod));
        }
      }
    }
  }

  static List<int> _broadcastBatchShapes(List<int> a, List<int> b) {
    final maxLen = a.length > b.length ? a.length : b.length;
    final result = List<int>.filled(maxLen, 0);
    for (var i = 0; i < maxLen; i++) {
      final aIdx = a.length - 1 - i;
      final bIdx = b.length - 1 - i;
      final aDim = aIdx >= 0 ? a[aIdx] : 1;
      final bDim = bIdx >= 0 ? b[bIdx] : 1;
      if (aDim != bDim && aDim != 1 && bDim != 1) {
        throw ArgumentError('Cannot broadcast batch shapes $a and $b');
      }
      result[maxLen - 1 - i] = aDim == 1 ? bDim : aDim;
    }
    return result;
  }

  static List<int> _mapBatchKey(List<int> fullBatchKey, List<int> targetBatch) {
    final offset = fullBatchKey.length - targetBatch.length;
    return List<int>.generate(targetBatch.length, (i) {
      final dim = targetBatch[i];
      return dim == 1 ? 0 : fullBatchKey[offset + i];
    });
  }

  static void _fillTensor<T>(Tensor<T> tensor, T value) {
    if (tensor.layout.isContiguous) {
      tensor.data.fillRange(
        tensor.layout.offset,
        tensor.layout.offset + tensor.length,
        value,
      );
    } else {
      for (final key in tensor.layout.keys) {
        tensor.setValue(key, value);
      }
    }
  }

  static Tensor<T> _slice2D<T>(
    Tensor<T> tensor,
    List<int> batchKey,
    int rows,
    int cols,
  ) {
    final indices = [...batchKey, 0, 0];
    final baseOffset = tensor.layout.toIndex(indices);
    final strides = [
      tensor.layout.strides[tensor.rank - 2],
      tensor.layout.strides[tensor.rank - 1],
    ];
    return Tensor<T>.internal(
      type: tensor.type,
      layout: Layout(shape: [rows, cols], strides: strides, offset: baseOffset),
      data: tensor.data,
    );
  }
}
