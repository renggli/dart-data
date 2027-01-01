/// Performance benchmarks for dense and sparse linear algebra routines.
///
/// Measures throughput of dense matrix decompositions ([LuDecomposition],
/// [QrDecomposition], [MatrixFunctionsExtension.expm]), single-precision
/// [Float32Matrix] multiplications, sparse CSR SpMM (`operator *`), fill-reducing
/// sparse direct solvers ([SparseCholeskyDecomposition], [SparseLuDecomposition]), and preconditioned
/// Krylov solvers (`solveIterative`).
library;

import 'dart:math' as math;

import 'package:data/linear.dart';

import 'benchmark_suite.dart';

/// Dense and sparse linear algebra benchmark suite.
final BenchmarkSuite linearSuite = BenchmarkSuite(
  name: 'linear',
  title: 'Linear Algebra (Dense, Sparse & Krylov) Benchmark',
  description: 'Evaluates dense LU/QR/expm, Float32Matrix, sparse SpMM, SparseCholeskyDecomposition, SparseLuDecomposition, and preconditioned Krylov solvers.',
  buildSpecs: _buildSpecs,
);

List<BenchmarkSpec> _buildSpecs() {
  final rng = math.Random(42);

  final denseA128 = Matrix<double>.generate(
    128,
    128,
    (r, c) => r == c ? 100.0 : rng.nextDouble(),
  );
  final f32A128 = Float32Matrix.generate(128, 128, (r, c) => rng.nextDouble());
  final f32B128 = Float32Matrix.generate(128, 128, (r, c) => rng.nextDouble());
  final expmMat32 = Matrix<double>.generate(
    32,
    32,
    (r, c) => (rng.nextDouble() - 0.5) * 0.25,
  );

  // 20x20 5-point 2D Poisson grid (n = 400).
  const gridSpd = 20;
  const nSpd = gridSpd * gridSpd;
  final spdEntries = <(int, int, double)>[];
  for (var y = 0; y < gridSpd; y++) {
    for (var x = 0; x < gridSpd; x++) {
      final idx = y * gridSpd + x;
      spdEntries.add((idx, idx, 4.0));
      if (x + 1 < gridSpd) spdEntries.add((idx, idx + 1, -1.0));
      if (x > 0) spdEntries.add((idx, idx - 1, -1.0));
      if (y + 1 < gridSpd) spdEntries.add((idx, idx + gridSpd, -1.0));
      if (y > 0) spdEntries.add((idx, idx - gridSpd, -1.0));
    }
  }
  final csrSpd = CsrMatrix<double>.fromEntries(nSpd, nSpd, spdEntries);
  final cscSpd = csrSpd.toCsc();
  final bSpd = Vector<double>.generate(nSpd, (i) => (i % 7 + 1).toDouble());
  final ic0 = IncompleteCholeskyPreconditioner(csrSpd);

  // 15x15 nonsymmetric convection-diffusion grid (n = 225).
  const gridNs = 15;
  const nNs = gridNs * gridNs;
  final nsEntries = <(int, int, double)>[];
  for (var y = 0; y < gridNs; y++) {
    for (var x = 0; x < gridNs; x++) {
      final idx = y * gridNs + x;
      nsEntries.add((idx, idx, 5.0));
      if (x + 1 < gridNs) nsEntries.add((idx, idx + 1, -1.5));
      if (x > 0) nsEntries.add((idx, idx - 1, -0.5));
      if (y + 1 < gridNs) nsEntries.add((idx, idx + gridNs, -1.2));
      if (y > 0) nsEntries.add((idx, idx - gridNs, -0.8));
    }
  }
  final csrNs = CsrMatrix<double>.fromEntries(nNs, nNs, nsEntries);
  final cscNs = csrNs.toCsc();
  final bNs = Vector<double>.generate(nNs, (i) => (i % 5 + 1).toDouble());
  final ilu0 = IncompleteLuPreconditioner(csrNs);

  return [
    BenchmarkSpec(
      name: 'LuDecomposition (128x128)',
      category: 'Dense Decompositions',
      runs: 15,
      action: () => denseA128.lu,
    ),
    BenchmarkSpec(
      name: 'QrDecomposition (128x128)',
      category: 'Dense Decompositions',
      runs: 15,
      action: () => denseA128.qr,
    ),
    BenchmarkSpec(
      name: 'Matrix.expm (32x32)',
      category: 'Dense Decompositions',
      runs: 15,
      action: expmMat32.expm,
    ),
    BenchmarkSpec(
      name: 'Float32Matrix.matrixMultiply (128x128)',
      category: 'Dense Arithmetic',
      runs: 20,
      action: () => f32A128 * f32B128,
    ),
    BenchmarkSpec(
      name: 'CsrMatrix * CsrMatrix (n=400, 5-pt)',
      category: 'Sparse Solvers & Ops',
      runs: 15,
      action: () => csrSpd * csrSpd,
    ),
    BenchmarkSpec(
      name: 'SparseCholeskyDecomposition factor+solve (AMD, n=400)',
      category: 'Sparse Solvers & Ops',
      runs: 15,
      action: () => SparseCholeskyDecomposition(
        cscSpd,
        ordering: SparseOrdering.amd,
      ).solveVector(bSpd),
    ),
    BenchmarkSpec(
      name: 'SparseLuDecomposition factor+solve (AMD, n=225)',
      category: 'Sparse Solvers & Ops',
      runs: 15,
      action: () => SparseLuDecomposition(
        cscNs,
        ordering: SparseOrdering.amd,
      ).solveVector(bNs),
    ),
    BenchmarkSpec(
      name: 'CG unpreconditioned (n=400)',
      category: 'Iterative Krylov',
      runs: 15,
      action: () => solveIterative(csrSpd, bSpd),
    ),
    BenchmarkSpec(
      name: 'CG + IC(0) preconditioner (n=400)',
      category: 'Iterative Krylov',
      runs: 15,
      action: () => solveIterative(csrSpd, bSpd, preconditioner: ic0),
    ),
    BenchmarkSpec(
      name: 'BiCGSTAB + ILU(0) preconditioner (n=225)',
      category: 'Iterative Krylov',
      runs: 15,
      action: () => solveIterative(
        csrNs,
        bNs,
        method: IterativeMethod.biCgStab,
        preconditioner: ilu0,
      ),
    ),
  ];
}
