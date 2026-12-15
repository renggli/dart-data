import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

import '../test_utils.dart';

void main() {
  group('acf and pacf', () {
    test('matches exact R acf/pacf values on small deterministic series', () {
      const s = [1.0, 2.0, 3.0, 4.0, 5.0];
      // Centered: [-2, -1, 0, 1, 2], c0 = 10
      // lag 1: (-2*-1 + -1*0 + 0*1 + 1*2)/10 = 0.4
      // lag 2: (-2*0 + -1*1 + 0*2)/10 = -0.1
      // lag 3: (-2*1 + -1*2)/10 = -0.4
      final a = autocorrelation(s, maxLag: 3);
      check(a.length).equals(4);
      check(a[0]).equals(1.0);
      check(a[1]).isCloseTo(0.4, 1e-12);
      check(a[2]).isCloseTo(-0.1, 1e-12);
      check(a[3]).isCloseTo(-0.4, 1e-12);

      // PACF via Durbin-Levinson:
      // phi_11 = 0.4
      // phi_22 = (-0.1 - 0.4 * 0.4) / (1 - 0.16) = -0.26 / 0.84 = -13/42
      final p = partialAutocorrelation(s, maxLag: 3);
      check(p.length).equals(4);
      check(p[0]).equals(1.0);
      check(p[1]).isCloseTo(0.4, 1e-12);
      check(p[2]).isCloseTo(-13.0 / 42.0, 1e-12);

      // Default maxLag = floor(10 * log10(n)) clamped to n - 1
      final defaultA = autocorrelation(s);
      check(defaultA.length).equals(5);
    });

    test('AR(1) damped wave and PACF cutoff at lag 1', () {
      // Deterministic AR(1)-like alternating geometric sequence x_t = (-0.5)^t (large n)
      final s = List<double>.generate(
        200,
        (t) => math.pow(-0.5, t % 12).toDouble(),
      );
      final p = partialAutocorrelation(s, maxLag: 4);
      check(p[0]).equals(1.0);
      check(p[1]).isLessThan(-0.4);
      check(p[2].abs()).isLessThan(0.2);

      // Length-2 series (c0 = 2) covers pacf lag == 0 when maxLag == 0
      final lagZero = partialAutocorrelation([1.0, 3.0], maxLag: 0);
      check(lagZero.toList()).deepEquals([1.0]);
    });

    accelerationTest(
      'long series FFT autocorrelation matches direct convolution',
      () {
        const n = 300;
        final series = List<double>.generate(
          n,
          (t) => math.sin(0.2 * t) + 0.5 * math.cos(0.5 * t),
        );
        final fast = autocorrelation(series, maxLag: 60);
        check(fast.length).equals(61);
        check(fast[0]).equals(1.0);
        // Verify lag 5 directly: sum c[t]*c[t+5] / c0
        final m = series.mean();
        var c0 = 0.0;
        var c5 = 0.0;
        for (var t = 0; t < n; t++) {
          c0 += (series[t] - m) * (series[t] - m);
          if (t + 5 < n) {
            c5 += (series[t] - m) * (series[t + 5] - m);
          }
        }
        check(fast[5]).isCloseTo(c5 / c0, 1e-11);
      },
      isSupported: Fft.isAvailable,
    );
  });

  group('ljungBoxTest and validation', () {
    test('detects autocorrelation and validates inputs', () {
      // Strongly trending / autocorrelated sequence rejects independence
      final trend = List<double>.generate(40, (i) => i.toDouble());
      final res = ljungBoxTest(trend, lags: 5);
      check(res.degreesOfFreedom).equals(5.0);
      check(res.statistic).isGreaterThan(50.0);
      check(res.pValue).isLessThan(1e-8);
      check(res.isSignificant).isTrue;

      // White-noise-like LCG deviates far less
      final rng = math.Random(123);
      final white = List<double>.generate(60, (_) => rng.nextDouble() - 0.5);
      final resWhite = ljungBoxTest(white, lags: 5);
      check(resWhite.pValue).isGreaterThan(0.05);

      // Validation errors
      check(() => autocorrelation(const [])).throws<ArgumentError>();
      check(() => autocorrelation([1.0, double.nan])).throws<ArgumentError>();
      check(() => autocorrelation([2.0, 2.0, 2.0])).throws<ArgumentError>();
      check(() => autocorrelation([1.0, 2.0, 3.0], maxLag: -1))
          .throws<RangeError>();
      check(() => autocorrelation([1.0, 2.0, 3.0], maxLag: 3))
          .throws<RangeError>();
      check(() => ljungBoxTest([1.0, 2.0, 3.0], lags: 0))
          .throws<ArgumentError>();
      check(() => ljungBoxTest([1.0, 2.0, 3.0], lags: 3))
          .throws<ArgumentError>();
    });
  });
}
