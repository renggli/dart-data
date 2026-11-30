import 'dart:io';
import 'dart:typed_data';

import 'package:data/acceleration.dart';
import 'package:data/type.dart';

void main() {
  stdout.writeln('=== Package:Data Hardware Acceleration Demo ===\n');

  stdout.writeln('1. Native Backend Availability');
  stdout.writeln('   BLAS:   ${Blas.isAvailable}');
  stdout.writeln('   LAPACK: ${Lapack.isAvailable}');
  stdout.writeln('   FFT:    ${Fft.isAvailable}');
  stdout.writeln('   vForce: ${Vforce.isAvailable}\n');

  const n = 256;
  final a = Float64List.fromList([
    for (var i = 0; i < n * n; i++) (i % 13) * 0.1,
  ]);
  final b = Float64List.fromList([
    for (var i = 0; i < n * n; i++) (i % 17) * 0.1,
  ]);
  final cDart = Float64List(n * n);
  final cAuto = Float64List(n * n);

  final previousMode = AccelerationManager.mode;
  try {
    AccelerationManager.mode = AccelerationMode.dart;
    final swDart = Stopwatch()..start();
    Blas.dgemm(
      m: n,
      n: n,
      k: n,
      alpha: 1.0,
      a: a,
      lda: n,
      b: b,
      ldb: n,
      beta: 0.0,
      c: cDart,
      ldc: n,
    );
    swDart.stop();

    AccelerationManager.mode = AccelerationMode.auto;
    final swAuto = Stopwatch()..start();
    Blas.dgemm(
      m: n,
      n: n,
      k: n,
      alpha: 1.0,
      a: a,
      lda: n,
      b: b,
      ldb: n,
      beta: 0.0,
      c: cAuto,
      ldc: n,
    );
    swAuto.stop();

    stdout.writeln(
      '2. ${n}x$n DGEMM: dart=${swDart.elapsedMicroseconds} us, '
      'auto=${swAuto.elapsedMicroseconds} us, '
      'diff=${(cDart[0] - cAuto[0]).abs().toStringAsExponential(2)}',
    );
  } finally {
    AccelerationManager.mode = previousMode;
  }

  // 3. LAPACK solve, FFT, and vForce / vDSP
  final sysA = Float64List.fromList([4.0, 1.0, 1.0, 3.0]);
  final sysB = Float64List.fromList([1.0, 2.0]);
  Lapack.dgesv(n: 2, nrhs: 1, a: sysA, lda: 2, b: sysB, ldb: 1);
  stdout.writeln('3. LAPACK dgesv solution: ${sysB.toList()}');

  final spectrum = Float64ComplexList.fromList(const [
    Complex(1.0, 0.0),
    Complex(1.0, 0.0),
    Complex(0.0, 0.0),
    Complex(0.0, 0.0),
  ]);
  Fft.fft(buffer: spectrum);
  stdout.writeln('4. FFT spectrum[0..1]: [${spectrum[0]}, ${spectrum[1]}]');

  final sines = Vforce.vsin(input: Float64List.fromList([0.0, 1.0, 2.0]));
  stdout.writeln(
    '5. vForce sin([0, 1, 2]) sum = ${Vforce.sum(x: sines).toStringAsFixed(6)}',
  );
}
