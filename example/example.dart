import 'dart:io';
import 'dart:math' as math;

import 'package:data/dataframe.dart';
import 'package:data/linear.dart';
import 'package:data/numeric.dart';
import 'package:data/stats.dart';
import 'package:data/symbolic.dart';
import 'package:data/tensor.dart';

void main() {
  // 1. Linear Algebra
  final a = Matrix<double>.fromRows([
    [4.0, 1.0],
    [1.0, 3.0],
  ]);
  final b = Vector<double>.fromList([1.0, 2.0]);
  final x = a.cholesky.solveVector(b);
  stdout.writeln('Linear solve A x = b: x = $x');

  // 2. N-Dimensional Tensors & Zero-Copy Matrix Views
  final grid = Float64Tensor.linearSpaced(0.0, math.pi, count: 5);
  final wave = grid.sin();
  final mat = Tensor<double>.identity(2).asMatrixView();
  stdout.writeln('sin(linspace(0, pi, 5)): ${wave.toFlatList()}');
  stdout.writeln('Identity trace via Tensor.asMatrixView: ${mat.trace}');

  // 3. Columnar DataFrames
  final df = DataFrame.fromColumns({
    'department': ['Eng', 'Eng', 'Sales', 'Sales'],
    'salary': [120000.0, 140000.0, 90000.0, 110000.0],
  });
  final grouped = df.groupBy(['department']).aggregate({
    'salary': [Aggregation.mean, Aggregation.count],
  });
  stdout.writeln('DataFrame GroupBy:\n$grouped');

  // 4. Numerical Analysis & Statistics
  final area = integrate(math.sin, 0.0, math.pi);
  const normal = NormalDistribution.standard();
  stdout.writeln(
    'Gauss-Kronrod integral(sin, 0..pi) = ${area.toStringAsFixed(6)}, '
    'Normal P(Z <= 1.96) = ${normal.cumulativeProbability(1.96).toStringAsFixed(4)}',
  );

  // 5. Symbolic Calculus & Compiled Evaluation
  const symX = Variable('x');
  final dfExpr = (symX.pow(3) + Fn.sin(symX)).derivative('x').simplify();
  final fn = dfExpr.toFunction1D('x');
  stdout.writeln(
    'd/dx (x^3 + sin(x)) = ${dfExpr.toLatex()}, f\'(0) = ${fn(0)}',
  );
}
