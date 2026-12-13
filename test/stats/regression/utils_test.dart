import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/src/stats/regression/utils.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('validateRegressionInputs', () {
    test('extracts finite dimensions and float64 response vector', () {
      final x = Matrix<int>.fromRows([
        [1, 2],
        [3, 4],
        [5, 6],
      ], type: DataType.int32);
      final y = Vector<int>.fromList([10, 20, 30], type: DataType.int32);
      final validated = validateRegressionInputs(
        x,
        y,
        requireUnderdeterminedCheck: true,
        hasIntercept: true,
      );
      check(validated.rows).equals(3);
      check(validated.cols).equals(2);
      check(validated.yValues).deepEquals([10.0, 20.0, 30.0]);
    });

    test('rejects empty design matrices and mismatched lengths', () {
      final emptyX = Matrix<double>.fromRows(const []);
      final emptyY = Vector<double>.fromList(const []);
      check(
        () => validateRegressionInputs(
          emptyX,
          emptyY,
          requireUnderdeterminedCheck: false,
          hasIntercept: false,
        ),
      ).throws<ArgumentError>();

      final x = Matrix<double>.fromRows([
        [1.0],
        [2.0],
      ]);
      final badY = Vector<double>.fromList([1.0]);
      check(
        () => validateRegressionInputs(
          x,
          badY,
          requireUnderdeterminedCheck: false,
          hasIntercept: false,
        ),
      ).throws<ArgumentError>();
    });

    test('rejects underdetermined design when required', () {
      final x = Matrix<double>.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
      ]);
      final y = Vector<double>.fromList([1.0, 2.0]);
      check(
        () => validateRegressionInputs(
          x,
          y,
          requireUnderdeterminedCheck: true,
          hasIntercept: true,
        ),
      ).throws<ArgumentError>();
    });

    test('rejects non-finite predictor or response entries', () {
      final badX = Matrix<double>.fromRows([
        [1.0, double.nan],
        [2.0, 3.0],
      ]);
      final goodY = Vector<double>.fromList([1.0, 2.0]);
      check(
        () => validateRegressionInputs(
          badX,
          goodY,
          requireUnderdeterminedCheck: false,
          hasIntercept: false,
        ),
      ).throws<ArgumentError>();

      final goodX = Matrix<double>.fromRows([
        [1.0, 2.0],
        [2.0, 3.0],
      ]);
      final badY = Vector<double>.fromList([1.0, double.infinity]);
      check(
        () => validateRegressionInputs(
          goodX,
          badY,
          requireUnderdeterminedCheck: false,
          hasIntercept: false,
        ),
      ).throws<ArgumentError>();
    });
  });

  group('buildDesignMatrix', () {
    test('prepends intercept column when requested', () {
      final x = Matrix<int>.fromRows([
        [2, 3],
        [4, 5],
      ], type: DataType.int32);
      final withIntercept = buildDesignMatrix(x, intercept: true);
      check(withIntercept.rowCount).equals(2);
      check(withIntercept.columnCount).equals(3);
      check(withIntercept[0].toList()).deepEquals([1.0, 2.0, 3.0]);
      check(withIntercept[1].toList()).deepEquals([1.0, 4.0, 5.0]);

      final withoutIntercept = buildDesignMatrix(x, intercept: false);
      check(withoutIntercept.columnCount).equals(2);
      check(withoutIntercept[0].toList()).deepEquals([2.0, 3.0]);
    });
  });

  group('predictLinearFromDesign', () {
    test('computes linear predictions with and without intercept', () {
      final x = Matrix<double>.fromRows([
        [2.0, 3.0],
        [4.0, 1.0],
      ]);
      final coefIntercept = Vector<double>.fromList([1.0, 2.0, -1.0]);
      final pred1 = predictLinearFromDesign(
        x,
        coefIntercept,
        featureCount: 2,
        hasIntercept: true,
      );
      check(pred1.toList()).deepEquals([2.0, 8.0]);

      final coefNoIntercept = Vector<double>.fromList([2.0, -1.0]);
      final pred2 = predictLinearFromDesign(
        x,
        coefNoIntercept,
        featureCount: 2,
        hasIntercept: false,
      );
      check(pred2.toList()).deepEquals([1.0, 7.0]);
    });

    test('rejects wrong feature count and non-finite inputs', () {
      final xWrongCols = Matrix<double>.fromRows([
        [1.0],
      ]);
      final coef = Vector<double>.fromList([1.0, 2.0]);
      check(
        () => predictLinearFromDesign(
          xWrongCols,
          coef,
          featureCount: 2,
          hasIntercept: false,
        ),
      ).throws<ArgumentError>();

      final xInf = Matrix<double>.fromRows([
        [1.0, double.negativeInfinity],
      ]);
      check(
        () => predictLinearFromDesign(
          xInf,
          coef,
          featureCount: 2,
          hasIntercept: false,
        ),
      ).throws<ArgumentError>();
    });
  });

  group('Cholesky regression helpers', () {
    test(
      'factors SPD matrix, solves system, and computes inverse diagonal',
      () {
        // A = [[4, 2], [2, 5]], det = 16, A^{-1} = [[5/16, -2/16], [-2/16, 4/16]].
        final a = Float64List.fromList([4.0, 2.0, 2.0, 5.0]);
        check(factorWellConditionedCholeskyUpper(a, 2)).isTrue;

        final b = Float64List.fromList([8.0, 14.0]);
        final x = solveCholeskyUpper(a, b, 2);
        check(x[0]).isCloseTo(0.75, 1e-12);
        check(x[1]).isCloseTo(2.5, 1e-12);

        final invDiag = choleskyUpperInverseDiagonal(a, 2);
        check(invDiag[0]).isCloseTo(5.0 / 16.0, 1e-12);
        check(invDiag[1]).isCloseTo(4.0 / 16.0, 1e-12);
      },
    );

    test('rejects singular and ill-conditioned matrices', () {
      final singular = Float64List.fromList([1.0, 1.0, 1.0, 1.0]);
      check(factorWellConditionedCholeskyUpper(singular, 2)).isFalse;

      final illCond = Float64List.fromList([1.0, 0.0, 0.0, 1e-14]);
      check(factorWellConditionedCholeskyUpper(illCond, 2)).isFalse;
    });
  });
}
