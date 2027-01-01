import 'dart:io';
import 'dart:math' as math;

import 'package:data/data.dart';

void main() {
  stdout.writeln('=== Package:Data Modern Numerical Algorithms Demo ===\n');

  // 1. Fast Fourier Transform (FFT)
  stdout.writeln('1. Fast Fourier Transform (FFT)');
  const n = 8;
  final signal = Float64ComplexList.fromList(
    List<Complex>.generate(
      n,
      (i) => Complex(math.sin(2.0 * math.pi * 1.0 * i / n), 0.0),
    ),
  );
  stdout.writeln('   Time-domain signal: ${signal.toList()}');
  fft(signal);
  stdout.writeln('   Frequency spectrum: ${signal.toList()}');
  fft(signal, inverse: true);
  stdout.writeln('   Reconstructed signal: ${signal.toList()}\n');

  // 2. Numerical Integration
  stdout.writeln('2. Numerical Integration');
  // Exact integral of sin(x) from 0 to pi is 2.0
  final simpsonResult = integrate(
    math.sin,
    0.0,
    math.pi,
    method: IntegrationMethod.simpson,
  );
  final kronrodResult = integrate(math.sin, 0.0, math.pi);
  stdout.writeln(
    '   Simpson integral of sin(x) on [0, π]: $simpsonResult (exact: 2.0)',
  );
  stdout.writeln(
    '   Gauss-Kronrod integral of sin(x): $kronrodResult (exact: 2.0)\n',
  );

  // 3. Root Finding
  stdout.writeln('3. Root Finding');
  // Find root of cos(x) - x = 0 (Dottie number ≈ 0.739085)
  final brentR = solve((double x) => math.cos(x) - x, 0.0, b: 1.0);
  stdout.writeln('   Brent-Dekker root of cos(x) - x = 0: $brentR\n');

  // 4. Non-Linear Optimization (Rosenbrock Banana Function)
  stdout.writeln('4. Optimization (Rosenbrock Banana Function)');
  double rosenbrock(Vector<double> v) {
    final x = v[0];
    final y = v[1];
    final d1 = 1.0 - x;
    final d2 = y - x * x;
    return d1 * d1 + 100.0 * d2 * d2;
  }

  final start = Vector<double>.fromList([-1.2, 1.0], type: DataType.float64);
  final optResult = minimize(
    rosenbrock,
    initialPoint: start,
    method: OptimizationMethod.bfgs,
  );
  stdout.writeln(
    '   BFGS minimum at (${optResult.point[0]}, ${optResult.point[1]}) with value ${optResult.value}\n',
  );

  // 5. Adaptive ODE Integration (RK45)
  stdout.writeln('5. Adaptive ODE Integration (RK45 - Harmonic Oscillator)');
  // d^2 y / dt^2 = -y -> y' = v, v' = -y. Initial y(0) = 0, v(0) = 1.
  Vector<double> oscillator(double t, Vector<double> state) =>
      Vector<double>.fromList([state[1], -state[0]], type: DataType.float64);

  final y0 = Vector<double>.fromList([0.0, 1.0], type: DataType.float64);
  final odeSol = solveOde(f: oscillator, t0: 0.0, tEnd: 2.0 * math.pi, y0: y0);
  stdout.writeln('   Steps taken: ${odeSol.t.length}');
  stdout.writeln(
    '   Final state at t = 2π: [y = ${odeSol.last[0]}, v = ${odeSol.last[1]}]',
  );
  stdout.writeln('   (Expected exact: [y = 0.0, v = 1.0])\n');

  // 6. Non-Linear Curve Fitting (Levenberg-Marquardt)
  stdout.writeln('6. Curve Fitting (Levenberg-Marquardt)');
  // Target: y = 2.5 * exp(-0.8 * x)
  final xData = [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0];
  final yData = xData.map((x) => 2.5 * math.exp(-0.8 * x)).toList();
  Vector<double> expResiduals(Vector<double> p) {
    final res = <double>[];
    for (var i = 0; i < xData.length; i++) {
      final pred = p[0] * math.exp(-p[1] * xData[i]);
      res.add(pred - yData[i]);
    }
    return Vector<double>.fromList(res, type: DataType.float64);
  }

  final initialGuess = Vector<double>.fromList([
    1.0,
    1.0,
  ], type: DataType.float64);
  final fit = fitNonlinear(
    residualFunction: expResiduals,
    initialParams: initialGuess,
  );
  stdout.writeln('   Fitted parameters: a = ${fit[0]}, b = ${fit[1]}');
  stdout.writeln('   (Target: a = 2.5, b = 0.8)\n');

  // 7. Convex Quadratic Programming & Global Optimization
  stdout.writeln('7. Quadratic Programming & Global Optimization');
  // Minimize 1/2 x^T Q x + c^T x = x^2 + y^2 - 4x - 4y (= (x - 2)^2 + (y - 2)^2 - 8)
  // subject to x + y <= 2, x >= 0, y >= 0 (optimum x = [1, 1], obj = -6).
  final qp = solveQuadraticProgram(
    hessian: Matrix<double>.fromRows([
      [2.0, 0.0],
      [0.0, 2.0],
    ], type: DataType.float64),
    linear: Vector<double>.fromList([-4.0, -4.0], type: DataType.float64),
    inequalityMatrix: Matrix<double>.fromRows([
      [1.0, 1.0],
    ], type: DataType.float64),
    inequalityBounds: Vector<double>.fromList([2.0], type: DataType.float64),
    bounds: const [BoxBound(lower: 0.0), BoxBound(lower: 0.0)],
  );
  stdout.writeln(
    '   Active-set QP status: ${qp.status.name}, x = ${qp.point}, obj = ${qp.value?.toStringAsFixed(6)}',
  );

  // Global minimum of the multimodal 2D Rastrigin function via Differential Evolution.
  double rastrigin(Vector<double> v) {
    final x = v[0];
    final y = v[1];
    return 20.0 +
        x * x -
        10.0 * math.cos(2.0 * math.pi * x) +
        y * y -
        10.0 * math.cos(2.0 * math.pi * y);
  }

  final globalOpt = minimize(
    rastrigin,
    method: OptimizationMethod.differentialEvolution,
    bounds: const [
      BoxBound(lower: -5.12, upper: 5.12),
      BoxBound(lower: -5.12, upper: 5.12),
    ],
    seed: 42,
  );
  stdout.writeln(
    '   Differential Evolution minimum at '
    '(${globalOpt.point[0].toStringAsFixed(6)}, ${globalOpt.point[1].toStringAsFixed(6)}) '
    'with value ${globalOpt.value.toStringAsExponential(3)}\n',
  );

  // 8. Boundary-Value Problem (BVP) & Mass-Matrix DAE
  stdout.writeln('8. Boundary-Value Problem (BVP) & Mass-Matrix DAE');
  // Solve y'' + y = 0 with y(0) = 0, y(pi / 2) = 1 (exact: y(x) = sin(x)).
  final bvpMesh = linearSpaced(0.0, math.pi / 2.0, count: 6).toList();
  final bvpGuess = [
    for (var i = 0; i < bvpMesh.length; i++)
      Vector<double>.fromList([0.5, 0.5], type: DataType.float64),
  ];
  final bvpSol = solveBvp(
    f: (x, y) => Vector<double>.fromList([y[1], -y[0]], type: DataType.float64),
    bc: (ya, yb) =>
        Vector<double>.fromList([ya[0], yb[0] - 1.0], type: DataType.float64),
    x: bvpMesh,
    yGuess: bvpGuess,
  );
  stdout.writeln(
    '   BVP y(pi/6) = ${bvpSol.at(math.pi / 6.0)[0].toStringAsFixed(8)} '
    '(exact: 0.5, converged=${bvpSol.converged})',
  );

  // Index-1 DAE: y0' = -y0, 0 = y1 - 2 * y0 with singular mass matrix M = diag(1, 0).
  final daeMass = Matrix<double>.fromRows([
    [1.0, 0.0],
    [0.0, 0.0],
  ], type: DataType.float64);
  final daeSol = solveOde(
    f: (t, y) => Vector<double>.fromList([
      -y[0],
      y[1] - 2.0 * y[0],
    ], type: DataType.float64),
    t0: 0.0,
    tEnd: 1.0,
    y0: Vector<double>.fromList([1.0, 2.0], type: DataType.float64),
    method: OdeMethod.radau5,
    massMatrix: daeMass,
  );
  stdout.writeln(
    '   Radau5 DAE at t = 1: y = [${daeSol.last[0].toStringAsFixed(6)}, ${daeSol.last[1].toStringAsFixed(6)}] '
    '(exact: [${math.exp(-1.0).toStringAsFixed(6)}, ${(2.0 * math.exp(-1.0)).toStringAsFixed(6)}])\n',
  );

  // 9. Special Functions (Airy & Jacobi Elliptic)
  stdout.writeln('9. Special Functions (Airy & Jacobi Elliptic)');
  final a0 = airy(0.0);
  final wronskian = a0.ai * a0.bip - a0.aip * a0.bi;
  stdout.writeln(
    '   Ai(0) = ${airyAi(0.0).toStringAsFixed(8)}, Bi(0) = ${airyBi(0.0).toStringAsFixed(8)}, '
    'Wronskian = ${wronskian.toStringAsFixed(8)} (1/pi = ${(1.0 / math.pi).toStringAsFixed(8)})',
  );
  final sn = jacobiSn(0.5, 0.7);
  final cn = jacobiCn(0.5, 0.7);
  final dn = jacobiDn(0.5, 0.7);
  stdout.writeln(
    '   Jacobi (u=0.5, k=0.7): sn=${sn.toStringAsFixed(6)}, cn=${cn.toStringAsFixed(6)}, '
    'dn=${dn.toStringAsFixed(6)}, sn^2+cn^2=${(sn * sn + cn * cn).toStringAsFixed(8)}',
  );
}
