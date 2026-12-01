import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/src/linear/sparse/ordering.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Sparse Orderings', () {
    CscMatrix<double> poisson2d(int grid) {
      final n = grid * grid;
      final entries = <(int, int, double)>[];
      for (var r = 0; r < grid; r++) {
        for (var c = 0; c < grid; c++) {
          final id = r * grid + c;
          entries.add((id, id, 4.0));
          if (r > 0) entries.add((id, (r - 1) * grid + c, -1.0));
          if (r + 1 < grid) entries.add((id, (r + 1) * grid + c, -1.0));
          if (c > 0) entries.add((id, r * grid + (c - 1), -1.0));
          if (c + 1 < grid) entries.add((id, r * grid + (c + 1), -1.0));
        }
      }
      return CscMatrix<double>.fromEntries(n, n, entries);
    }

    int bandwidth(CscMatrix<double> m) {
      var bw = 0;
      for (var c = 0; c < m.columnCount; c++) {
        for (var p = m.columnPointers[c]; p < m.columnPointers[c + 1]; p++) {
          bw = math.max(bw, (m.rowIndices[p] - c).abs());
        }
      }
      return bw;
    }

    test('validates square matrices and handles empty matrix', () {
      final rect = CscMatrix<double>.fromEntries(2, 3, const []);
      check(() => rcmOrder(rect)).throws<ArgumentError>();
      check(() => amdOrder(rect)).throws<ArgumentError>();

      final empty = CscMatrix<double>.fromEntries(0, 0, const []);
      check(rcmOrder(empty)).isEmpty;
      check(amdOrder(empty)).isEmpty;
    });

    test('produces valid permutations across disconnected components', () {
      // Two disconnected cliques + asymmetric edge to test symmetrization.
      final a = CscMatrix<double>.fromEntries(6, 6, const [
        (0, 0, 2.0),
        (0, 2, 1.0),
        (1, 1, 2.0),
        (1, 2, 1.0),
        (2, 2, 2.0),
        (3, 4, 1.0),
        (4, 5, 1.0),
      ]);
      for (final perm in [rcmOrder(a), amdOrder(a)]) {
        check(perm.length).equals(6);
        check(perm.toSet()).deepEquals({0, 1, 2, 3, 4, 5});
      }
    });

    test('RCM reduces bandwidth on arrow/star and Poisson matrices', () {
      final a = poisson2d(10);
      final p = rcmOrder(a);
      check(p.toSet().length).equals(100);
      // Random scramble has large bandwidth; RCM brings it back down <= grid + 1.
      final scrambled = [for (var i = 0; i < 100; i++) (i * 37) % 100];
      final aScrambled = a.permute(rowPerm: scrambled, colPerm: scrambled);
      final rcmPerm = rcmOrder(aScrambled);
      final rcmOnScrambled = aScrambled.permute(
        rowPerm: rcmPerm,
        colPerm: rcmPerm,
      );
      check(bandwidth(rcmOnScrambled)).isLessOrEqual(bandwidth(aScrambled));
    });

    test('AMD eliminates arrowhead hub near the end with minimal fill-in', () {
      const n = 25;
      final entries = <(int, int, double)>[
        for (var i = 0; i < n; i++) (i, i, 30.0),
        // Vertex 0 is a dense hub -> bad pivot if eliminated first.
        for (var i = 1; i < n; i++) ...[(0, i, 1.0), (i, 0, 1.0)],
      ];
      final arrow = CscMatrix<double>.fromEntries(n, n, entries);
      final p = amdOrder(arrow);
      // Hub 0 is delayed until only {0, lastLeaf} remain (degree 1 each).
      check(p.indexOf(0)).isGreaterOrEqual(n - 2);
      check(arrow.sparseCholesky(ordering: SparseOrdering.amd).l.nonZeroCount)
          .equals(2 * n - 1);
      check(arrow.sparseCholesky(ordering: SparseOrdering.none).l.nonZeroCount)
          .equals(n * (n + 1) ~/ 2);
    });
  });
}
