// Verify some of the library functions on a normal magic square:
// http://www.ijmttjournal.org/Volume-3/issue-3/IJMTT-V3I3P501.pdf
import 'dart:io';
import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:more/printer.dart';

/// Generates a magic square test matrix.
Matrix<int> magic(int n) {
  if (n.isOdd) {
    final a = (n + 1) ~/ 2;
    final b = n + 1;
    return Matrix.generate(
      n,
      n,
      (r, c) => n * ((r + c + a) % n) + ((r + 2 * c + b) % n) + 1,
      type: DataType.int64,
    );
  } else if (n % 4 == 0) {
    return Matrix.generate(
      n,
      n,
      (r, c) => ((r + 1) ~/ 2) % 2 == ((c + 1) ~/ 2) % 2
          ? n * n - n * r - c
          : n * r + c + 1,
      type: DataType.int64,
    );
  } else {
    final rMat = Matrix<int>.filled(n, n, 0, type: DataType.int64);
    final p = n ~/ 2;
    final k = (n - 2) ~/ 4;
    final a = magic(p);
    for (var j = 0; j < p; j++) {
      for (var i = 0; i < p; i++) {
        final aij = a.get(i, j);
        rMat.set(i, j, aij);
        rMat.set(i, j + p, aij + 2 * p * p);
        rMat.set(i + p, j, aij + 3 * p * p);
        rMat.set(i + p, j + p, aij + p * p);
      }
    }
    for (var i = 0; i < p; i++) {
      for (var j = 0; j < k; j++) {
        final t = rMat.get(i, j);
        rMat.set(i, j, rMat.get(i + p, j));
        rMat.set(i + p, j, t);
      }
      for (var j = n - k + 1; j < n; j++) {
        final t = rMat.get(i, j);
        rMat.set(i, j, rMat.get(i + p, j));
        rMat.set(i + p, j, t);
      }
    }
    var t = rMat.get(k, 0);
    rMat.set(k, 0, rMat.get(k + p, 0));
    rMat.set(k + p, 0, t);
    t = rMat.get(k, k);
    rMat.set(k, k, rMat.get(k + p, k));
    rMat.set(k + p, k, t);
    return rMat;
  }
}

/// Printers for console output.
Printer<int> integerPrinter() => FixedNumberPrinter<int>();

Printer<double> doublePrinter(int precision) =>
    FixedNumberPrinter<double>(precision: precision);

Printer<String> alignPrinter(int width) =>
    const StandardPrinter<String>().padLeft(width);

/// Configuration of output printing.
const int width = 14;
const List<String> columns = [
  'n',
  'trace',
  'max_eig',
  'rank',
  'cond',
  'lu_res',
  'qr_res',
];

void main() {
  final eps = math.pow(2.0, -52.0);

  stdout.writeln(columns.map(alignPrinter(width).print).join());
  stdout.writeln();

  for (var n = 3; n <= 128; n++) {
    final m = magic(n);
    final md = Matrix<double>.generate(
      n,
      n,
      (row, col) => m.get(row, col).toDouble(),
      type: DataType.float64,
    );

    final buffer = <String>[];

    // Order of magic square.
    buffer.add(integerPrinter()(n));

    // Diagonal sum, should be the magic sum, (n^3 + n) / 2.
    {
      final t = m.trace;
      buffer.add(integerPrinter()(t));
      assert(t == (n * n * n + n) ~/ 2, 'invalid magic sum');
    }

    // Maximum eigenvalue of (A + A') / 2, should equal trace.
    {
      final sym = (md + md.transposed).scale(0.5);
      final e = sym.eigenvalue;
      final maxEig = e.realEigenvalues[e.realEigenvalues.length - 1];
      buffer.add(doublePrinter(3)(maxEig));
      assert((maxEig - m.trace).abs() < 0.0001, 'invalid eigenvalue');
    }

    // Linear algebraic rank, should equal n if n is odd, be less than n if n
    // is even.
    {
      final r = m.rank;
      buffer.add(integerPrinter()(r));
      assert(
        n % 4 == 0
            ? r == 3
            : n.isOdd
            ? r == n
            : r == (n ~/ 2) + 2,
        'invalid rank',
      );
    }

    // L_2 condition number, ratio of singular values.
    {
      final c = m.conditionNumber;
      final cn = c < 1 / eps ? c : double.infinity;
      buffer.add(doublePrinter(3)(cn));
      assert(
        n == 3
            ? cn.round() == 4
            : n.isOdd
            ? cn.round() == n
            : cn == double.infinity,
      );
    }

    // Test of LU factorization, norm1(L*U-A(p,:))/(n*eps).
    {
      final lu = md.lu;
      final l = lu.l;
      final u = lu.u;
      final p = lu.pivot;
      final pa = Matrix<double>.generate(
        n,
        n,
        (r, c) => md.get(p[r], c),
        type: DataType.float64,
      );
      final r = l * u - pa;
      final res = r.norm1 / (n * eps);
      buffer.add(doublePrinter(3)(res));
      assert(r.normFrobenius < 1e-8, 'inaccurate LU factorization');
    }

    // Test of QR factorization, norm1(Q*R-A)/(n*eps).
    {
      final qr = md.qr;
      final q = qr.q;
      final r = qr.r;
      final qrDiff = q * r - md;
      final res = qrDiff.norm1 / (n * eps);
      buffer.add(doublePrinter(3)(res));
      assert(qrDiff.normFrobenius < 1e-8, 'inaccurate QR factorization');
    }

    // Trace of inverse, should be the inverse of the magic sum.
    if (n.isOdd) {
      final inv = md.lu.solve(
        Matrix<double>.identity(n, type: DataType.float64),
      );
      final t = 1 / inv.trace;
      assert(t.round() == (n * n * n + n) ~/ 2, 'invalid inverse magic sum');
    }

    stdout.writeln(buffer.map(alignPrinter(width).print).join());
  }

  // Real Schur decomposition, generalized eigenvalues, and sparse eigen/SVD.
  stdout.writeln('\n--- Spectral & Sparse Matrix Decompositions ---');

  // 1. Real Schur decomposition A = Q * T * Q^T of the 5x5 magic square.
  final raw5 = magic(5);
  final m5 = Matrix<double>.generate(
    5,
    5,
    (r, c) => raw5.get(r, c).toDouble(),
    type: DataType.float64,
  );
  final schur = m5.schur;
  final schurRes = (schur.q * schur.t * schur.q.transposed - m5).normFrobenius;
  assert(schurRes < 1e-10, 'inaccurate Schur decomposition');
  stdout.writeln(
    'Schur(magic(5)): ||Q T Q^T - A||_F = ${schurRes.toStringAsExponential(2)}, '
    'eigenvalues = ${schur.eigenvalues.map((e) => e.toString()).join(', ')}',
  );

  // 2. Generalized eigenvalue problem A * v = lambda * B * v with SPD B.
  final sym5 = (m5 + m5.transposed).scale(0.5);
  final spdB = Matrix<double>.generate(
    5,
    5,
    (r, c) => r == c ? 2.0 : ((r - c).abs() == 1 ? -0.5 : 0.0),
    type: DataType.float64,
  );
  final geig = sym5.generalizedEigenvalue(spdB);
  assert(geig.isSymmetricDefinite, 'expected SPD reduction');
  final geigV = Matrix<double>.generate(
    5,
    5,
    (r, c) => geig.eigenvectors.get(r, c).a.toDouble(),
    type: DataType.float64,
  );
  final geigLambda = Matrix<double>.generate(
    5,
    5,
    (r, c) => r == c ? geig.eigenvalues[r].a.toDouble() : 0.0,
    type: DataType.float64,
  );
  final geigRes = (sym5 * geigV - spdB * geigV * geigLambda).normFrobenius;
  assert(geigRes < 1e-10, 'inaccurate generalized eigenvalue decomposition');
  stdout.writeln(
    'Generalized eigenvalues (sym(magic(5)), tridiag B): '
    '${geig.eigenvalues.map((e) => e.a.toStringAsFixed(3)).join(', ')} '
    '(||A V - B V Λ||_F = ${geigRes.toStringAsExponential(2)})',
  );

  // 3. Matrix-free sparseEigen & truncatedSvd on a 30x30 1D discrete Laplacian.
  const sparseSize = 30;
  final laplacianEntries = <(int, int, double)>[
    for (var i = 0; i < sparseSize; i++) ...[
      (i, i, 2.0),
      if (i > 0) (i, i - 1, -1.0),
      if (i + 1 < sparseSize) (i, i + 1, -1.0),
    ],
  ];
  final laplacian = CsrMatrix<double>.fromEntries(
    sparseSize,
    sparseSize,
    laplacianEntries,
    type: DataType.float64,
  );
  final exactTopEig =
      2.0 - 2.0 * math.cos(sparseSize * math.pi / (sparseSize + 1));
  final topEigs = sparseEigen(laplacian, count: 3, symmetric: true);
  assert(topEigs.converged, 'sparseEigen did not converge');
  assert(
    (topEigs.eigenvalues.first.a - exactTopEig).abs() < 1e-8,
    'inaccurate largest Laplacian eigenvalue',
  );
  stdout.writeln(
    'Sparse eigen (30x30 Laplacian, count=3): '
    '${topEigs.eigenvalues.map((e) => e.a.toStringAsFixed(5)).join(', ')}',
  );

  final topSvd = truncatedSvd(laplacian, count: 3);
  assert(topSvd.converged, 'truncatedSvd did not converge');
  assert(
    (topSvd.s[0] - exactTopEig).abs() < 1e-8,
    'inaccurate largest Laplacian singular value',
  );
  stdout.writeln(
    'Truncated SVD (30x30 Laplacian, count=3): '
    '${topSvd.s.toList().map((s) => s.toStringAsFixed(5)).join(', ')}',
  );
}
