import 'dart:math' as math;

import '../distributions/errors.dart';

/// Supported multiple-hypothesis testing correction procedures.
enum MultipleTestingMethod {
  /// Bonferroni single-step family-wise error rate (FWER) correction:
  /// `p_adj[i] = min(1, m * p[i])`.
  bonferroni,

  /// Holm-Bonferroni step-down FWER correction:
  /// uniformly more powerful than Bonferroni under arbitrary dependence.
  holm,

  /// Benjamini-Hochberg step-up false discovery rate (FDR) correction under
  /// independence or positive regression dependence.
  benjaminiHochberg,

  /// Benjamini-Yekutieli step-up FDR correction valid under arbitrary
  /// dependence across test statistics.
  benjaminiYekutieli,
}

/// Adjusts [pValues] for multiple hypothesis testing using [method].
///
/// Controls either the family-wise error rate ([MultipleTestingMethod.bonferroni],
/// [MultipleTestingMethod.holm]) or the false discovery rate
/// ([MultipleTestingMethod.benjaminiHochberg],
/// [MultipleTestingMethod.benjaminiYekutieli]). Returns a fixed-length list in
/// the original order of [pValues], preserving empty inputs.
///
/// Throws an [InvalidProbabilityError] if any p-value is non-finite or outside
/// `[0, 1]`.
///
/// ```dart
/// final raw = [0.01, 0.04, 0.03, 0.005];
/// final adj = adjustPValues(raw);
/// // [0.02, 0.04, 0.04, 0.02]
/// ```
List<double> adjustPValues(
  Iterable<double> pValues, {
  MultipleTestingMethod method = MultipleTestingMethod.benjaminiHochberg,
}) {
  final raw = <double>[];
  for (final p in pValues) {
    InvalidProbabilityError.check(p);
    raw.add(p == 0.0 ? 0.0 : p);
  }
  final m = raw.length;
  if (m == 0) return const <double>[];

  final adjusted = List<double>.filled(m, 0.0, growable: false);
  switch (method) {
    case MultipleTestingMethod.bonferroni:
      for (var i = 0; i < m; i++) {
        adjusted[i] = math.min(1.0, raw[i] * m);
      }
      return adjusted;

    case MultipleTestingMethod.holm:
      final order = List<int>.generate(m, (i) => i, growable: false)
        ..sort((a, b) => raw[a].compareTo(raw[b]));
      var runningMax = 0.0;
      for (var k = 0; k < m; k++) {
        final idx = order[k];
        final candidate = math.min(1.0, raw[idx] * (m - k));
        if (candidate > runningMax) runningMax = candidate;
        adjusted[idx] = runningMax;
      }
      return adjusted;

    case MultipleTestingMethod.benjaminiHochberg:
      return _stepUpFdr(raw, adjusted, 1.0);

    case MultipleTestingMethod.benjaminiYekutieli:
      var harmonic = 0.0;
      for (var i = 1; i <= m; i++) {
        harmonic += 1.0 / i;
      }
      return _stepUpFdr(raw, adjusted, harmonic);
  }
}

List<double> _stepUpFdr(
  List<double> raw,
  List<double> adjusted,
  double multiplier,
) {
  final m = raw.length;
  final order = List<int>.generate(m, (i) => i, growable: false)
    ..sort((a, b) => raw[a].compareTo(raw[b]));
  var runningMin = 1.0;
  for (var k = m - 1; k >= 0; k--) {
    final idx = order[k];
    final candidate = math.min(1.0, raw[idx] * multiplier * m / (k + 1));
    if (candidate < runningMin) runningMin = candidate;
    adjusted[idx] = runningMin;
  }
  return adjusted;
}
