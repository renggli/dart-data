import 'matrix.dart';
import 'vector.dart';

/// A tuple with `row` and `col` indices into a matrix.
typedef RowColumn = ({int row, int col});

/// A tuple with `row` and `col` indices into a matrix, and the corresponding
/// `value`.
typedef RowColumnValue<T> = ({int row, int col, T value});

/// Iteration helpers over rows, columns, diagonals, and elements of a [Matrix].
///
/// Conceptually, matrices can be traversed either slice-by-slice (yielding
/// mutable zero-copy [Vector] views via [rows], [columns], and [diagonals]) or
/// element-by-element with coordinates via [rowMajor], [columnMajor], [spiral],
/// and [zigZag].
///
/// ```dart
/// final matrix = Matrix<int>.fromRows([
///   [1, 2],
///   [3, 4],
/// ]);
/// final rowSums = [for (final r in matrix.rows) r.sum()]; // [3, 7]
/// ```
extension IterableMatrixExtension<T> on Matrix<T> {
  /// Returns an iterable over mutable zero-copy row [Vector] views of this
  /// [Matrix].
  Iterable<Vector<T>> get rows sync* {
    for (var r = 0; r < rowCount; r++) {
      yield row(r);
    }
  }

  /// Returns an iterable over mutable zero-copy column [Vector] views of this
  /// [Matrix].
  Iterable<Vector<T>> get columns sync* {
    for (var c = 0; c < colCount; c++) {
      yield col(c);
    }
  }

  /// Returns an iterable over mutable zero-copy diagonal [Vector] views of
  /// this [Matrix], ordered from upper-right (`offset = -colCount + 1`) to
  /// lower-left (`offset = rowCount - 1`).
  Iterable<Vector<T>> get diagonals sync* {
    if (isEmpty) return;
    for (var d = -colCount + 1; d < rowCount; d++) {
      yield diagonal(offset: d);
    }
  }

  /// Returns an iterable over the entries of this [Matrix] in row-major order.
  Iterable<RowColumnValue<T>> get rowMajor sync* {
    for (var r = 0; r < rowCount; r++) {
      for (var c = 0; c < colCount; c++) {
        yield (row: r, col: c, value: getUnchecked(r, c));
      }
    }
  }

  /// Returns an iterable over the entries of this [Matrix] in column-major
  /// order.
  Iterable<RowColumnValue<T>> get columnMajor sync* {
    for (var c = 0; c < colCount; c++) {
      for (var r = 0; r < rowCount; r++) {
        yield (row: r, col: c, value: getUnchecked(r, c));
      }
    }
  }

  /// Returns an iterable that walks clockwise in a spiral over this [Matrix]
  /// starting at the upper-left corner `(0, 0)`.
  Iterable<RowColumnValue<T>> get spiral sync* {
    if (isEmpty) return;
    var top = 0;
    var left = 0;
    var bottom = rowCount;
    var right = colCount;
    while (top < bottom && left < right) {
      // Top row from left to right.
      for (var c = left; c < right; c++) {
        yield (row: top, col: c, value: getUnchecked(top, c));
      }
      top++;
      // Right column from top to bottom.
      for (var r = top; r < bottom; r++) {
        yield (row: r, col: right - 1, value: getUnchecked(r, right - 1));
      }
      right--;
      // Bottom row from right to left.
      if (top < bottom) {
        for (var c = right - 1; c >= left; c--) {
          yield (row: bottom - 1, col: c, value: getUnchecked(bottom - 1, c));
        }
        bottom--;
      }
      // Left column from bottom to top.
      if (left < right) {
        for (var r = bottom - 1; r >= top; r--) {
          yield (row: r, col: left, value: getUnchecked(r, left));
        }
        left++;
      }
    }
  }

  /// Returns an iterable that walks in anti-diagonal zig-zag order over this
  /// [Matrix] starting at the upper-left corner `(0, 0)`.
  Iterable<RowColumnValue<T>> get zigZag sync* {
    if (isEmpty) return;
    for (var i = 0; i < colCount + rowCount - 1; i++) {
      if (i.isOdd) {
        // Walk down and left.
        for (
          var r = i < colCount ? 0 : i - colCount + 1,
              c = i < colCount ? i : colCount - 1;
          r < rowCount && c >= 0;
          r++, c--
        ) {
          yield (row: r, col: c, value: getUnchecked(r, c));
        }
      } else {
        // Walk up and right.
        for (
          var r = i < rowCount ? i : rowCount - 1,
              c = i < rowCount ? 0 : i - rowCount + 1;
          r >= 0 && c < colCount;
          r--, c++
        ) {
          yield (row: r, col: c, value: getUnchecked(r, c));
        }
      }
    }
  }
}
