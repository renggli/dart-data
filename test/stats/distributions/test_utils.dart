import 'dart:math' as math;

import 'package:data/stats.dart';

/// Configurable [ContinuousDistribution] test double for exercising base-class
/// defaults and edge-case behaviors.
final class StubContinuousDistribution extends ContinuousDistribution {
  const new({
    this.mean = 0.0,
    this.mode = 0.0,
    this.variance = 1.0,
    this.skewness = 0.0,
    this.excessKurtosis = 0.0,
    this.pdf,
    this.cdf,
    this.invCdf,
    this.sampleFn,
  });

  @override
  final double mean;

  @override
  final double mode;

  @override
  final double variance;

  @override
  final double skewness;

  @override
  final double excessKurtosis;

  final double Function(double x)? pdf;
  final double Function(double x)? cdf;
  final double Function(num probability)? invCdf;
  final double Function({math.Random? random})? sampleFn;

  @override
  double probability(double x) => pdf != null ? pdf!(x) : double.nan;

  @override
  double cumulativeProbability(double x) => cdf != null ? cdf!(x) : double.nan;

  @override
  double inverseCumulativeProbability(num probability) =>
      invCdf != null ? invCdf!(probability) : double.nan;

  @override
  double sample({math.Random? random}) =>
      sampleFn != null ? sampleFn!(random: random) : double.nan;
}

/// Configurable [DiscreteDistribution] test double for exercising base-class
/// defaults, support bounds, and quantile searches.
final class StubDiscreteDistribution extends DiscreteDistribution {
  const new({
    int? lowerBound,
    bool? isLowerBoundOpen,
    int? upperBound,
    bool? isUpperBoundOpen,
    this.mean = double.nan,
    this.median = double.nan,
    this.mode = double.nan,
    this.variance = double.nan,
    this.skewness = 0.0,
    this.excessKurtosis = 0.0,
    this.pmf,
    this.cdf,
    this.survivalFn,
    this.sampleValue = 0,
  }) : customLowerBound = lowerBound,
       customIsLowerBoundOpen = isLowerBoundOpen,
       customUpperBound = upperBound,
       customIsUpperBoundOpen = isUpperBoundOpen;

  final int? customLowerBound;
  final bool? customIsLowerBoundOpen;
  final int? customUpperBound;
  final bool? customIsUpperBoundOpen;

  @override
  int get lowerBound => customLowerBound ?? super.lowerBound;

  @override
  bool get isLowerBoundOpen => customIsLowerBoundOpen ?? super.isLowerBoundOpen;

  @override
  int get upperBound => customUpperBound ?? super.upperBound;

  @override
  bool get isUpperBoundOpen => customIsUpperBoundOpen ?? super.isUpperBoundOpen;

  @override
  final double mean;

  @override
  final double median;

  @override
  final double mode;

  @override
  final double variance;

  @override
  final double skewness;

  @override
  final double excessKurtosis;

  final double Function(int k)? pmf;
  final double Function(int k)? cdf;
  final double Function(int k)? survivalFn;
  final int sampleValue;

  @override
  double probability(int k) => pmf != null ? pmf!(k) : super.probability(k);

  @override
  double cumulativeProbability(int k) =>
      cdf != null ? cdf!(k) : super.cumulativeProbability(k);

  @override
  double survival(int k) =>
      survivalFn != null ? survivalFn!(k) : super.survival(k);

  @override
  int sample({math.Random? random}) => sampleValue;
}
