import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/src/linear/sparse/sparse_utils.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('checkSparseVectorLength', () {
    test('accepts matching lengths and rejects mismatches', () {
      checkSparseVectorLength(3, 3, 'rowCount');
      check(() => checkSparseVectorLength(3, 2, 'rowCount'))
          .throws<ArgumentError>();
    });
  });

  group('solveMultipleRhs', () {
    test('solves each column independently and validates row count', () {
      final b = Matrix<double>.fromRows([
        [2.0, 4.0],
        [6.0, 8.0],
      ]);
      final x = solveMultipleRhs(
        2,
        b,
        (col) => Vector<double>.generate(col.length, (i) => col[i] / 2.0),
      );
      check(x.rowCount).equals(2);
      check(x.columnCount).equals(2);
      check(x[0][0]).equals(1.0);
      check(x[0][1]).equals(2.0);
      check(x[1][0]).equals(3.0);
      check(x[1][1]).equals(4.0);

      check(() => solveMultipleRhs(3, b, (col) => col)).throws<ArgumentError>();
    });
  });
}
