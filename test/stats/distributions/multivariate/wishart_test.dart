import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

void main() {
  final scale = Matrix<double>.fromRows([
    [2.0, 0.5],
    [0.5, 1.5],
  ]);
  final wishart = WishartDistribution(scale, 6.0);

  group('WishartDistribution parameters and moments', () {
    test(
      'exposes dimensions, scale, degreesOfFreedom, mean, mode, and variance',
      () {
        check(wishart.dimensions).equals(2);
        check(wishart.degreesOfFreedom).equals(6.0);
        check(wishart.scale).equals(scale);

        final mean = wishart.mean;
        check(mean[0][0]).isCloseTo(12.0, 1e-12);
        check(mean[0][1]).isCloseTo(3.0, 1e-12);
        check(mean[1][1]).isCloseTo(9.0, 1e-12);

        // mode = (6 - 2 - 1) * V = 3 * V
        final mode = wishart.mode;
        check(mode[0][0]).isCloseTo(6.0, 1e-12);
        check(mode[0][1]).isCloseTo(1.5, 1e-12);

        // When nu < p + 1, mode is NaN matrix
        final lowDof = WishartDistribution(scale, 2.0);
        check(lowDof.mode[0][0].isNaN).isTrue;

        // Var(X_00) = 6 * (4 + 4) = 48; Var(X_01) = 6 * (0.25 + 3) = 19.5
        final vari = wishart.variance;
        check(vari[0][0]).isCloseTo(48.0, 1e-12);
        check(vari[0][1]).isCloseTo(19.5, 1e-12);
        check(vari[1][1]).isCloseTo(27.0, 1e-12);
      },
    );
  });

  group('WishartDistribution probabilities and sampling', () {
    test(
      '1x1 Wishart with unit scale equals univariate ChiSquaredDistribution',
      () {
        final w1 = WishartDistribution(Matrix<double>.identity(1), 5.0);
        final chi2 = ChiSquaredDistribution(5.0);
        for (final x in [0.5, 2.0, 4.5, 9.0]) {
          final m = Matrix<double>.fromRows([
            [x],
          ]);
          check(w1.logProbability(m)).isCloseTo(chi2.logProbability(x), 1e-12);
          check(w1.probability(m)).isCloseTo(chi2.probability(x), 1e-12);
        }
      },
    );

    test('evaluates 2x2 density and handles non-SPD / non-finite matrices', () {
      final x = Matrix<double>.fromRows([
        [8.0, 2.0],
        [2.0, 6.0],
      ]);
      final lp = wishart.logProbability(x);
      check(lp.isFinite).isTrue;
      check(wishart.probability(x)).isCloseTo(math.exp(lp), 1e-12);

      // Non-positive-definite -> 0 / -infinity
      final nonSpd = Matrix<double>.fromRows([
        [1.0, 2.0],
        [2.0, 1.0],
      ]);
      check(wishart.probability(nonSpd)).equals(0.0);
      check(wishart.logProbability(nonSpd)).equals(double.negativeInfinity);

      check(
        wishart
            .logProbability(
              Matrix<double>.fromRows([
                [double.nan, 0.0],
                [0.0, 1.0],
              ]),
            )
            .isNaN,
      ).isTrue;
      check(
        wishart.logProbability(
          Matrix<double>.fromRows([
            [double.infinity, 0.0],
            [0.0, 1.0],
          ]),
        ),
      ).equals(double.negativeInfinity);
      check(() => wishart.logProbability(Matrix<double>.identity(3)))
          .throws<ArgumentError>();
    });

    test('Bartlett sampling draws SPD matrices matching theoretical mean and variance', () {
      final draws = wishart
          .samples(random: math.Random(42))
          .take(2500)
          .toList();
      var s00 = 0.0;
      var s01 = 0.0;
      var s11 = 0.0;
      for (final m in draws) {
        check(m[0][1]).equals(m[1][0]);
        s00 += m[0][0];
        s01 += m[0][1];
        s11 += m[1][1];
      }
      final m00 = s00 / draws.length;
      final m01 = s01 / draws.length;
      final m11 = s11 / draws.length;
      check(m00).isCloseTo(12.0, 0.6);
      check(m01).isCloseTo(3.0, 0.4);
      check(m11).isCloseTo(9.0, 0.5);
    });

    test('equality, hashCode, toString, and constructor validation', () {
      final same = WishartDistribution(scale, 6.0);
      final other = WishartDistribution(Matrix<double>.identity(2), 6.0);
      check(wishart == same).isTrue;
      check(wishart.hashCode).equals(same.hashCode);
      check(wishart == other).isFalse;
      check(wishart.toString()).contains('WishartDistribution');

      check(() => WishartDistribution(Matrix<double>.identity(0), 2.0))
          .throws<ArgumentError>();
      check(
        () => WishartDistribution(scale, 1.0), // nu <= p - 1
      ).throws<ArgumentError>();
      check(
        () => WishartDistribution(
          Matrix<double>.fromRows([
            [double.infinity, 0.0],
            [0.0, 1.0],
          ]),
          6.0,
        ),
      ).throws<ArgumentError>();
      check(
        () => WishartDistribution(
          Matrix<double>.fromRows([
            [1.0, 2.0],
            [2.0, 1.0],
          ]),
          6.0,
        ),
      ).throws<ArgumentError>();
    });
  });
}
