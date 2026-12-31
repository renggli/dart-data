import 'dart:math';

import 'package:checks/checks.dart';
import 'package:data/special.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Airy functions', () {
    test('matches reference values at 0, positive, and negative arguments', () {
      // DLMF Table 9.2 / SciPy scipy.special.airy reference values.
      final a0 = airy(0.0);
      check(a0.ai).isCloseTo(0.3550280538878172, 1e-14);
      check(a0.aip).isCloseTo(-0.2588194037928068, 1e-14);
      check(a0.bi).isCloseTo(0.6149266274460007, 1e-14);
      check(a0.bip).isCloseTo(0.4482883573538264, 1e-14);

      final a1 = airy(1.0);
      check(a1.ai).isCloseTo(0.1352924163128814, 1e-13);
      check(a1.aip).isCloseTo(-0.1591474412967932, 1e-13);
      check(a1.bi).isCloseTo(1.2074235949528713, 1e-13);
      check(a1.bip).isCloseTo(0.9324359333927756, 1e-13);

      final am1 = airy(-1.0);
      check(am1.ai).isCloseTo(0.5355608832923521, 1e-13);
      check(am1.aip).isCloseTo(-0.01016056711664515, 1e-13);
      check(am1.bi).isCloseTo(0.1039973894969446, 1e-13);
      check(am1.bip).isCloseTo(0.5923756264227922, 1e-13);

      final a3 = airy(3.0);
      check(a3.ai).isCloseTo(0.0065911393574607, 1e-12);
      check(a3.aip).isCloseTo(-0.0119129767059513, 1e-12);
      check(a3.bi).isCloseTo(14.037328963730136, 1e-11);
      check(a3.bip).isCloseTo(22.922214966382107, 1e-11);

      final am5 = airy(-5.0);
      check(am5.ai).isCloseTo(0.3507610090241143, 1e-12);
      check(am5.aip).isCloseTo(0.3271928185544431, 1e-12);
      check(am5.bi).isCloseTo(-0.1383691349016006, 1e-12);
      check(am5.bip).isCloseTo(0.7784117730018992, 1e-12);

      // Scalar wrappers agree with airy().
      check(airyAi(2.5)).equals(airy(2.5).ai);
      check(airyAiPrime(2.5)).equals(airy(2.5).aip);
      check(airyBi(2.5)).equals(airy(2.5).bi);
      check(airyBiPrime(2.5)).equals(airy(2.5).bip);
    });

    test(
      'satisfies Wronskian Ai*Bi\' - Ai\'*Bi = 1/pi and ODE y\'\' = x*y',
      () {
        const invPi = 1.0 / pi;
        for (final x in [-8.0, -3.5, -1.5, -0.5, 0.0, 0.5, 1.5, 2.5, 6.0]) {
          final r = airy(x);
          final w = r.ai * r.bip - r.aip * r.bi;
          check(w, because: 'Wronskian at x = $x').isCloseTo(invPi, 1e-11);
        }

        // Numerical second derivative check: (Ai'(x+h) - Ai'(x-h)) / (2h) ≈ x * Ai(x).
        const h = 1e-6;
        for (final x in [-4.0, -0.7, 0.8, 3.2]) {
          final aipp = (airyAiPrime(x + h) - airyAiPrime(x - h)) / (2.0 * h);
          check(
            aipp,
            because: 'Ai ODE at x = $x',
          ).isCloseTo(x * airyAi(x), 1e-7);
          final bipp = (airyBiPrime(x + h) - airyBiPrime(x - h)) / (2.0 * h);
          check(
            bipp,
            because: 'Bi ODE at x = $x',
          ).isCloseTo(x * airyBi(x), 1e-6 * max(1.0, (x * airyBi(x)).abs()));
        }
      },
    );

    test('handles NaN and infinite boundaries', () {
      check(airyAi(double.nan).isNaN).isTrue;
      check(airyBi(double.nan).isNaN).isTrue;
      check(airyAi(double.infinity)).equals(0.0);
      check(airyAiPrime(double.infinity)).equals(0.0);
      check(airyBi(double.infinity)).equals(double.infinity);
      check(airyAi(double.negativeInfinity)).equals(0.0);
      check(airyBi(double.negativeInfinity)).equals(0.0);
    });
  });
}
