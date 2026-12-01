import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

void main() {
  final loc = Vector<double>.fromList(type: DataType.float, const [1.0, -2.0]);
  final shape = Matrix<double>.fromRows(type: DataType.float, const [
    [2.0, 0.6],
    [0.6, 1.5],
  ]);
  final mvt = MultivariateStudentDistribution(loc, shape, 5.0);
  final standard = MultivariateStudentDistribution.standard(2, 5.0);

  group('MultivariateStudentDistribution parameters and moments', () {
    test(
      'exposes location, shape, degreesOfFreedom, and moment thresholds',
      () {
        check(mvt.dimensions).equals(2);
        check(mvt.degreesOfFreedom).equals(5.0);
        check(mvt.location).equals(loc);
        check(mvt.shape).equals(shape);
        check(mvt.mean).equals(loc);

        final cov = mvt.covariance;
        check(cov[0][0]).isCloseTo(2.0 * 5.0 / 3.0, 1e-12);
        check(cov[0][1]).isCloseTo(0.6 * 5.0 / 3.0, 1e-12);

        // Thresholds: nu <= 1 => mean NaN, nu <= 2 => cov NaN
        final cauchyLike = MultivariateStudentDistribution.standard(2, 1.0);
        check(cauchyLike.mean[0].isNaN).isTrue;
        check(cauchyLike.covariance[0][0].isNaN).isTrue;

        final df2 = MultivariateStudentDistribution.standard(2, 2.0);
        check(df2.mean[0]).equals(0.0);
        check(df2.covariance[0][0].isNaN).isTrue;
      },
    );

    test('defensively copies inputs and outputs', () {
      final m = Vector<double>.fromList([1.0, 2.0]);
      final s = Matrix<double>.identity(2);
      final d = MultivariateStudentDistribution(m, s, 4.0);
      m[0] = 99.0;
      s[0][0] = 99.0;
      check(d.location[0]).equals(1.0);
      check(d.shape[0][0]).equals(1.0);
    });
  });

  group('MultivariateStudentDistribution probabilities and sampling', () {
    test('1D MultivariateStudent matches univariate StudentDistribution', () {
      final mvt1 = MultivariateStudentDistribution.standard(1, 7.0);
      final uni = StudentDistribution(7.0);
      for (final x in [-2.5, -0.5, 0.0, 1.2, 4.0]) {
        final v = Vector<double>.fromList([x]);
        check(mvt1.logProbability(v)).isCloseTo(uni.logProbability(x), 1e-12);
        check(mvt1.probability(v)).isCloseTo(uni.probability(x), 1e-12);
      }
    });

    test('handles non-finite inputs and reproduces empirical moments', () {
      check(mvt.probability(Vector<double>.fromList([double.infinity, 0.0])))
          .equals(0.0);
      check(mvt.logProbability(Vector<double>.fromList([double.infinity, 0.0])))
          .equals(double.negativeInfinity);
      check(
        mvt.logProbability(Vector<double>.fromList([double.nan, 0.0])).isNaN,
      ).isTrue;
      check(() => mvt.probability(Vector<double>.fromList([1.0])))
          .throws<ArgumentError>();

      final draws = mvt.samples(random: math.Random(42)).take(4000).toList();
      var m0 = 0.0;
      var m1 = 0.0;
      for (final d in draws) {
        m0 += d[0];
        m1 += d[1];
      }
      m0 /= draws.length;
      m1 /= draws.length;
      check(m0).isCloseTo(1.0, 0.15);
      check(m1).isCloseTo(-2.0, 0.15);
    });

    test('equality, hashCode, toString, and validation errors', () {
      final same = MultivariateStudentDistribution(loc, shape, 5.0);
      check(mvt == same).isTrue;
      check(mvt.hashCode).equals(same.hashCode);
      check(mvt == standard).isFalse;
      check(mvt.toString()).contains('MultivariateStudentDistribution');

      check(
        () => MultivariateStudentDistribution(
          Vector<double>.filled(0, 0.0),
          Matrix<double>.identity(0),
          5.0,
        ),
      ).throws<ArgumentError>();
      check(() => MultivariateStudentDistribution.standard(0, 5.0))
          .throws<ArgumentError>();
      check(() => MultivariateStudentDistribution.standard(2, 0.0))
          .throws<ArgumentError>();
      check(
        () => MultivariateStudentDistribution(
          loc,
          Matrix<double>.identity(3),
          5.0,
        ),
      ).throws<ArgumentError>();
      check(
        () => MultivariateStudentDistribution(
          Vector<double>.fromList([double.nan, 0.0]),
          Matrix<double>.identity(2),
          5.0,
        ),
      ).throws<ArgumentError>();
      check(
        () => MultivariateStudentDistribution(
          loc,
          Matrix<double>.fromRows([
            [double.infinity, 0.0],
            [0.0, 1.0],
          ]),
          5.0,
        ),
      ).throws<ArgumentError>();
      check(
        () => MultivariateStudentDistribution(
          loc,
          Matrix<double>.fromRows([
            [1.0, 2.0],
            [2.0, 1.0],
          ]),
          5.0,
        ),
      ).throws<ArgumentError>();
    });
  });
}
