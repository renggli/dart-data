import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void _checkTraversal(
  Matrix<String> matrix,
  Iterable<RowColumnValue<String>> actual,
  List<String> expectedCoords,
) {
  final list = actual.toList();
  check(list.length).equals(expectedCoords.length);
  for (var i = 0; i < list.length; i++) {
    final entry = list[i];
    final expected = '${entry.row},${entry.column}';
    check(expected).equals(expectedCoords[i]);
    check(entry.value).equals(matrix.get(entry.row, entry.column));
    check(entry.value).equals(expected);
  }
}

void main() {
  group('IterableMatrixExtension.rows', () {
    test('iterates over rectangular matrix rows as mutable views', () {
      final matrix = Matrix<String>.generate(
        3,
        4,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      final rows = matrix.rows.toList();
      check(rows.length).equals(3);
      for (var r = 0; r < matrix.rowCount; r++) {
        check(rows[r].length).equals(4);
        check(rows[r].type).equals(DataType.string);
        check(rows[r].toList())
            .deepEquals([for (var c = 0; c < matrix.columnCount; c++) '$r,$c']);
      }

      rows[1][2] = 'updated';
      check(matrix.get(1, 2)).equals('updated');
    });

    test('handles empty and transposed matrices', () {
      check(Matrix<int>.filled(0, 0, 0).rows).isEmpty;
      check(Matrix<int>.filled(0, 3, 0).rows).isEmpty;
      check(Matrix<int>.filled(3, 0, 0).rows.length).equals(3);

      final matrix = Matrix<int>.fromRows([
        [1, 2, 3],
        [4, 5, 6],
      ]);
      final transRows = matrix.transposed.rows.map((r) => r.toList()).toList();
      check(transRows).deepEquals([
        [1, 4],
        [2, 5],
        [3, 6],
      ]);
    });
  });

  group('IterableMatrixExtension.columns', () {
    test('iterates over rectangular matrix columns as mutable views', () {
      final matrix = Matrix<String>.generate(
        3,
        4,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      final cols = matrix.columns.toList();
      check(cols.length).equals(4);
      for (var c = 0; c < matrix.columnCount; c++) {
        check(cols[c].length).equals(3);
        check(cols[c].type).equals(DataType.string);
        check(cols[c].toList())
            .deepEquals([for (var r = 0; r < matrix.rowCount; r++) '$r,$c']);
      }

      cols[2][1] = 'updated';
      check(matrix.get(1, 2)).equals('updated');
    });

    test('handles empty and transposed matrices', () {
      check(Matrix<int>.filled(0, 0, 0).columns).isEmpty;
      check(Matrix<int>.filled(3, 0, 0).columns).isEmpty;
      check(Matrix<int>.filled(0, 3, 0).columns.length).equals(3);

      final matrix = Matrix<int>.fromRows([
        [1, 2, 3],
        [4, 5, 6],
      ]);
      final transCols = matrix.transposed.columns
          .map((c) => c.toList())
          .toList();
      check(transCols).deepEquals([
        [1, 2, 3],
        [4, 5, 6],
      ]);
    });
  });

  group('IterableMatrixExtension.diagonals and Matrix.diagonal', () {
    test('iterates over all diagonals of square and rectangular matrices', () {
      final rect = Matrix<String>.generate(
        3,
        4,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      final rectDiags = rect.diagonals.map((d) => d.toList()).toList();
      check(rectDiags).deepEquals([
        ['0,3'],
        ['0,2', '1,3'],
        ['0,1', '1,2', '2,3'],
        ['0,0', '1,1', '2,2'],
        ['1,0', '2,1'],
        ['2,0'],
      ]);

      final tall = Matrix<String>.generate(
        4,
        2,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      check(tall.diagonals.map((d) => d.toList()).toList()).deepEquals([
        ['0,1'],
        ['0,0', '1,1'],
        ['1,0', '2,1'],
        ['2,0', '3,1'],
        ['3,0'],
      ]);
    });

    test('diagonal views with offsets are mutable and check bounds', () {
      final matrix = Matrix<int>.fromRows([
        [1, 2, 3],
        [4, 5, 6],
        [7, 8, 9],
      ]);
      check(matrix.diagonal(offset: -2).toList()).deepEquals([3]);
      check(matrix.diagonal(offset: -1).toList()).deepEquals([2, 6]);
      check(matrix.diagonal().toList()).deepEquals([1, 5, 9]);
      check(matrix.diagonal(offset: 1).toList()).deepEquals([4, 8]);
      check(matrix.diagonal(offset: 2).toList()).deepEquals([7]);

      final upper = matrix.diagonal(offset: -1);
      upper[1] = 99;
      check(matrix.get(1, 2)).equals(99);

      check(() => matrix.diagonal(offset: -3)).throws<RangeError>();
      check(() => matrix.diagonal(offset: 3)).throws<RangeError>();
    });

    test('handles empty matrices cleanly', () {
      check(Matrix<int>.filled(0, 0, 0).diagonals).isEmpty;
      check(Matrix<int>.filled(0, 3, 0).diagonals).isEmpty;
      check(Matrix<int>.filled(3, 0, 0).diagonals).isEmpty;
      check(Matrix<int>.filled(0, 0, 0).diagonal().isEmpty).isTrue;
      check(() => Matrix<int>.filled(0, 0, 0).diagonal(offset: 1))
          .throws<RangeError>();
    });
  });

  group('IterableMatrixExtension.rowMajor and columnMajor', () {
    test('traverses elements with coordinates in row and column order', () {
      final matrix = Matrix<String>.generate(
        2,
        3,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(matrix, matrix.rowMajor, [
        '0,0',
        '0,1',
        '0,2',
        '1,0',
        '1,1',
        '1,2',
      ]);
      _checkTraversal(matrix, matrix.columnMajor, [
        '0,0',
        '1,0',
        '0,1',
        '1,1',
        '0,2',
        '1,2',
      ]);
    });

    test('handles empty matrices and transposed views', () {
      check(Matrix<int>.filled(0, 0, 0).rowMajor).isEmpty;
      check(Matrix<int>.filled(0, 3, 0).columnMajor).isEmpty;
      check(Matrix<int>.filled(3, 0, 0).rowMajor).isEmpty;

      final matrix = Matrix<int>.fromRows([
        [1, 2, 3],
        [4, 5, 6],
      ]);
      final trans = matrix.transposed;
      final coords = trans.rowMajor
          .map((e) => (e.row, e.column, e.value))
          .toList();
      check(coords).deepEquals([
        (0, 0, 1),
        (0, 1, 4),
        (1, 0, 2),
        (1, 1, 5),
        (2, 0, 3),
        (2, 1, 6),
      ]);
    });
  });

  group('IterableMatrixExtension.spiral', () {
    test('walks empty, 1D, rectangular, and square matrices clockwise', () {
      check(Matrix<int>.filled(0, 0, 0).spiral).isEmpty;
      check(Matrix<int>.filled(0, 3, 0).spiral).isEmpty;
      check(Matrix<int>.filled(3, 0, 0).spiral).isEmpty;

      final m1x1 = Matrix<String>.generate(
        1,
        1,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m1x1, m1x1.spiral, ['0,0']);

      final m1x4 = Matrix<String>.generate(
        1,
        4,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m1x4, m1x4.spiral, ['0,0', '0,1', '0,2', '0,3']);

      final m4x1 = Matrix<String>.generate(
        4,
        1,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m4x1, m4x1.spiral, ['0,0', '1,0', '2,0', '3,0']);

      final m3x2 = Matrix<String>.generate(
        3,
        2,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m3x2, m3x2.spiral, [
        '0,0',
        '0,1',
        '1,1',
        '2,1',
        '2,0',
        '1,0',
      ]);

      final m2x3 = Matrix<String>.generate(
        2,
        3,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m2x3, m2x3.spiral, [
        '0,0',
        '0,1',
        '0,2',
        '1,2',
        '1,1',
        '1,0',
      ]);

      final m3x3 = Matrix<String>.generate(
        3,
        3,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m3x3, m3x3.spiral, [
        '0,0',
        '0,1',
        '0,2',
        '1,2',
        '2,2',
        '2,1',
        '2,0',
        '1,0',
        '1,1',
      ]);
    });
  });

  group('IterableMatrixExtension.zigZag', () {
    test('walks empty, 1D, rectangular, and square matrices in zig-zag', () {
      check(Matrix<int>.filled(0, 0, 0).zigZag).isEmpty;
      check(Matrix<int>.filled(0, 3, 0).zigZag).isEmpty;
      check(Matrix<int>.filled(3, 0, 0).zigZag).isEmpty;

      final m1x1 = Matrix<String>.generate(
        1,
        1,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m1x1, m1x1.zigZag, ['0,0']);

      final m1x4 = Matrix<String>.generate(
        1,
        4,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m1x4, m1x4.zigZag, ['0,0', '0,1', '0,2', '0,3']);

      final m4x1 = Matrix<String>.generate(
        4,
        1,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m4x1, m4x1.zigZag, ['0,0', '1,0', '2,0', '3,0']);

      final m3x4 = Matrix<String>.generate(
        3,
        4,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m3x4, m3x4.zigZag, [
        '0,0',
        '0,1',
        '1,0',
        '2,0',
        '1,1',
        '0,2',
        '0,3',
        '1,2',
        '2,1',
        '2,2',
        '1,3',
        '2,3',
      ]);

      final m3x3 = Matrix<String>.generate(
        3,
        3,
        (r, c) => '$r,$c',
        type: DataType.string,
      );
      _checkTraversal(m3x3, m3x3.zigZag, [
        '0,0',
        '0,1',
        '1,0',
        '2,0',
        '1,1',
        '0,2',
        '1,2',
        '2,1',
        '2,2',
      ]);
    });
  });

  group('IterableMatrixExtension with Float64Matrix and Float32Matrix', () {
    test('supports rows, columns, diagonals, and offset diagonal', () {
      final f64 = Float64Matrix.fromRows([
        [1.0, 2.0, 3.0],
        [4.0, 5.0, 6.0],
      ]);
      check(f64.rows.map((r) => r.toList()).toList()).deepEquals([
        [1.0, 2.0, 3.0],
        [4.0, 5.0, 6.0],
      ]);
      check(f64.columns.map((c) => c.toList()).toList()).deepEquals([
        [1.0, 4.0],
        [2.0, 5.0],
        [3.0, 6.0],
      ]);
      check(f64.diagonal(offset: -1)).isA<Float64Vector>();
      check(f64.diagonal(offset: -1).toList()).deepEquals([2.0, 6.0]);
      check(f64.rowMajor.map((e) => e.value).toList())
          .deepEquals([1.0, 2.0, 3.0, 4.0, 5.0, 6.0]);

      final f32 = Float32Matrix.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
      ]);
      check(f32.diagonal(offset: 1)).isA<Float32Vector>();
      check(f32.diagonal(offset: 1).toList()).deepEquals([3.0]);
      check(f32.diagonals.map((d) => d.toList()).toList()).deepEquals([
        [2.0],
        [1.0, 4.0],
        [3.0],
      ]);
      check(f32.spiral.map((e) => e.value).toList())
          .deepEquals([1.0, 2.0, 4.0, 3.0]);
      check(f32.zigZag.map((e) => e.value).toList())
          .deepEquals([1.0, 2.0, 3.0, 4.0]);
    });
  });
}
