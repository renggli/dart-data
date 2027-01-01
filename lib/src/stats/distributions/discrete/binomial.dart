import 'dart:math';

import 'package:more/printer.dart';

import '../../../special/beta.dart';
import '../../../special/binomial.dart';
import '../../../special/factorial.dart';
import '../../../special/utils.dart';
import '../discrete.dart';
import '../utils.dart';

/// The Binomial distribution over `{0, 1, ..., trials}` with [trials] trials and
/// [successProbability].
///
/// See https://en.wikipedia.org/wiki/Binomial_distribution.
final class BinomialDistribution extends DiscreteDistribution {
  /// A binomial distribution with [trials] trials and [successProbability].
  new(this.trials, this.successProbability) {
    if (trials < 0) {
      throw ArgumentError.value(trials, 'trials', 'Must be non-negative');
    }
    if (successProbability.isNaN ||
        successProbability < 0.0 ||
        successProbability > 1.0) {
      throw ArgumentError.value(
        successProbability,
        'successProbability',
        'Must be between 0.0 and 1.0',
      );
    }
  }

  const new _(this.trials, this.successProbability);

  /// Fits a binomial distribution to [samples] with given number of [trials].
  ///
  /// If [trials] is omitted, the maximum value in [samples] is used.
  factory fit(Iterable<num> samples, {int? trials}) {
    final stats = summarizeIntSamples(
      samples,
      minAllowed: 0,
      invalidMessage: 'Samples must be non-negative integers',
    );
    if (trials != null && trials < stats.max) {
      throw ArgumentError.value(
        trials,
        'trials',
        'Number of trials must be at least maximum sample value (${stats.max})',
      );
    }
    final actualTrials = trials ?? stats.max;
    if (actualTrials == 0) {
      return const BinomialDistribution._(0, 0.0);
    }
    final mean = stats.sum / stats.count;
    final prob = (mean / actualTrials).clamp(0.0, 1.0);
    return BinomialDistribution(actualTrials, prob);
  }

  /// Number of trials.
  final int trials;

  /// Success probability of each trial in `[0, 1]`.
  final double successProbability;

  /// Failure probability of each trial in `[0, 1]`.
  double get failureProbability => 1.0 - successProbability;

  @override
  int get lowerBound => 0;

  @override
  bool get isLowerBoundOpen => false;

  @override
  int get upperBound => trials;

  @override
  bool get isUpperBoundOpen => false;

  @override
  double get mean => trials * successProbability;

  @override
  double get median => inverseCumulativeProbability(0.5).toDouble();

  @override
  double get mode => successProbability == 1.0
      ? trials.toDouble()
      : ((trials + 1) * successProbability).floorToDouble();

  @override
  double get variance => trials * successProbability * failureProbability;

  @override
  double get skewness {
    final p = successProbability;
    final q = failureProbability;
    return trials * p * q == 0.0 ? double.nan : (q - p) / sqrt(trials * p * q);
  }

  @override
  double get excessKurtosis {
    final p = successProbability;
    final q = failureProbability;
    return trials * p * q == 0.0
        ? double.nan
        : (1.0 - 6.0 * p * q) / (trials * p * q);
  }

  @override
  double probability(int k) {
    if (k < 0 || k > trials) return 0.0;
    if (successProbability == 0.0) return k == 0 ? 1.0 : 0.0;
    if (successProbability == 1.0) return k == trials ? 1.0 : 0.0;
    return exp(logProbability(k));
  }

  @override
  double logProbability(int x) {
    if (x < 0 || x > trials) return double.negativeInfinity;
    if (successProbability == 0.0) {
      return x == 0 ? 0.0 : double.negativeInfinity;
    }
    if (successProbability == 1.0) {
      return x == trials ? 0.0 : double.negativeInfinity;
    }
    return logBinomial(trials, x) +
        x * log(successProbability) +
        (trials - x) * log1p(-successProbability);
  }

  @override
  double cumulativeProbability(int k) {
    if (k < 0) return 0.0;
    if (k >= trials) return 1.0;
    if (successProbability == 0.0) return 1.0;
    if (successProbability == 1.0) return 0.0;
    return incompleteBeta(failureProbability, trials - k, k + 1);
  }

  @override
  double survival(int x) {
    if (x < 0) return 1.0;
    if (x >= trials) return 0.0;
    if (successProbability == 0.0) return 0.0;
    if (successProbability == 1.0) return 1.0;
    return incompleteBeta(successProbability, x + 1, trials - x);
  }

  @override
  int sample({Random? random}) {
    final rng = random ?? defaultRandom;
    if (trials == 0 || successProbability == 0.0) return 0;
    if (successProbability == 1.0) return trials;
    final flipped = successProbability > 0.5;
    final prob = flipped ? failureProbability : successProbability;
    final int successes;
    if (trials <= 20) {
      var sum = 0;
      for (var i = 0; i < trials; i++) {
        if (rng.nextDouble() < prob) sum++;
      }
      successes = sum;
    } else if (trials * prob < 10.0) {
      // Exact waiting-time method via geometric gaps when trials * prob is small.
      final logQ = log1p(-prob);
      var k = 0;
      var sum = 0;
      for (;;) {
        final gap = (log(nextOpenUnit(rng)) / logQ).floor() + 1;
        sum += gap;
        if (sum > trials) break;
        k++;
      }
      successes = k;
    } else {
      successes = _sampleBtrs(trials, prob, rng);
    }
    return flipped ? trials - successes : successes;
  }

  @override
  bool operator ==(Object other) =>
      other is BinomialDistribution &&
      trials == other.trials &&
      successProbability == other.successProbability;

  @override
  int get hashCode =>
      Object.hash(BinomialDistribution, trials, successProbability);

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(trials, name: 'trials')
    ..addValue(successProbability, name: 'successProbability');
}

/// Hörmann's BTRS transformed-rejection sampler for `n * p >= 10, p <= 0.5`.
int _sampleBtrs(int n, double p, Random rng) {
  final spq = sqrt(n * p * (1.0 - p));
  final b = 1.15 + 2.53 * spq;
  final a = -0.0873 + 0.0248 * b + 0.01 * p;
  final c = n * p + 0.5;
  final alpha = (2.83 + 5.1 / b) * spq;
  final lpq = log(p / (1.0 - p));
  final m = ((n + 1) * p).floor();
  final h = logFactorial(m) + logFactorial(n - m);

  for (;;) {
    final u = rng.nextDouble() - 0.5;
    final us = 0.5 - u.abs();
    final k = ((2.0 * a / us + b) * u + c).floor();
    if (k < 0 || k > n) continue;
    final v = nextOpenUnit(rng);
    final logRatio = log(v * alpha / (a / (us * us) + b));
    final target = h - logFactorial(k) - logFactorial(n - k) + (k - m) * lpq;
    if (logRatio <= target) {
      return k;
    }
  }
}
