import '../distribution.dart';

/// Abstract base class for continuous probability distributions over [double].
abstract base class ContinuousDistribution extends Distribution<double> {
  /// Abstract constant constructor for subclassing [ContinuousDistribution].
  const new();

  @override
  double get median => inverseCumulativeProbability(0.5);

  @override
  double get lowerBound => double.negativeInfinity;

  @override
  bool get isLowerBoundOpen => lowerBound == double.negativeInfinity;

  @override
  double get upperBound => double.infinity;

  @override
  bool get isUpperBoundOpen => upperBound == double.infinity;
}
