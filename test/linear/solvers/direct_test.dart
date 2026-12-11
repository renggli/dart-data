import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/linear.dart';
import 'package:data/src/linear/solvers/direct.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Direct linear solvers', () {
    test('solveDirect square system', () {
      final a = Matrix<double>.fromRows([
        [2.0, 1.0],
        [1.0, 3.0],
      ]);
      final b = Matrix<double>.fromRows([
        [4.0],
        [7.0],
      ]);
      final x = solveDirect(a, b);
      check(x.rowCount).equals(2);
      check(x.columnCount).equals(1);
      check(x.get(0, 0)).isCloseTo(1.0, 1e-10);
      check(x.get(1, 0)).isCloseTo(2.0, 1e-10);
    });

    test('solveRref with Fraction exact arithmetic', () {
      final a = Matrix<Fraction>.fromRows([
        [Fraction(1), Fraction(2)],
        [Fraction(3), Fraction(4)],
      ]);
      final b = Matrix<Fraction>.fromRows([
        [Fraction(5)],
        [Fraction(11)],
      ]);
      final x = solveRref(a, b);
      check(x.get(0, 0)).equals(Fraction(1));
      check(x.get(1, 0)).equals(Fraction(2));

      // Row swap during Gauss-Jordan elimination when leading pivot is zero
      final swappedA = Matrix<Fraction>.fromRows([
        [Fraction(0), Fraction(1)],
        [Fraction(1), Fraction(0)],
      ]);
      final swappedB = Matrix<Fraction>.fromRows([
        [Fraction(7)],
        [Fraction(3)],
      ]);
      final swappedX = solveRref(swappedA, swappedB);
      check(swappedX.get(0, 0)).equals(Fraction(3));
      check(swappedX.get(1, 0)).equals(Fraction(7));
    });

    test('solveUnderdeterminedMatrix finds minimum norm solution', () {
      final a = Matrix<double>.fromRows([
        [1.0, 1.0, 1.0],
      ]);
      final b = Matrix<double>.fromRows([
        [3.0],
      ]);
      final x = solveUnderdeterminedMatrix(a, b);
      check(x.rowCount).equals(3);
      check(x.columnCount).equals(1);
      check(x.get(0, 0)).isCloseTo(1.0, 1e-10);
      check(x.get(1, 0)).isCloseTo(1.0, 1e-10);
      check(x.get(2, 0)).isCloseTo(1.0, 1e-10);
    });

    test('solveDirect handles 0-col, 0-row, and m x 0 consistent/inconsistent systems', () {
      final empty = Matrix<double>.filled(0, 0, 0.0);
      check(solveDirect(empty, empty).rowCount).equals(0);

      final zeroCols = Matrix<double>.filled(2, 0, 0.0);
      final zeroRhs = Matrix<double>.filled(2, 2, 0.0);
      final sol = solveDirect(zeroCols, zeroRhs);
      check(sol.rowCount).equals(0);
      check(sol.columnCount).equals(2);

      final nonZeroRhs = Matrix<double>.fromRows([
        [0.0],
        [1.0],
      ]);
      check(() => solveDirect(zeroCols, nonZeroRhs)).throws<StateError>();

      final emptyColRhs = Matrix<double>.filled(2, 0, 0.0);
      final sq2 = Matrix<double>.identity(2);
      final emptyColSol = solveDirect(sq2, emptyColRhs);
      check(emptyColSol.rowCount).equals(2);
      check(emptyColSol.columnCount).equals(0);
    });

    test('solveDirect float32 square system preserves float32 type', () {
      final a = Matrix<double>.fromRows([
        [2.0, 1.0],
        [1.0, 3.0],
      ], type: DataType.float32);
      final b = Matrix<double>.fromRows([
        [4.0],
        [7.0],
      ], type: DataType.float32);
      final x = solveDirect(a, b);
      check(x.type).equals(DataType.float32);
      check(x.get(0, 0)).isCloseTo(1.0, 1e-4);
      check(x.get(1, 0)).isCloseTo(2.0, 1e-4);
    });

    test('solveDirect float32 least-squares system preserves float32 type', () {
      final a = Matrix<double>.fromRows([
        [1.0, 1.0],
        [1.0, 2.0],
        [1.0, 3.0],
      ], type: DataType.float32);
      final b = Matrix<double>.fromRows([
        [6.0],
        [0.0],
        [0.0],
      ], type: DataType.float32);
      final x = solveDirect(a, b);
      check(x.type).equals(DataType.float32);
      check(x.get(0, 0)).isCloseTo(8.0, 1e-4);
      check(x.get(1, 0)).isCloseTo(-3.0, 1e-4);
    });

    test('solveDirect complex square system preserves complex type', () {
      final a = Matrix<Complex>.fromRows([
        [const Complex(2, 1), Complex.one],
        [Complex.one, const Complex(3, -1)],
      ], type: DataType.complex);
      final b = Matrix<Complex>.fromRows([
        [const Complex(3, 1)],
        [const Complex(4, -1)],
      ], type: DataType.complex);
      final x = solveDirect(a, b);
      check(x.type).equals(DataType.complex);
      check(x.get(0, 0).a).isCloseTo(1.0, 1e-10);
      check(x.get(0, 0).b).isCloseTo(0.0, 1e-10);
      check(x.get(1, 0).a).isCloseTo(1.0, 1e-10);
      check(x.get(1, 0).b).isCloseTo(0.0, 1e-10);
    });

    test('solveDirect handles overdetermined and non-contiguous complex/float32 matrices', () {
      final aOverC = Matrix<Complex>.fromRows([
        [Complex.one, Complex.zero],
        [Complex.zero, Complex.one],
        [Complex.one, Complex.one],
      ], type: DataType.complex);
      final bOverC = Matrix<Complex>.fromRows([
        [const Complex(1, 1)],
        [const Complex(2, -1)],
        [const Complex(3, 0)],
      ], type: DataType.complex);
      final xOverC = solveDirect(aOverC, bOverC);
      check(xOverC.get(0, 0).a).isCloseTo(1.0, 1e-9);
      check(xOverC.get(1, 0).a).isCloseTo(2.0, 1e-9);

      final aF32T = Matrix<double>.fromRows([
        [2.0, 1.0],
        [1.0, 3.0],
      ], type: DataType.float32).transposed;
      final bF32T = Matrix<double>.fromRows([
        [4.0, 7.0],
      ], type: DataType.float32).transposed;
      final xF32 = solveDirect(aF32T, bF32T);
      check(xF32.get(0, 0)).isCloseTo(1.0, 1e-4);
      check(xF32.get(1, 0)).isCloseTo(2.0, 1e-4);

      final aCT = Matrix<Complex>.fromRows([
        [const Complex(2, 1), Complex.one],
        [Complex.one, const Complex(3, -1)],
      ], type: DataType.complex).transposed;
      final bCT = Matrix<Complex>.fromRows([
        [const Complex(3, 1), const Complex(4, -1)],
      ], type: DataType.complex).transposed;
      final xCT = solveDirect(aCT, bCT);
      check(xCT.get(0, 0).a).isCloseTo(1.0, 1e-9);
      check(xCT.get(1, 0).a).isCloseTo(1.0, 1e-9);

      final prevMode = AccelerationManager.mode;
      try {
        AccelerationManager.mode = AccelerationMode.dart;
        final aOverD = Matrix<double>.fromRows([
          [1.0, 1.0],
          [1.0, 2.0],
          [1.0, 3.0],
        ], type: DataType.float64);
        final bOverD = Matrix<double>.fromRows([
          [6.0],
          [0.0],
          [0.0],
        ], type: DataType.float64);
        final xOverD = solveDirect(aOverD, bOverD);
        check(xOverD.get(0, 0)).isCloseTo(8.0, 1e-9);
        check(xOverD.get(1, 0)).isCloseTo(-3.0, 1e-9);
      } finally {
        AccelerationManager.mode = prevMode;
      }
    });
  });
}
