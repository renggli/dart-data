import 'dart:math';

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

final class _ConstantMultivariate extends MultivariateDistribution<double> {
  const new(this._value);

  final Vector<double> _value;

  @override
  int get dimensions => _value.length;

  @override
  Vector<double> get mean => _value;

  @override
  Matrix<double> get covariance =>
      Matrix<double>.filled(dimensions, dimensions, 0.0);

  @override
  double probability(Vector<double> x) => x == _value ? 1.0 : 0.0;

  @override
  double logProbability(Vector<double> x) =>
      x == _value ? 0.0 : double.negativeInfinity;

  @override
  Vector<double> sample({Random? random}) => _value;
}

void main() {
  group('MultivariateDistribution contract', () {
    test('samples yields an infinite sequence delegating to sample', () {
      final dist = _ConstantMultivariate(Vector<double>.fromList([1.5, -2.5]));
      final drawn = dist.samples(random: Random(42)).take(4).toList();
      check(drawn.length).equals(4);
      for (final vec in drawn) {
        check(vec).equals(Vector<double>.fromList([1.5, -2.5]));
      }
    });

    test('exposes dimensions, moments, and probability methods', () {
      final value = Vector<double>.fromList([2.0, 3.0]);
      final dist = _ConstantMultivariate(value);
      check(dist.dimensions).equals(2);
      check(dist.mean).equals(value);
      check(dist.covariance.rowCount).equals(2);
      check(dist.probability(value)).equals(1.0);
      check(dist.logProbability(value)).equals(0.0);
      check(dist.probability(Vector<double>.fromList([0.0, 0.0]))).equals(0.0);
      check(dist.logProbability(Vector<double>.fromList([0.0, 0.0])))
          .equals(double.negativeInfinity);
    });
  });

  group('MultivariateDistribution polymorphic sampling', () {
    test('concrete implementations inherit samples stream consistently', () {
      final mvn = MultivariateNormalDistribution(
        Vector<double>.fromList([0.0, 1.0]),
        Matrix<double>.identity(2),
      );
      final batch = mvn.samples(random: Random(7)).take(5).toList();
      check(batch.length).equals(5);
      for (final v in batch) {
        check(v.length).equals(2);
        check(mvn.logProbability(v).isFinite).isTrue;
      }
    });
  });
}
