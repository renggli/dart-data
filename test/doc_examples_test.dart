import 'dart:math' as math;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/data.dart';
import 'package:test/test.dart';

void main() {
  group('Symbolic Doc Examples', () {
    test('Expr evaluation and operations', () {
      const x = Variable('x');
      final expr = x * 2 + 1;
      final result = expr.evaluate(context: {'x': 3});
      check(result).equals(7.0);
    });

    test('solve on single equation and equation system', () {
      const x = Variable('x');
      final roots = (x * x - 4).solve('x');
      final rootValues = roots.map((e) => (e as Number).toDouble()).toList();
      check(rootValues).contains(-2.0);
      check(rootValues).contains(2.0);

      const y = Variable('y');
      final systemSols = [x + y - 5, x - y - 1].solve(['x', 'y']);
      check(systemSols.length).equals(1);
      check((systemSols.first['x'] as Number).toDouble()).equals(3.0);
      check((systemSols.first['y'] as Number).toDouble()).equals(2.0);
    });

    test('derivative', () {
      const x = Variable('x');
      final d = (x * x * x).derivative('x');
      check(d.evaluate(context: {'x': 2.0})).equals(12.0);
    });

    test('integrate', () {
      const x = Variable('x');
      final area = (x * x).integrate('x', from: 0.0, to: 3.0);
      check(area.evaluate()).isCloseTo(9.0, 1e-4);
    });

    test('gradient, hessian, jacobian', () {
      const x = Variable('x');
      const y = Variable('y');
      final grad = (x * x + y * y).gradient(['x', 'y']);
      check(grad.length).equals(2);

      final hess = (x * x + y * y).hessian(['x', 'y']);
      check(hess.rowCount).equals(2);
      check(hess.columnCount).equals(2);
      check(hess[0].length).equals(2);

      final jac = [x * y, x + y].jacobian(['x', 'y']);
      check(jac.rowCount).equals(2);
      check(jac.columnCount).equals(2);
      check(jac[0].length).equals(2);
    });

    test('series', () {
      const x = Variable('x');
      final poly = Pow.of(
        Constant.e,
        x,
      ).series('x', order: 3, includeOrder: false);
      check(poly.evaluate(context: {'x': 0.0})).isCloseTo(1.0, 1e-6);
    });

    test('simplify, compile, toLatex', () {
      const x = Variable('x');
      final simplified = (x + 0).simplify();
      check(simplified).equals(x);

      final fn = (x * x + 1).toFunction1D('x');
      check(fn(3.0)).equals(10.0);

      final latex = (x * 2 + 1).toLatex();
      check(latex.isNotEmpty).isTrue;
    });
  });

  group('Polynomial Doc Examples', () {
    test('Polynomial constructors and methods', () {
      final p = Polynomial<double>.fromCoefficients([3.0, 2.0, 5.0]);
      check(p.evaluate(1.0)).equals(10.0); // 3 + 2(1) + 5(1) = 10

      final pRoots = Polynomial<double>.fromRoots([2.0, 3.0]);
      check(pRoots.evaluate(2.0)).isCloseTo(0.0, 1e-6);

      final d = p.derivative();
      check(d.degree).equals(1);

      final integrated = p.integrate();
      check(integrated.degree).equals(3);

      final comp = p.compose(Polynomial.fromCoefficients([1.0, 1.0]));
      check(comp.degree).equals(2);
    });

    test('evaluateOrthogonalSeries and laguerreL', () {
      final val = evaluateOrthogonalSeries(
        [1.0, 2.0],
        0.5,
        family: OrthogonalFamily.chebyshevT,
      );
      check(val).isCloseTo(2.0, 1e-6);

      final l1 = Polynomial.laguerreL(1);
      check(l1.degree).equals(1);
    });

    test('RationalFunction', () {
      final num = Polynomial.fromCoefficients([1.0, 1.0]);
      final den = Polynomial.fromCoefficients([2.0, 1.0]);
      final rf = RationalFunction(num, den);
      check(rf.evaluateDouble(0.0)).equals(0.5);
    });
  });

  group('Tensor Doc Examples', () {
    test('Tensor constructors and getters', () {
      final tFilled = Tensor<int>.filled(7, shape: [2, 3]);
      check(tFilled.rank).equals(2);
      check(tFilled.length).equals(6);
      check(tFilled.shape).deepEquals([2, 3]);
      check(tFilled.toFlatList()).deepEquals([7, 7, 7, 7, 7, 7]);

      final tGen = Tensor<int>.generate(
        (key) => key[0] * 10 + key[1],
        shape: [2, 3],
      );
      check(tGen.getValue([1, 2])).equals(12);

      final tIter = Tensor<int>.fromIterable([1, 2, 3, 4, 5, 6], shape: [2, 3]);
      check(tIter.getValue([0, 2])).equals(3);

      final tObj = Tensor<int>.fromObject([
        [1, 2, 3],
        [4, 5, 6],
      ]);
      check(tObj.rank).equals(2);
      check(tObj.shape).deepEquals([2, 3]);
    });

    test('Layout and Slice', () {
      final layout = Layout(shape: [2, 3]);
      check(layout.rank).equals(2);
      check(layout.length).equals(6);
      check(layout.strides).deepEquals([3, 1]);
      check(layout.toIndex([1, 2])).equals(5);
      check(layout.toKey(5)).deepEquals([1, 2]);

      const slice = Slice(start: 1, end: 5, step: 2);
      check(slice.start).equals(1);
      check(slice.end).equals(5);
      check(slice.step).equals(2);
    });

    test('Tensor operations and reduction', () {
      final t = Tensor<double>.fromIterable([
        2.0,
        4.0,
        4.0,
        4.0,
        5.0,
        5.0,
        7.0,
        9.0,
      ]);
      check(t.variance(population: true).toFlatList().first)
          .isCloseTo(4.0, 1e-6);

      final a = Tensor<int>.fromObject([
        [1, 2],
        [3, 4],
      ]);
      final b = Tensor<int>.fromObject([
        [5, 6],
        [7, 8],
      ]);
      final c = a.tensorDot(b, axes: 1);
      check(c.shape).deepEquals([2, 2]);
      check(c.toFlatList()).deepEquals([19, 22, 43, 50]);

      final v1 = Tensor<int>.fromObject([1, 2, 3]);
      final v2 = Tensor<int>.fromObject([4, 5, 6]);
      check(v1.innerProduct(v2).toFlatList().first).equals(32);

      final opA = Tensor<int>.fromObject([1, 2]);
      final opB = Tensor<int>.fromObject([3, 4]);
      final op = opA.outerProduct(opB);
      check(op.shape).deepEquals([2, 2]);
      check(op.toFlatList()).deepEquals([3, 4, 6, 8]);

      final matA = Tensor<int>.fromObject([
        [1, 2],
        [3, 4],
      ]);
      final matB = Tensor<int>.fromObject([
        [2, 0],
        [1, 2],
      ]);
      final matC = matA.matrixMultiply(matB);
      check(matC.toFlatList()).deepEquals([4, 4, 10, 8]);

      final einC = einsum('ij,jk->ik', [matA, matB]);
      check(einC.toFlatList()).deepEquals([4, 4, 10, 8]);
    });

    test('Tensor manipulation: concatenate, stack, tile, pad, split', () {
      final a = Tensor<int>.fromObject([
        [1, 2],
      ]);
      final b = Tensor<int>.fromObject([
        [3, 4],
      ]);
      final cat = a.concatenate(b, axis: 0);
      check(cat.shape).deepEquals([2, 2]);
      check(cat.toFlatList()).deepEquals([1, 2, 3, 4]);

      final sA = Tensor<int>.fromObject([1, 2]);
      final sB = Tensor<int>.fromObject([3, 4]);
      final st = sA.stack(sB, axis: 0);
      check(st.shape).deepEquals([2, 2]);

      final tiled = sA.tile([2]);
      check(tiled.shape).deepEquals([4]);
      check(tiled.toFlatList()).deepEquals([1, 2, 1, 2]);

      final padded = sA.pad([
        [1, 1],
      ], fillValue: 0);
      check(padded.shape).deepEquals([4]);
      check(padded.toFlatList()).deepEquals([0, 1, 2, 0]);

      final toSplit = Tensor<int>.fromObject([1, 2, 3, 4]);
      final parts = toSplit.split(2);
      check(parts.length).equals(2);
      check(parts[0].toFlatList()).deepEquals([1, 2]);
      check(parts[1].toFlatList()).deepEquals([3, 4]);

      final toSplitSizes = Tensor<int>.fromObject([1, 2, 3, 4, 5]);
      final sizedParts = toSplitSizes.splitWithSizes([2, 3]);
      check(sizedParts.length).equals(2);
      check(sizedParts[0].toFlatList()).deepEquals([1, 2]);
      check(sizedParts[1].toFlatList()).deepEquals([3, 4, 5]);
    });
  });

  group('Linear Algebra Doc Examples', () {
    test('Vector constructors and methods', () {
      final t = Tensor<int>.fromIterable([1, 2, 3]);
      final v = Vector<int>(t);
      check(v.length).equals(3);

      final vDouble = Vector<double>.fromList([1.0, 2.0, 3.0]);
      check(vDouble.length).equals(3);

      final a = Vector<double>.fromList([1.0, 2.0, 3.0]);
      final b = Vector<double>.fromList([4.0, 5.0, 6.0]);
      check(a.dot(b)).equals(32.0);

      final v2d = Vector<double>.fromList([3.0, 4.0]);
      check(v2d.norm()).equals(5.0);

      final va = Vector<int>.fromList([1, 2]);
      final vb = Vector<int>.fromList([3, 4, 5]);
      final outer = va.outer(vb);
      check(outer.rowCount).equals(2);
      check(outer.columnCount).equals(3);
    });

    test('Matrix constructors and solve', () {
      final t = Tensor<int>.filled(0, shape: [2, 3]);
      final m = Matrix<int>(t);
      check(m.rowCount).equals(2);
      check(m.columnCount).equals(3);

      final a = Matrix<double>.fromRows([
        [2.0, 1.0],
        [1.0, 3.0],
      ]);
      final b = Vector<double>.fromList([4.0, 7.0]);
      final x = a.solveVector(b);
      check(x[0]).isCloseTo(1.0, 1e-6);
      check(x[1]).isCloseTo(2.0, 1e-6);
    });

    test('Sparse matrices: COO, CSR, CSC', () {
      final coo = CooMatrix<double>(
        rowCount: 3,
        columnCount: 3,
        rowIndices: [0, 1, 2],
        columnIndices: [0, 1, 2],
        values: [1.0, 2.0, 3.0],
        type: DataType.float64,
      );
      check(coo.rowCount).equals(3);
      check(coo.columnCount).equals(3);

      final csr = CsrMatrix<double>(
        rowCount: 2,
        columnCount: 2,
        rowPointers: [0, 1, 2],
        columnIndices: [0, 1],
        values: [1.0, 2.0],
        type: DataType.float64,
      );
      check(csr.rowCount).equals(2);
      check(csr.columnCount).equals(2);

      final csc = CscMatrix<double>(
        rowCount: 2,
        columnCount: 2,
        columnPointers: [0, 1, 2],
        rowIndices: [0, 1],
        values: [1.0, 2.0],
        type: DataType.float64,
      );
      check(csc.rowCount).equals(2);
      check(csc.columnCount).equals(2);
    });
  });

  group('DataFrame Doc Examples', () {
    test('DataFrame constructors, GroupBy, Join', () {
      final s1 = Series<int>.fromList('a', [1, 2]);
      final s2 = Series<String>.fromList('b', ['x', 'y']);
      final df = DataFrame([s1, s2]);
      check(df.rowCount).equals(2);

      final dfCols = DataFrame.fromColumns({
        'name': ['Alice', 'Bob'],
        'score': [95.0, 88.5],
      });
      check(dfCols.rowCount).equals(2);

      final empDf = DataFrame.fromColumns({
        'dept': ['Sales', 'Sales', 'Eng'],
        'salary': [50000.0, 60000.0, 80000.0],
      });
      final grouped = empDf.groupBy(['dept']);
      final summary = grouped.mean();
      check(summary.rowCount).equals(2);

      final left = DataFrame.fromColumns({
        'id': [1, 2],
        'name': ['Alice', 'Bob'],
      });
      final right = DataFrame.fromColumns({
        'id': [1, 2],
        'age': [20, 25],
      });
      final merged = left.join(right, on: ['id']);
      check(merged.rowCount).equals(2);
      check(merged.columnNames).contains('name');
      check(merged.columnNames).contains('age');
    });
  });

  group('Special Functions Doc Examples', () {
    test('gamma and logGamma', () {
      check(gamma(5)).isCloseTo(24.0, 1e-9);
      check(logGamma(5)).isCloseTo(3.17805383, 1e-6);
    });

    test('beta, logBeta, incompleteBeta', () {
      check(beta(2, 3)).isCloseTo(1.0 / 12.0, 1e-9);
      check(logBeta(2, 3)).isCloseTo(-2.484906649788, 1e-6);
      check(incompleteBeta(0.5, 2, 3)).isCloseTo(0.6875, 1e-6);
    });

    test('erf and inverseErf', () {
      check(erf(1.0)).isCloseTo(0.84270079, 1e-6);
      check(inverseErf(0.8427007929497149)).isCloseTo(1.0, 1e-6);
    });

    test('digamma and trigamma', () {
      check(digamma(1.0)).isCloseTo(-0.5772156649, 1e-6);
      check(polygamma(1, 1.0)).isCloseTo(1.6449340668, 1e-6);
    });

    test('lambertW branches 0 and -1', () {
      check(lambertW(0.0)).equals(0.0);
      check(lambertW(-0.1, branch: -1)).isCloseTo(-3.577152063957297, 1e-6);
    });

    test('bessel functions', () {
      check(besselI(0, 0.0)).equals(1.0);
      check(besselJ(0, 0.0)).equals(1.0);
    });
  });

  group('Statistics Doc Examples', () {
    test('t-tests', () {
      final res1 = oneSampleTTest([10.0, 11.0, 9.5, 10.5, 10.2], mean: 10.0);
      check(res1.statistic).isA<double>();
      check(res1.pValue).isA<double>();

      final res2 = twoSampleTTest([1.0, 2.0, 3.0], [4.0, 5.0, 6.0]);
      check(res2.isSignificant).isTrue;
    });

    test('bootstrap', () {
      final data = [1.0, 2.0, 3.0, 4.0, 5.0];
      final result = Bootstrap<double>(
        data,
        (sample) => sample.reduce((a, b) => a + b) / sample.length,
        resamples: 200,
      );
      check(result.estimate).equals(3.0);
      check(result.confidenceLevel).equals(0.95);
    });
  });

  group('Numerical Analysis Doc Examples', () {
    test('quadrature integration', () {
      final areaSimp = integrate(
        (double x) => x * x,
        0.0,
        3.0,
        method: IntegrationMethod.simpson,
      );
      check(areaSimp).isCloseTo(9.0, 1e-6);

      final areaGk = integrate((double x) => x * x, 0.0, 3.0);
      check(areaGk).isCloseTo(9.0, 1e-6);
    });

    test('root finding', () {
      final rootBrent = solve((double x) => x * x - 4.0, 0.0, b: 5.0);
      check(rootBrent).isCloseTo(2.0, 1e-6);

      final rootNewton = solve(
        (double x) => x * x - 9.0,
        2.0,
        method: RootMethod.newtonRaphson,
      );
      check(rootNewton).isCloseTo(3.0, 1e-6);

      final rootBisect = solve(
        (double x) => x * x - 2.0,
        1.0,
        b: 2.0,
        method: RootMethod.bisection,
      );
      check(rootBisect).isCloseTo(1.41421356, 1e-5);
    });

    test('optimization', () {
      final optBrent = minimize(
        (Vector<double> v) => (v[0] - 2.0) * (v[0] - 2.0) + 3.0,
        a: 0.0,
        b: 5.0,
      );
      check(optBrent.point1D).isCloseTo(2.0, 1e-5);

      final start = Vector<double>.fromList([2.0, 2.0]);
      final optNelder = minimize(
        (Vector<double> v) => v[0] * v[0] + v[1] * v[1],
        initialPoint: start,
        method: OptimizationMethod.nelderMead,
      );
      check(optNelder.point[0]).isCloseTo(0.0, 1e-4);
      check(optNelder.point[1]).isCloseTo(0.0, 1e-4);

      final startBfgs = Vector<double>.fromList([3.0, 4.0]);
      final optBfgs = minimize(
        (Vector<double> v) => v[0] * v[0] + v[1] * v[1],
        initialPoint: startBfgs,
        method: OptimizationMethod.bfgs,
      );
      check(optBfgs.point[0]).isCloseTo(0.0, 1e-5);
      check(optBfgs.point[1]).isCloseTo(0.0, 1e-5);
    });

    test('ODEs', () {
      final solRk4 = solveOde(
        f: (t, y) => Vector<double>.fromList([-y[0]]),
        t0: 0.0,
        tEnd: 1.0,
        y0: Vector<double>.fromList([1.0]),
        method: OdeMethod.rk4,
      );
      check(solRk4.last[0]).isCloseTo(0.367879, 1e-4);

      final solRk45 = solveOde(
        f: (t, y) => Vector<double>.fromList([-y[0]]),
        t0: 0.0,
        tEnd: 1.0,
        y0: Vector<double>.fromList([1.0]),
      );
      check(solRk45.last[0]).isCloseTo(0.367879, 1e-4);
    });

    test('FFT and IFFT', () {
      final buffer = DataType.complex.newList(4);
      buffer[0] = const Complex(1.0);
      buffer[1] = const Complex(1.0);
      fft(buffer);
      fft(buffer, inverse: true);
      check(buffer[0].a).isCloseTo(1.0, 1e-6);
      check(buffer[0].b).isCloseTo(0.0, 1e-6);
      check(buffer[1].a).isCloseTo(1.0, 1e-6);
      check(buffer[1].b).isCloseTo(0.0, 1e-6);
      check(buffer[2].a).isCloseTo(0.0, 1e-6);
      check(buffer[2].b).isCloseTo(0.0, 1e-6);
      check(buffer[3].a).isCloseTo(0.0, 1e-6);
      check(buffer[3].b).isCloseTo(0.0, 1e-6);
    });

    test('calculus derivatives, gradient, Jacobian, Hessian', () {
      final slope = derivative((double x) => x * x, 3.0);
      check(slope).isCloseTo(6.0, 1e-4);

      final curv = derivative((double x) => x * x * x, 2.0, order: 2);
      check(curv).isCloseTo(12.0, 1e-3);

      final p = Vector<double>.fromList([1.0, 2.0]);
      final grad = gradient((Vector<double> v) => v[0] * v[0] + v[1] * v[1], p);
      check(grad[0]).isCloseTo(2.0, 1e-4);
      check(grad[1]).isCloseTo(4.0, 1e-4);

      final jac = jacobian(
        (Vector<double> v) =>
            Vector<double>.fromList([v[0] + v[1], v[0] * v[1]]),
        p,
      );
      check(jac.getUnchecked(0, 0)).isCloseTo(1.0, 1e-4);
      check(jac.getUnchecked(1, 0)).isCloseTo(2.0, 1e-4);

      final hess = hessian((Vector<double> v) => v[0] * v[0] + v[1] * v[1], p);
      check(hess.getUnchecked(0, 0)).isCloseTo(2.0, 1e-3);
      check(hess.getUnchecked(1, 1)).isCloseTo(2.0, 1e-3);
    });
  });

  group('Matrix Norms Doc Examples', () {
    test('normFrobenius, norm1, norm2, normInfinity, cond, rank', () {
      final m = Matrix<double>.fromRows([
        [3.0, 0.0],
        [0.0, 4.0],
      ]);
      check(m.normFrobenius).isCloseTo(5.0, 1e-10);
      check(m.norm1).equals(4.0);
      check(m.norm2).isCloseTo(4.0, 1e-10);
      check(m.normInfinity).equals(4.0);
      check(m.conditionNumber).isCloseTo(4.0 / 3.0, 1e-10);
      check(m.rank).equals(2);
    });
  });

  group('Top-level Library Quick Start Examples', () {
    test('lib/data.dart quick start', () {
      final a = Matrix<double>.fromRows([
        [2.0, 1.0],
        [1.0, 3.0],
      ]);
      final b = Vector<double>.fromList([4.0, 7.0]);
      final x = a.solveVector(b);
      check(x[0]).isCloseTo(1.0, 1e-6);
      check(x[1]).isCloseTo(2.0, 1e-6);

      final df = DataFrame.fromColumns({
        'name': ['Alice', 'Bob', 'Charlie'],
        'score': [95.0, 82.5, 91.0],
      });
      check(df['score'].mean).isNotNull();
    });

    test('lib/dataframe.dart quick start', () {
      final df = DataFrame.fromColumns({
        'department': ['Engineering', 'Engineering', 'Sales', 'Sales'],
        'salary': [120000.0, 135000.0, 95000.0, 105000.0],
      });
      final summary = df.groupBy(['department']).aggregate({
        'salary': [Aggregation.mean, Aggregation.count],
      });
      check(summary.rowCount).equals(2);
      check(summary.columnNames).contains('salary_mean');
      check(summary.columnNames).contains('salary_count');
    });

    test('lib/acceleration.dart quick start', () {
      check(AccelerationManager.isAccelerated).isA<bool>();

      final a = Float64List.fromList([1.0, 2.0, 3.0, 4.0]);
      final b = Float64List.fromList([5.0, 6.0, 7.0, 8.0]);
      final c = Float64List(4);

      Blas.dgemm(
        m: 2,
        n: 2,
        k: 2,
        alpha: 1.0,
        a: a,
        lda: 2,
        b: b,
        ldb: 2,
        beta: 0.0,
        c: c,
        ldc: 2,
      );
      check(c.length).equals(4);
    });

    test('lib/linear.dart quick start', () {
      final a = Matrix<double>.fromRows([
        [4.0, 1.0],
        [1.0, 3.0],
      ]);
      final b = Vector<double>.fromList([1.0, 2.0]);
      final x = a.cholesky.solveVector(b);
      check(x.length).equals(2);
      final ax = a * x.toMatrix();
      check(ax[0][0]).isCloseTo(b[0], 1e-6);
      check(ax[1][0]).isCloseTo(b[1], 1e-6);
    });

    test('lib/numeric.dart quick start', () {
      final result = integrate(math.sin, 0.0, math.pi);
      check(result).isCloseTo(2.0, 1e-4);

      final root = solve((double x) => math.cos(x) - x, 0.0, b: 1.0);
      check(root).isCloseTo(0.739085, 1e-4);
    });

    test('lib/polynomial.dart quick start', () {
      final p = Polynomial<double>.fromCoefficients([-4.0, 0.0, 1.0]);
      final dp = p.derivative();
      check(dp.degree).equals(1);
      check(p.evaluate(3.0)).equals(5.0);
      final rootValues = p.roots.map((c) => c.a).toList();
      check(rootValues).contains(-2.0);
      check(rootValues).contains(2.0);
    });

    test('lib/special.dart quick start', () {
      check(gamma(0.5)).isCloseTo(math.sqrt(math.pi), 1e-5);
      check(erf(1.0)).isCloseTo(0.84270, 1e-4);
      check(besselJ(0, 0.0)).equals(1.0);
    });

    test('lib/stats.dart quick start', () {
      final scores = [88.0, 92.5, 79.0, 95.0, 85.5, 91.0];
      check(scores.mean()).isA<double>();
      check(scores.standardDeviation()).isA<double>();

      const normal = NormalDistribution.standard();
      check(normal.cumulativeProbability(1.96)).isCloseTo(0.975, 1e-2);

      final treatment = [12.1, 14.3, 13.8, 15.2, 14.9];
      final control = [10.2, 11.5, 10.8, 12.0, 11.1];
      final testResult = twoSampleTTest(treatment, control);
      check(testResult.pValue).isA<double>();
      check(testResult.isSignificant).isA<bool>();
    });

    test('lib/symbolic.dart quick start', () {
      const x = Variable('x');
      final f = x.pow(3) + x * 2;
      final df = f.derivative('x').simplify();
      check(df.toLatex().isNotEmpty).isTrue;
      final fn = df.toFunction1D('x');
      check(fn(2.0)).isCloseTo(14.0, 1e-6);
      final readmeDf = (x.pow(3) + Fn.sin(x)).derivative('x').simplify();
      check(readmeDf.toLatex()).equals(r'\cos(x) + 3 {x}^{2}');
      check(readmeDf.toFunction1D('x')(0.0)).isCloseTo(1.0, 1e-6);
    });

    test('lib/tensor.dart quick start', () {
      final t = Tensor<double>.filled(1.0, shape: [2, 3]);
      check(t.shape).deepEquals([2, 3]);
      check(t.rank).equals(2);

      final a = Tensor<double>.fromIterable(
        [1.0, 2.0, 3.0, 4.0],
        shape: [2, 2],
      );
      final b = Tensor<double>.fromIterable(
        [5.0, 6.0, 7.0, 8.0],
        shape: [2, 2],
      );
      final c = einsum('ij,jk->ik', [a, b]);
      check(c.toFlatList()).deepEquals([19.0, 22.0, 43.0, 50.0]);
    });

    test('lib/type.dart quick start', () {
      const floatType = DataType.float64;
      check(floatType.bits).equals(64);
      check(floatType.field.additiveIdentity).equals(0.0);
      check(floatType.field.multiplicativeIdentity).equals(1.0);
      final list = floatType.newList(5, fillValue: 1.5);
      check(list.length).equals(5);
      check(list[0]).equals(1.5);
    });
  });

  group('Additional Subsystem Doc Examples', () {
    test('QR, SVD, and Eigenvalue doc examples', () {
      final aQr = Matrix<double>.fromRows([
        [1.0, 2.0],
        [3.0, 4.0],
        [5.0, 6.0],
      ]);
      final qr = aQr.qr;
      check(qr.q.rowCount).equals(3);
      check(qr.r.rowCount).equals(2);

      final aSvd = Matrix<double>.fromRows([
        [3.0, 0.0],
        [0.0, 4.0],
      ]);
      final svd = aSvd.svd();
      check(svd.s[0]).isCloseTo(4.0, 1e-6);
      check(svd.s[1]).isCloseTo(3.0, 1e-6);

      final aEig = Matrix<double>.fromRows([
        [2.0, 0.0],
        [0.0, 3.0],
      ]);
      final eig = aEig.eigenvalue;
      check(eig.realEigenvalues.values).contains(2.0);
      check(eig.realEigenvalues.values).contains(3.0);
    });

    test('solveTridiagonal doc example', () {
      final sub = Vector<double>.fromList([1.0, 2.0]);
      final diag = Vector<double>.fromList([2.0, 4.0, 3.0]);
      final sup = Vector<double>.fromList([1.0, 1.0]);
      final rhs = Vector<double>.fromList([4.0, 11.0, 11.0]);
      final x = solveTridiagonal(sub, diag, sup, rhs);
      check(x.length).equals(3);
      check(x[0]).isCloseTo(1.0588, 1e-3);
    });

    test('Float64 extension types doc examples', () {
      final m = Float64Matrix.filled(2, 2, 1.5);
      check(m.rowCount).equals(2);
      check(m.columnCount).equals(2);

      final v = Float64Vector.filled(3, 2.5);
      check(v.length).equals(3);

      final t = Float64Tensor.filled(0.0, shape: [2, 3]);
      check(t.rank).equals(2);
    });

    test('leastSquares and linearRegression doc examples', () {
      final a = Matrix<double>.fromRows([
        [1.0, 1.0],
        [1.0, 2.0],
        [1.0, 3.0],
      ]);
      final b = Vector<double>.fromList([2.0, 2.8, 4.1]);
      final x = leastSquares(a, b);
      check(x.length).equals(2);

      final xs = Vector<double>.fromList([1.0, 2.0, 3.0, 4.0]);
      final ys = Vector<double>.fromList([2.0, 4.0, 6.0, 8.0]);
      final model = linearRegression(xs, ys);
      check(model.slope).isCloseTo(2.0, 1e-4);
      check(model.rSquared).isCloseTo(1.0, 1e-4);
    });

    test('LinearInterpolation and CubicSplineInterpolation doc examples', () {
      final interp = LinearInterpolation([0.0, 1.0, 2.0], [0.0, 10.0, 20.0]);
      check(interp(0.5)).isCloseTo(5.0, 1e-6);

      final spline = CubicSplineInterpolation([0.0, 1.0, 2.0], [0.0, 1.0, 8.0]);
      check(spline(1.0)).isCloseTo(1.0, 1e-6);
    });
  });

  group('Bundled Skills Examples', () {
    test('data-overview acceleration guard', () {
      final previousMode = AccelerationManager.mode;
      try {
        AccelerationManager.mode = AccelerationMode.dart;
        final list = DataType.float64.newList(4, fillValue: 2.0);
        check(Vforce.sum(x: list)).equals(8.0);
      } finally {
        AccelerationManager.mode = previousMode;
      }
    });

    test('data-linear-tensor zero-copy bridge', () {
      final t = Float64Tensor.fromIterable(
        const [4.0, 1.0, 1.0, 3.0],
        shape: const [2, 2],
      );
      final mat = t.asMatrixView();
      final b = Float64Vector.fromList(const [1.0, 2.0]);
      final x = mat.cholesky.solveVector(b);
      check(mat.determinant).isCloseTo(11.0, 1e-10);
      check(x.length).equals(2);
    });

    test('data-dataframe vectorized ops and Arrow IPC round-trip', () {
      final df = DataFrame.fromColumns({
        'group': ['A', 'A', 'B'],
        'value': [10.0, 20.0, 30.0],
      });
      final values = df.typedColumn<num>('value');
      final high = df.filter(values > 15.0);
      final summary = df.groupBy(['group']).aggregate({
        'value': [Aggregation.mean],
      });
      final roundTrip = DataFrame.fromArrowIpc(summary.toArrowIpc());
      check(high.rowCount).equals(2);
      check(roundTrip).equals(summary);
    });

    test('data-numeric-stats integration, multiple testing, and KDE', () {
      final integral = integrate(math.sin, 0.0, math.pi);
      final adj = adjustPValues(const [0.005, 0.03, 0.2]);
      final kde = KernelDensity.fit(const [1.0, 1.5, 2.0, 2.2, 2.8]);
      check(integral).isCloseTo(2.0, 1e-9);
      check(adj.length).equals(3);
      check(kde.density(2.0)).isGreaterThan(0.0);
    });

    test('data-symbolic differentiation, compilation, and solving', () {
      final df = Expr.parse('x^3 + sin(x)').derivative('x').simplify();
      final fn = df.toFunction1D('x');
      final roots = Expr.parse('x^2 - 4').solve('x');
      check(fn(0.0)).isCloseTo(1.0, 1e-12);
      check(roots.length).equals(2);
    });

    test('linear matrix functions, iterable, and indexing doc examples', () {
      final diagMat = Matrix<double>.diagonal(
        Vector<double>.fromList([0.0, 1.0]),
      );
      final expMat = diagMat.expm();
      check(expMat.get(0, 0)).isCloseTo(1.0, 1e-12);
      check(expMat.get(1, 1)).isCloseTo(math.e, 1e-12);

      final intMat = Matrix<int>.fromRows([
        [1, 2],
        [3, 4],
      ]);
      final rowSums = [
        for (final r in intMat.rows) r.values.fold(0, (a, b) => a + b),
      ];
      check(rowSums).deepEquals([3, 7]);

      final m2 = Matrix<double>.identity(2);
      check(m2[0][1]).equals(0.0);
      m2[0][1] = 42.0;
      check(m2[0][1]).equals(42.0);

      final fm2 = Float64Matrix.identity(2);
      check(fm2[0][1]).equals(0.0);
      fm2[0][1] = 42.0;
      check(fm2[0][1]).equals(42.0);
    });

    test('symbolic factor, compiler, matrix, and series doc examples', () {
      const x = Variable('x');
      final polyExpr = x * x - IntegerNumber.of(5) * x + IntegerNumber.of(6);
      check(polyExpr.factor().expand().simplify()).equals(polyExpr.simplify());

      final z = const Variable('x') + IntegerNumber.two * ComplexNumber.i;
      final zVal = z.evaluateComplex(context: {'x': const Complex(3, 1)});
      check(zVal.a).isCloseTo(3.0, 1e-12);
      check(zVal.b).isCloseTo(3.0, 1e-12);

      final symMat = Matrix<Expr>.fromRows([
        [x * x, Fn.sin(x)],
        [IntegerNumber.of(3) * x, Pow.of(Constant.e, x)],
      ], type: ExprDataType.instance);
      final dm = symMat.derivative('x');
      check(dm[0][0]).equals((IntegerNumber.two * x).simplify());
      check(dm[0][1]).equals(Fn.cos(x));
      check(dm[1][0]).equals(IntegerNumber.of(3));
      check(dm[1][1]).equals(Pow.of(Constant.e, x));

      final p = Pow.of(
        Constant.e,
        x,
      ).toPolynomial('x', order: 2, type: DataType.float64);
      check(p[0]).isCloseTo(1.0, 1e-12);
      check(p[1]).isCloseTo(1.0, 1e-12);
      check(p[2]).isCloseTo(0.5, 1e-12);
    });

    test('multi_integration and DataType.nullableObject doc examples', () {
      final area = integrate2D(
        (x, y) => 1.0,
        0.0,
        1.0,
        (x) => 0.0,
        (x) => 1.0 - x * x,
      );
      check(area).isCloseTo(2.0 / 3.0, 1e-8);

      final nullableStringType = DataType.nullableObject<String>();
      check(nullableStringType.defaultValue).isNull;
    });
  });
}
