import 'dart:math' as math;
import 'dart:typed_data';

import '../acceleration/fft/fft.dart';
import '../linear/vector.dart';
import '../type/data_type.dart';
import 'distributions/continuous/chi_squared.dart';
import 'hypothesis/hypothesis_test_result.dart';
import 'hypothesis/utils.dart';

/// Computes the sample autocorrelation function (ACF) at lags `0 .. maxLag`
/// using the standard biased autocovariance divisor `n`.
///
/// When [maxLag] is omitted, defaults to `min(n - 1, floor(10 * log10(n)))`.
/// For long series and large lag counts (`n > 256` and `maxLag > 32`), delegates
/// via the Wiener-Khinchin theorem to zero-padded [Fft.fft].
///
/// Throws an [ArgumentError] if [series] is empty, contains non-finite values,
/// or has zero sample variance, or a [RangeError] if [maxLag] is negative or
/// `>= series.length`.
Vector<double> autocorrelation(Iterable<num> series, {int? maxLag}) {
  final values = _extractSeries(series);
  final n = values.length;
  final lag = _resolveMaxLag(n, maxLag);
  return _acfFromValues(values, lag);
}

/// Computes the sample partial autocorrelation function (PACF) at lags
/// `0 .. maxLag` using the Durbin-Levinson recursion on [autocorrelation].
///
/// Entry `0` is `1.0`. Throws the same validation errors as [autocorrelation].
Vector<double> partialAutocorrelation(Iterable<num> series, {int? maxLag}) {
  final acfVec = autocorrelation(series, maxLag: maxLag);
  final lag = acfVec.length - 1;
  if (lag == 0) {
    return Vector<double>.fromList(const [1.0], type: DataType.float64);
  }

  final out = Float64List(lag + 1);
  out[0] = 1.0;
  var phiPrev = Float64List(lag + 1);
  var phiCurr = Float64List(lag + 1);

  for (var k = 1; k <= lag; k++) {
    var numSum = acfVec.getUnchecked(k);
    var denSum = 1.0;
    for (var j = 1; j < k; j++) {
      numSum -= phiPrev[j] * acfVec.getUnchecked(k - j);
      denSum -= phiPrev[j] * acfVec.getUnchecked(j);
    }
    if (denSum.abs() <= 1e-15) {
      break;
    }
    final phiKk = numSum / denSum;
    phiCurr[k] = phiKk;
    for (var j = 1; j < k; j++) {
      phiCurr[j] = phiPrev[j] - phiKk * phiPrev[k - j];
    }
    out[k] = phiKk;
    final tmp = phiPrev;
    phiPrev = phiCurr;
    phiCurr = tmp;
  }

  return Vector<double>.fromList(out, type: DataType.float64);
}

/// Performs the Ljung-Box portmanteau test for lack of autocorrelation up to
/// [lags].
///
/// Computes `Q = n (n + 2) ∑_{k=1}^lags r_k² / (n - k)` against `χ²(lags)`.
/// Throws an [ArgumentError] if [series] is non-finite or constant, [lags] is
/// not in `[1, series.length - 1]`, or [alpha] is not in `(0, 1)`.
HypothesisTestResult ljungBoxTest(
  Iterable<num> series, {
  int lags = 10,
  double alpha = 0.05,
}) {
  validateAlpha(alpha);
  final values = _extractSeries(series);
  final n = values.length;
  if (lags < 1 || lags >= n) {
    throw ArgumentError.value(
      lags,
      'lags',
      'Lags must satisfy 1 <= lags <= series length - 1 (${n - 1}).',
    );
  }

  final r = _acfFromValues(values, lags);
  var q = 0.0;
  for (var k = 1; k <= lags; k++) {
    final rk = r.getUnchecked(k);
    q += (rk * rk) / (n - k);
  }
  q *= n * (n + 2.0);
  final pValue = ChiSquaredDistribution(lags.toDouble())
      .survival(q)
      .clamp(0.0, 1.0);

  return HypothesisTestResult(
    testName: 'Ljung-Box test',
    statistic: q,
    pValue: pValue,
    degreesOfFreedom: lags.toDouble(),
    alpha: alpha,
  );
}

Float64List _extractSeries(Iterable<num> series) {
  final list = <double>[];
  for (final v in series) {
    final d = v.toDouble();
    if (!d.isFinite) {
      throw ArgumentError.value(
        v,
        'series',
        'Time series values must be finite.',
      );
    }
    list.add(d);
  }
  if (list.isEmpty) {
    throw ArgumentError.value(
      series,
      'series',
      'Time series must not be empty.',
    );
  }
  return Float64List.fromList(list);
}

int _resolveMaxLag(int n, int? maxLag) {
  if (maxLag != null) {
    RangeError.checkValueInInterval(maxLag, 0, n - 1, 'maxLag');
    return maxLag;
  }
  if (n <= 1) return 0;
  return math.min(n - 1, (10.0 * math.log(n) / math.ln10).floor());
}

Vector<double> _acfFromValues(Float64List values, int maxLag) {
  final n = values.length;
  var sum = 0.0;
  for (var i = 0; i < n; i++) {
    sum += values[i];
  }
  final mean = sum / n;
  final centered = Float64List(n);
  var c0 = 0.0;
  for (var i = 0; i < n; i++) {
    final d = values[i] - mean;
    centered[i] = d;
    c0 += d * d;
  }
  if (c0 == 0.0) {
    throw ArgumentError(
      'Autocorrelation is undefined for constant time series (zero variance).',
    );
  }

  final out = Float64List(maxLag + 1);
  out[0] = 1.0;

  if (n > 256 && maxLag > 32) {
    final fftLen = Fft.nextPowerOf2(value: 2 * n);
    final buf = DataType.complex.newList(fftLen);
    final data = buf.data;
    for (var i = 0; i < n; i++) {
      data[2 * i] = centered[i];
    }
    Fft.fft(buffer: buf);
    for (var i = 0; i < fftLen; i++) {
      final idx = 2 * i;
      final re = data[idx];
      final im = data[idx + 1];
      data[idx] = re * re + im * im;
      data[idx + 1] = 0.0;
    }
    Fft.fft(buffer: buf, inverse: true);
    for (var k = 1; k <= maxLag; k++) {
      out[k] = (data[2 * k] / c0).clamp(-1.0, 1.0);
    }
  } else {
    for (var k = 1; k <= maxLag; k++) {
      var ck = 0.0;
      for (var t = 0; t < n - k; t++) {
        ck += centered[t] * centered[t + k];
      }
      out[k] = (ck / c0).clamp(-1.0, 1.0);
    }
  }

  return Vector<double>.fromList(out, type: DataType.float64);
}
