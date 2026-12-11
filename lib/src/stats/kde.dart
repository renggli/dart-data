import 'dart:math' as math;
import 'dart:typed_data';

import 'package:collection/collection.dart' show ListEquality;
import 'package:meta/meta.dart';
import 'package:more/printer.dart' show ObjectPrinter, ToStringPrinter;

import 'descriptive.dart';

/// Kernel smoothing functions supported by [KernelDensity].
enum KernelType {
  /// Standard Gaussian kernel `K(u) = exp(-u² / 2) / √(2π)`.
  gaussian,

  /// Compact-support Epanechnikov kernel `K(u) = 3(1 - u²) / 4` for `|u| <= 1`.
  epanechnikov,
}

/// Non-parametric univariate Kernel Density Estimator (KDE).
///
/// Estimates the smooth probability density function `f_hat(x)` of an observed
/// sample `{x_1, ..., x_n}` as `(1 / (n h)) ∑ K((x - x_i) / h)`.
///
/// ```dart
/// final kde = KernelDensity.fit([-1.2, -0.4, 0.1, 0.5, 1.3]);
/// print(kde.density(0.0));
/// ```
@immutable
final class KernelDensity with ToStringPrinter {
  /// Fits a [KernelDensity] estimator to [samples] using [kernel] and smoothing
  /// [bandwidth].
  ///
  /// When [bandwidth] is omitted, uses Silverman's rule of thumb:
  /// `h = 0.9 * min(std, IQR / 1.3489795) * n^(-1/5)`.
  ///
  /// Throws an [ArgumentError] if [samples] is empty, contains non-finite
  /// values, if an explicit [bandwidth] is not finite and positive, or if a
  /// default Silverman bandwidth cannot be computed from zero-spread samples.
  factory fit(
    Iterable<num> samples, {
    KernelType kernel = KernelType.gaussian,
    double? bandwidth,
  }) {
    final values = <double>[];
    for (final v in samples) {
      final d = v.toDouble();
      if (!d.isFinite) {
        throw ArgumentError.value(v, 'samples', 'Samples must be finite.');
      }
      values.add(d == 0.0 ? 0.0 : d);
    }
    if (values.isEmpty) {
      throw ArgumentError.value(
        samples,
        'samples',
        'Samples must not be empty.',
      );
    }

    final n = values.length;
    final double h;
    if (bandwidth != null) {
      if (!bandwidth.isFinite || bandwidth <= 0.0) {
        throw ArgumentError.value(
          bandwidth,
          'bandwidth',
          'Bandwidth must be finite and strictly positive.',
        );
      }
      h = bandwidth;
    } else {
      if (n < 2) {
        throw ArgumentError(
          'At least 2 samples are required to estimate default Silverman bandwidth.',
        );
      }
      final std = values.standardDeviation();
      final iqrScaled = values.interquartileRange() / 1.3489795003921634;
      final spread = (std > 0.0 && iqrScaled > 0.0)
          ? math.min(std, iqrScaled)
          : math.max(std, iqrScaled);
      if (!spread.isFinite || spread <= 0.0) {
        throw ArgumentError(
          'Cannot estimate default bandwidth for constant samples; specify bandwidth explicitly.',
        );
      }
      h = 0.9 * spread * math.pow(n, -0.2);
    }

    return KernelDensity._(Float64List.fromList(values), kernel, h);
  }

  const new _(this._samples, this.kernel, this.bandwidth);

  /// Smoothing kernel function.
  final KernelType kernel;

  /// Smoothing bandwidth `h > 0`.
  final double bandwidth;

  final Float64List _samples;

  /// Unmodifiable view of the training sample points.
  List<double> get samples => List<double>.unmodifiable(_samples);

  /// Number of training samples.
  int get sampleCount => _samples.length;

  /// Evaluates the estimated probability density `f_hat(x)` at [x].
  double density(double x) {
    if (x.isNaN) return double.nan;
    if (x.isInfinite) return 0.0;
    final n = _samples.length;
    final invH = 1.0 / bandwidth;
    switch (kernel) {
      case KernelType.gaussian:
        var sum = 0.0;
        for (var i = 0; i < n; i++) {
          final u = (x - _samples[i]) * invH;
          sum += math.exp(-0.5 * u * u);
        }
        return sum * invH / (n * _sqrt2Pi);

      case KernelType.epanechnikov:
        var sum = 0.0;
        for (var i = 0; i < n; i++) {
          final u = (x - _samples[i]) * invH;
          if (u.abs() <= 1.0) {
            sum += 1.0 - u * u;
          }
        }
        return 0.75 * sum * invH / n;
    }
  }

  /// Evaluates `log(density(x))`, using log-sum-exp stabilization for the
  /// Gaussian kernel to prevent deep-tail underflow.
  double logDensity(double x) {
    if (x.isNaN) return double.nan;
    if (x.isInfinite) return double.negativeInfinity;
    switch (kernel) {
      case KernelType.gaussian:
        final n = _samples.length;
        final invH = 1.0 / bandwidth;
        var maxExp = double.negativeInfinity;
        final exponents = Float64List(n);
        for (var i = 0; i < n; i++) {
          final u = (x - _samples[i]) * invH;
          final e = -0.5 * u * u;
          exponents[i] = e;
          if (e > maxExp) maxExp = e;
        }
        var sumExp = 0.0;
        for (var i = 0; i < n; i++) {
          sumExp += math.exp(exponents[i] - maxExp);
        }
        return maxExp + math.log(sumExp) - math.log(n * bandwidth * _sqrt2Pi);

      case KernelType.epanechnikov:
        final d = density(x);
        return d <= 0.0 ? double.negativeInfinity : math.log(d);
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KernelDensity &&
          kernel == other.kernel &&
          bandwidth == other.bandwidth &&
          const ListEquality<double>().equals(_samples, other._samples);

  @override
  int get hashCode =>
      Object.hash(KernelDensity, kernel, bandwidth, Object.hashAll(_samples));

  @override
  ObjectPrinter get toStringPrinter => super.toStringPrinter
    ..addValue(kernel.name, name: 'kernel')
    ..addValue(bandwidth, name: 'bandwidth')
    ..addValue(_samples.length, name: 'sampleCount');
}

final double _sqrt2Pi = math.sqrt(2.0 * math.pi);
