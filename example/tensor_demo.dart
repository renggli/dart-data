import 'dart:io';
import 'dart:math' as math;

import 'package:data/linear.dart';
import 'package:data/tensor.dart';

void main() {
  stdout.writeln('=== Package:Data Multi-Dimensional Tensor Demo ===\n');

  // 1. Standard creation factories & conditional selection
  final zeros = Tensor<double>.zeros(const [2, 3]);
  final eye = Tensor<double>.identity(3, offset: 1);
  final grid = Tensor.range(0.0, 6.0);
  final angles = Tensor.linearSpaced(0.0, math.pi, count: 5);
  final selected = Tensor.select(
    grid > Tensor<double>.filled(2.5, shape: const [6]),
    grid,
    Tensor<double>.zeros(const [6]),
  );
  stdout.writeln(
    '1. zeros shape=${zeros.shape}, identity(3, offset=1)=${eye.toNestedList()}',
  );
  stdout.writeln('   select(x > 2.5, x, 0) = ${selected.toFlatList()}');

  // 2. Vectorized math, clamping & unboxed Float64Tensor ops
  final fAngles = Float64Tensor(angles);
  final waves = fAngles.sin().pow(2.0).clamp(0.1, 0.9);
  stdout.writeln(
    '2. clamp(sin^2(linspace(0, pi, 5)), 0.1, 0.9) = '
    '${waves.toFlatList().map((v) => v.toStringAsFixed(3)).toList()}',
  );

  // 3. Filtering, indexing, sorting & cumulative scans
  final unsorted = Tensor<double>.fromIterable([3.5, 1.2, 4.8, 2.1]);
  final sorted = unsorted.sort();
  final indices = unsorted.sortIndices();
  final filtered = unsorted.filter(
    unsorted > Tensor<double>.filled(2.0, shape: const [4]),
  );
  stdout.writeln(
    '3. sorted=${sorted.toFlatList()}, sortIndices=${indices.toFlatList()}',
  );
  stdout.writeln(
    '   filtered (>2.0)=${filtered.toFlatList()}, cumulativeSum=${unsorted.cumulativeSum().toFlatList()}',
  );

  // 4. Zero-copy strided slices, Tensor -> Matrix views & Einstein summation
  final base = Float64Tensor.fromIterable(
    const [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
    shape: const [2, 3],
  );
  final sub = base.slice(const [Slice.all, Slice(start: 0, end: 2)]);
  final matView = sub.asMatrixView();
  stdout.writeln(
    '4. Zero-copy Matrix view from slice sharesMemory=${matView.tensor.sharesMemoryWith(base)}, '
    'det=${matView.determinant.toStringAsFixed(2)}',
  );
  final gram = einsum('ij,kj->ik', [base, base]);
  stdout.writeln('   einsum Gram matrix ij,kj->ik = ${gram.toNestedList()}');
}
