import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/numeric.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('KernelDensity estimation and integration', () {
    test('Gaussian KDE uses Silverman rule and integrates to 1', () {
      const samples = [-2.1, -0.8, -0.3, 0.2, 0.7, 1.4, 2.5];
      final kde = KernelDensity.fit(samples);

      // Verify Silverman bandwidth: 0.9 * min(std, interquartileRange / 1.3489795) * n^(-0.2)
      final std = samples.standardDeviation();
      final iqrScaled = samples.interquartileRange() / 1.3489795003921634;
      final expectedH = 0.9 * math.min(std, iqrScaled) * math.pow(7, -0.2);
      check(kde.kernel).equals(KernelType.gaussian);
      check(kde.sampleCount).equals(7);
      check(kde.samples).deepEquals(samples);
      check(kde.bandwidth).isCloseTo(expectedH, 1e-12);

      final integral = integrate(
        kde.density,
        double.negativeInfinity,
        double.infinity,
        tolerance: 1e-7,
      );
      check(integral).isCloseTo(1.0, 1e-6);

      // Log-density remains finite and exact deep in the tails where exp() underflows
      check(kde.density(100.0)).equals(0.0);
      check(kde.logDensity(100.0).isFinite).isTrue;
      check(kde.logDensity(100.0)).isLessThan(-1000.0);
      check(kde.logDensity(0.2)).isCloseTo(math.log(kde.density(0.2)), 1e-12);
      check(kde.density(double.nan).isNaN).isTrue;
      check(kde.density(double.infinity)).equals(0.0);
      check(kde.logDensity(double.nan).isNaN).isTrue;
      check(kde.logDensity(double.infinity)).equals(double.negativeInfinity);
    });

    test('Epanechnikov KDE has compact support and integrates to 1', () {
      const samples = [-1.0, 0.0, 1.5];
      final kde = KernelDensity.fit(
        samples,
        kernel: KernelType.epanechnikov,
        bandwidth: 0.8,
      );
      check(kde.kernel).equals(KernelType.epanechnikov);
      check(kde.density(5.0)).equals(0.0);
      check(kde.logDensity(5.0)).equals(double.negativeInfinity);
      check(kde.logDensity(0.0)).isCloseTo(math.log(kde.density(0.0)), 1e-12);

      // Support spans [-1.8, 2.3]
      final integral = integrate(kde.density, -2.0, 2.5, tolerance: 1e-7);
      check(integral).isCloseTo(1.0, 1e-6);
    });
  });

  group('KernelDensity equality and validation', () {
    test('equality, hashCode, toString, and constant-sample fallback', () {
      final a = KernelDensity.fit(const [1.0, 2.0, 3.0], bandwidth: 0.5);
      final b = KernelDensity.fit(const [1.0, 2.0, 3.0], bandwidth: 0.5);
      final c = KernelDensity.fit(const [1.0, 2.0, 3.0], bandwidth: 1.0);
      check(a == b).isTrue;
      check(a.hashCode).equals(b.hashCode);
      check(a == c).isFalse;
      check(a.toString()).contains('gaussian');

      // Tied IQR (zero IQR, positive std) still yields valid Silverman bandwidth
      final tiedIqr = KernelDensity.fit(const [1.0, 1.0, 1.0, 1.0, 5.0]);
      check(tiedIqr.bandwidth).isGreaterThan(0.0);

      check(() => KernelDensity.fit(const [])).throws<ArgumentError>();
      check(() => KernelDensity.fit(const [1.0, double.nan]))
          .throws<ArgumentError>();
      check(() => KernelDensity.fit(const [1.0])).throws<ArgumentError>();
      check(() => KernelDensity.fit(const [2.0, 2.0, 2.0]))
          .throws<ArgumentError>();
      check(() => KernelDensity.fit(const [1.0, 2.0], bandwidth: 0.0))
          .throws<ArgumentError>();
      check(
        () => KernelDensity.fit(const [1.0, 2.0], bandwidth: double.infinity),
      ).throws<ArgumentError>();
    });
  });
}
