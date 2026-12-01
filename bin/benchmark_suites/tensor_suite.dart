/// Performance benchmarks for N-dimensional tensors and unboxed
/// [Float64Tensor] kernels.
library;

import 'dart:math' as math;

import 'package:data/tensor.dart';

import 'benchmark_suite.dart';

/// Tensor creation, elementwise math, reductions, indexing, and matrixMultiply suite.
final BenchmarkSuite tensorSuite = BenchmarkSuite(
  name: 'tensor',
  title: 'Tensor & Float64Tensor Benchmark',
  description: 'Evaluates Float64Tensor Vforce transcendentals, clamping, scalar/axis reductions, batched BLAS matrixMultiply, conditional select, gather, take, sort, and cumulativeSum.',
  compareModes: true,
  buildSpecs: _buildSpecs,
);

List<BenchmarkSpec> _buildSpecs() {
  final rng = math.Random(42);
  const vecLen = 65536;
  final a = Float64Tensor.fromIterable(
    List<double>.generate(vecLen, (_) => 0.1 + rng.nextDouble() * 3.0),
  );
  final b = Float64Tensor.fromIterable(
    List<double>.generate(vecLen, (_) => 0.5 + rng.nextDouble() * 2.0),
  );
  final cond = Tensor<bool>.fromIterable(
    List<bool>.generate(vecLen, (i) => i.isEven),
  );

  final matA = Float64Tensor.fromIterable(
    List<double>.generate(128 * 128, (_) => rng.nextDouble() - 0.5),
    shape: const [128, 128],
  );
  final matB = Float64Tensor.fromIterable(
    List<double>.generate(128 * 128, (_) => rng.nextDouble() - 0.5),
    shape: const [128, 128],
  );

  final batchA = Float64Tensor.fromIterable(
    List<double>.generate(8 * 48 * 48, (_) => rng.nextDouble() - 0.5),
    shape: const [8, 48, 48],
  );
  final batchB = Float64Tensor.fromIterable(
    List<double>.generate(8 * 48 * 48, (_) => rng.nextDouble() - 0.5),
    shape: const [8, 48, 48],
  );

  final gatherSrc = Tensor<double>.fromIterable(
    List<double>.generate(64 * 256, (_) => rng.nextDouble()),
    shape: const [64, 256],
  );
  final gatherIdx = Tensor<int>.fromIterable(
    List<int>.generate(64 * 64, (i) => (i * 17) % 256),
    shape: const [64, 64],
  );
  final takeIdx = Tensor<int>.fromIterable(
    List<int>.generate(1024, (i) => (i * 13) % (64 * 64)),
  );
  final sortGrid = Tensor<double>.fromIterable(
    List<double>.generate(32 * 256, (_) => rng.nextDouble()),
    shape: const [32, 256],
  );

  return [
    BenchmarkSpec(
      name: 'Float64Tensor Vforce sin+cos+exp+log+sqrt (65k)',
      action: () => a.sin() + a.cos() + a.exp() + a.log() + a.sqrt(),
    ),
    BenchmarkSpec(
      name: 'Float64Tensor powTensor & clamp (65k)',
      action: () => a.powTensor(b).clamp(0.5, 5.0),
    ),
    BenchmarkSpec(
      name: 'Float64Tensor sumAll + meanAll + norm (65k)',
      action: () => a.sumAll() + a.meanAll() + a.norm(),
    ),
    BenchmarkSpec(
      name: 'Float64Tensor matrixMultiply (128x128)',
      action: () => matA.matrixMultiply(matB),
    ),
    BenchmarkSpec(
      name: 'Float64Tensor batched matrixMultiply (8x48x48)',
      action: () => batchA.matrixMultiply(batchB),
    ),
    BenchmarkSpec(
      name: 'Tensor.select (65k)',
      action: () => Tensor.select(cond, a, b),
    ),
    BenchmarkSpec(
      name: 'Tensor.gather & take (64x64 / 1k)',
      action: () {
        final g = gatherSrc.gather(1, gatherIdx);
        return g.take(takeIdx.getRange(axis: 0, start: 0, end: 512));
      },
    ),
    BenchmarkSpec(
      name: 'Tensor.sort & cumulativeSum (32x256)',
      action: () => sortGrid.sort(axis: 1).cumulativeSum(axis: 1),
    ),
  ];
}
