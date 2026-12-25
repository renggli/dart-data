import 'dart:math';
import 'dart:typed_data';

import 'package:collection/collection.dart' show ListEquality;
import 'package:more/printer.dart';

import '../discrete.dart';
import '../errors.dart';
import '../utils.dart';

/// Categorical (generalized Bernoulli) discrete probability distribution over
/// categories `{0, 1, ..., k - 1}` with event [probabilities].
///
/// See https://en.wikipedia.org/wiki/Categorical_distribution.
final class CategoricalDistribution extends DiscreteDistribution {
  /// Constructs a categorical distribution with non-negative event
  /// [probabilities] summing to `1.0`.
  ///
  /// Throws an [ArgumentError] if [probabilities] is empty, contains negative
  /// or non-finite values, or does not sum to `1.0` within `1e-9`.
  factory(List<double> probabilities) {
    if (probabilities.isEmpty) {
      throw ArgumentError.value(
        probabilities,
        'probabilities',
        'Probabilities must not be empty.',
      );
    }
    var sum = 0.0;
    for (var i = 0; i < probabilities.length; i++) {
      final p = probabilities[i];
      if (!p.isFinite || p < 0.0) {
        throw ArgumentError.value(
          p,
          'probabilities[$i]',
          'Probabilities must be finite and non-negative.',
        );
      }
      sum += p;
    }
    if ((sum - 1.0).abs() > 1e-9 || sum <= 0.0) {
      throw ArgumentError.value(
        sum,
        'probabilities',
        'Probabilities must sum to 1.0.',
      );
    }
    final normalized = Float64List(probabilities.length);
    final cdf = Float64List(probabilities.length);
    var acc = 0.0;
    for (var i = 0; i < probabilities.length; i++) {
      final val = probabilities[i] / sum;
      normalized[i] = val == 0.0 ? 0.0 : val;
      acc += normalized[i];
      cdf[i] = acc > 1.0 ? 1.0 : acc;
    }
    cdf[probabilities.length - 1] = 1.0;
    return CategoricalDistribution._(normalized, cdf);
  }

  /// Constructs a discrete uniform categorical distribution over
  /// `0 .. categories - 1`.
  factory uniform(int categories) {
    if (categories <= 0) {
      throw ArgumentError.value(
        categories,
        'categories',
        'Category count must be positive.',
      );
    }
    final p = 1.0 / categories;
    return CategoricalDistribution(List<double>.filled(categories, p));
  }

  /// Fits a categorical distribution to integer category indices [samples].
  ///
  /// When [categories] is omitted, uses `max(samples) + 1`. Throws an
  /// [ArgumentError] if [samples] is empty, contains negative indices, if
  /// [categories] is non-positive, or if any sample exceeds `categories - 1`.
  factory fit(Iterable<int> samples, {int? categories}) {
    if (categories != null && categories <= 0) {
      throw ArgumentError.value(
        categories,
        'categories',
        'Category count must be positive.',
      );
    }
    final counts = <int, int>{};
    var total = 0;
    var maxCat = -1;
    for (final k in samples) {
      if (k < 0) {
        throw ArgumentError.value(
          k,
          'samples',
          'Categorical samples must be non-negative integers.',
        );
      }
      if (categories != null && k >= categories) {
        throw ArgumentError.value(
          k,
          'samples',
          'Sample $k is outside [0, ${categories - 1}].',
        );
      }
      counts[k] = (counts[k] ?? 0) + 1;
      total++;
      if (k > maxCat) maxCat = k;
    }
    if (total == 0) {
      throw ArgumentError.value(
        samples,
        'samples',
        'Cannot fit empty samples.',
      );
    }
    final kCount = categories ?? (maxCat + 1);
    final probs = List<double>.generate(
      kCount,
      (i) => (counts[i] ?? 0) / total,
      growable: false,
    );
    return CategoricalDistribution(probs);
  }

  const new _(this._probabilities, this._cdf);

  final Float64List _probabilities;
  final Float64List _cdf;

  /// Number of categories (`upperBound + 1`).
  int get categoryCount => _probabilities.length;

  /// Unmodifiable category probability weights.
  List<double> get probabilities => List<double>.unmodifiable(_probabilities);

  @override
  int get lowerBound => 0;

  @override
  bool get isLowerBoundOpen => false;

  @override
  int get upperBound => _probabilities.length - 1;

  @override
  bool get isUpperBoundOpen => false;

  @override
  double get mean {
    var acc = 0.0;
    for (var i = 0; i < _probabilities.length; i++) {
      acc += i * _probabilities[i];
    }
    return acc;
  }

  @override
  double get median => inverseCumulativeProbability(0.5).toDouble();

  @override
  double get mode {
    var bestIdx = 0;
    var bestVal = _probabilities[0];
    for (var i = 1; i < _probabilities.length; i++) {
      if (_probabilities[i] > bestVal) {
        bestVal = _probabilities[i];
        bestIdx = i;
      }
    }
    return bestIdx.toDouble();
  }

  @override
  double get variance {
    final mu = mean;
    var acc = 0.0;
    for (var i = 0; i < _probabilities.length; i++) {
      final d = i - mu;
      acc += d * d * _probabilities[i];
    }
    return acc;
  }

  @override
  double get skewness {
    final mu = mean;
    final v = variance;
    if (v == 0.0) return double.nan;
    var m3 = 0.0;
    for (var i = 0; i < _probabilities.length; i++) {
      final d = i - mu;
      m3 += d * d * d * _probabilities[i];
    }
    return m3 / (v * sqrt(v));
  }

  @override
  double get excessKurtosis {
    final mu = mean;
    final v = variance;
    if (v == 0.0) return double.nan;
    var m4 = 0.0;
    for (var i = 0; i < _probabilities.length; i++) {
      final d = i - mu;
      final d2 = d * d;
      m4 += d2 * d2 * _probabilities[i];
    }
    return m4 / (v * v) - 3.0;
  }

  @override
  double probability(int k) =>
      k < 0 || k >= _probabilities.length ? 0.0 : _probabilities[k];

  @override
  double logProbability(int x) {
    if (x < 0 || x >= _probabilities.length) return double.negativeInfinity;
    final p = _probabilities[x];
    return p == 0.0 ? double.negativeInfinity : log(p);
  }

  @override
  double cumulativeProbability(int k) {
    if (k < 0) return 0.0;
    if (k >= upperBound) return 1.0;
    return _cdf[k];
  }

  @override
  double survival(int x) {
    if (x < 0) return 1.0;
    if (x >= upperBound) return 0.0;
    return (1.0 - _cdf[x]).clamp(0.0, 1.0);
  }

  @override
  int inverseCumulativeProbability(num probability) {
    InvalidProbabilityError.check(probability);
    if (probability == 0) return 0;
    if (probability == 1) return upperBound;
    final p = probability.toDouble();
    var low = 0;
    var high = upperBound;
    while (low < high) {
      final mid = low + ((high - low) >> 1);
      if (_cdf[mid] >= p) {
        high = mid;
      } else {
        low = mid + 1;
      }
    }
    return high;
  }

  @override
  int inverseSurvival(num probability) {
    InvalidProbabilityError.check(probability);
    if (probability == 1) return 0;
    if (probability == 0) return upperBound;
    final target = 1.0 - probability.toDouble();
    var low = 0;
    var high = upperBound;
    while (low < high) {
      final mid = low + ((high - low) >> 1);
      if (_cdf[mid] >= target) {
        high = mid;
      } else {
        low = mid + 1;
      }
    }
    return high;
  }

  @override
  int sample({Random? random}) {
    final u = (random ?? defaultRandom).nextDouble();
    var low = 0;
    var high = upperBound;
    while (low < high) {
      final mid = low + ((high - low) >> 1);
      if (_cdf[mid] > u) {
        high = mid;
      } else {
        low = mid + 1;
      }
    }
    return high;
  }

  @override
  bool operator ==(Object other) =>
      other is CategoricalDistribution &&
      const ListEquality<double>().equals(_probabilities, other._probabilities);

  @override
  int get hashCode =>
      Object.hash(CategoricalDistribution, Object.hashAll(_probabilities));

  @override
  ObjectPrinter get toStringPrinter =>
      super.toStringPrinter..addValue(_probabilities, name: 'probabilities');
}
