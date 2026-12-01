import 'dart:math' as math;
import 'dart:typed_data';

import '../../type/utils/memory.dart';

/// Pure Dart SIMD-accelerated reference implementation of vectorized math,
/// reductions, and signal processing routines.
///
/// Uses [Float64x2] and aligned [Float64x2List] views to accelerate square
/// roots, reductions, convolution, and cross-correlation across Dart VM, JS,
/// and Wasm targets while preserving overflow and non-finite edge semantics.
abstract final class VforceDart {
  /// Computes elementwise sine: `output[i] = sin(input[i])`.
  static void vsin({
    required Float64List input,
    required Float64List output,
    required int n,
  }) {
    for (var i = 0; i < n; i++) {
      output[i] = math.sin(input[i]);
    }
  }

  /// Computes elementwise cosine: `output[i] = cos(input[i])`.
  static void vcos({
    required Float64List input,
    required Float64List output,
    required int n,
  }) {
    for (var i = 0; i < n; i++) {
      output[i] = math.cos(input[i]);
    }
  }

  /// Computes elementwise exponential: `output[i] = exp(input[i])`.
  static void vexp({
    required Float64List input,
    required Float64List output,
    required int n,
  }) {
    for (var i = 0; i < n; i++) {
      output[i] = math.exp(input[i]);
    }
  }

  /// Computes elementwise natural logarithm: `output[i] = ln(input[i])`.
  static void vlog({
    required Float64List input,
    required Float64List output,
    required int n,
  }) {
    for (var i = 0; i < n; i++) {
      output[i] = math.log(input[i]);
    }
  }

  /// Computes elementwise square root: `output[i] = sqrt(input[i])`.
  static void vsqrt({
    required Float64List input,
    required Float64List output,
    required int n,
  }) {
    if (n <= 0) return;
    var i = 0;
    if (n >= 2) {
      if ((input.offsetInBytes & 15) == 0 && (output.offsetInBytes & 15) == 0) {
        final pairs = n >> 1;
        final inSimd = Float64x2List.view(
          input.buffer,
          input.offsetInBytes,
          pairs,
        );
        final outSimd = Float64x2List.view(
          output.buffer,
          output.offsetInBytes,
          pairs,
        );
        for (var p = 0; p < pairs; p++) {
          outSimd[p] = inSimd[p].sqrt();
        }
        i = pairs << 1;
      } else {
        for (; i + 1 < n; i += 2) {
          final s = Float64x2(input[i], input[i + 1]).sqrt();
          output[i] = s.x;
          output[i + 1] = s.y;
        }
      }
    }
    if (i < n) {
      output[i] = math.sqrt(input[i]);
    }
  }

  /// Computes elementwise power: `output[i] = pow(base[i], exponent[i])`.
  static void vpow({
    required Float64List base,
    required Float64List exponent,
    required Float64List output,
    required int n,
  }) {
    for (var i = 0; i < n; i++) {
      output[i] = math.pow(base[i], exponent[i]).toDouble();
    }
  }

  /// Computes the arithmetic sum of vector elements.
  static double sum({required Float64List x, required int n}) {
    if (n <= 0) return 0.0;
    var i = 0;
    var total = 0.0;
    if (n >= 4) {
      if ((x.offsetInBytes & 15) != 0) {
        total = x[0];
        i = 1;
      }
      final pairs = (n - i) >> 1;
      if (pairs > 0) {
        final simd = Float64x2List.view(
          x.buffer,
          x.offsetInBytes + (i << 3),
          pairs,
        );
        var acc0 = Float64x2.zero();
        var acc1 = Float64x2.zero();
        var p = 0;
        for (; p + 1 < pairs; p += 2) {
          acc0 += simd[p];
          acc1 += simd[p + 1];
        }
        if (p < pairs) {
          acc0 += simd[p];
        }
        final combined = acc0 + acc1;
        total += combined.x + combined.y;
        i += pairs << 1;
      }
    }
    for (; i < n; i++) {
      total += x[i];
    }
    return total;
  }

  /// Computes the arithmetic mean of vector elements.
  static double mean({required Float64List x, required int n}) {
    if (n == 0) return double.nan;
    final avg = sum(x: x, n: n) / n;
    if (avg.isFinite) return avg;
    for (var i = 0; i < n; i++) {
      if (!x[i].isFinite) return avg;
    }
    var welfordMean = 0.0;
    for (var i = 0; i < n; i++) {
      welfordMean += (x[i] - welfordMean) / (i + 1);
    }
    return welfordMean;
  }

  /// Computes the sample or population variance of vector elements.
  static double variance({
    required Float64List x,
    required int n,
    required bool population,
  }) {
    if (n == 0 || (!population && n < 2)) return double.nan;
    final avg = mean(x: x, n: n);
    if (!avg.isFinite) return double.nan;

    var sumSq = 0.0;
    var i = 0;
    if (n >= 4) {
      if ((x.offsetInBytes & 15) != 0) {
        final d0 = x[0] - avg;
        sumSq = d0 * d0;
        i = 1;
      }
      final pairs = (n - i) >> 1;
      if (pairs > 0) {
        final simd = Float64x2List.view(
          x.buffer,
          x.offsetInBytes + (i << 3),
          pairs,
        );
        final avg2 = Float64x2.splat(avg);
        var acc0 = Float64x2.zero();
        var acc1 = Float64x2.zero();
        var p = 0;
        for (; p + 1 < pairs; p += 2) {
          final d0 = simd[p] - avg2;
          final d1 = simd[p + 1] - avg2;
          acc0 += d0 * d0;
          acc1 += d1 * d1;
        }
        if (p < pairs) {
          final d = simd[p] - avg2;
          acc0 += d * d;
        }
        final combined = acc0 + acc1;
        sumSq += combined.x + combined.y;
        i += pairs << 1;
      }
    }
    for (; i < n; i++) {
      final diff = x[i] - avg;
      sumSq += diff * diff;
    }
    final divisor = population ? n : n - 1;
    if (sumSq.isFinite) {
      return sumSq / divisor;
    }
    var maxDiff = 0.0;
    for (var j = 0; j < n; j++) {
      final ad = (x[j] - avg).abs();
      if (!ad.isFinite) return double.nan;
      if (ad > maxDiff) maxDiff = ad;
    }
    if (maxDiff == 0.0) return 0.0;
    var scaledSumSq = 0.0;
    for (var j = 0; j < n; j++) {
      final d = (x[j] - avg) / maxDiff;
      scaledSumSq += d * d;
    }
    return maxDiff * maxDiff * (scaledSumSq / divisor);
  }

  /// Computes valid 1D linear convolution:
  /// `output[n] = sum_{p=0}^{P-1} signal[n + p] * filter[P - 1 - p]`.
  static void convolve({
    required Float64List signal,
    required Float64List filter,
    required Float64List output,
    required int resultLength,
  }) {
    if (resultLength <= 0) return;
    final fLen = filter.length;
    final sLen = signal.length;
    final needsCopy =
        hasOverlap(output, 0, signal, 0, resultLength, sLen) ||
        hasOverlap(output, 0, filter, 0, resultLength, fLen);
    final target = needsCopy ? Float64List(resultLength) : output;
    if (fLen >= 4) {
      final revFilter = Float64List(fLen);
      for (var p = 0; p < fLen; p++) {
        revFilter[p] = filter[fLen - 1 - p];
      }
      for (var n = 0; n < resultLength; n++) {
        target[n] = _simdDot(signal, n, revFilter, fLen);
      }
    } else {
      for (var n = 0; n < resultLength; n++) {
        var s = 0.0;
        for (var p = 0; p < fLen; p++) {
          s += signal[n + p] * filter[fLen - 1 - p];
        }
        target[n] = s;
      }
    }
    if (needsCopy) {
      output.setRange(0, resultLength, target);
    }
  }

  /// Computes valid 1D cross-correlation:
  /// `output[n] = sum_{p=0}^{P-1} signal[n + p] * filter[p]`.
  static void correlate({
    required Float64List signal,
    required Float64List filter,
    required Float64List output,
    required int resultLength,
  }) {
    if (resultLength <= 0) return;
    final fLen = filter.length;
    final sLen = signal.length;
    final needsCopy =
        hasOverlap(output, 0, signal, 0, resultLength, sLen) ||
        hasOverlap(output, 0, filter, 0, resultLength, fLen);
    final target = needsCopy ? Float64List(resultLength) : output;
    if (fLen >= 4) {
      for (var n = 0; n < resultLength; n++) {
        target[n] = _simdDot(signal, n, filter, fLen);
      }
    } else {
      for (var n = 0; n < resultLength; n++) {
        var s = 0.0;
        for (var p = 0; p < fLen; p++) {
          s += signal[n + p] * filter[p];
        }
        target[n] = s;
      }
    }
    if (needsCopy) {
      output.setRange(0, resultLength, target);
    }
  }

  static double _simdDot(
    Float64List a,
    int aOffset,
    Float64List b,
    int length,
  ) {
    var acc0 = Float64x2.zero();
    var acc1 = Float64x2.zero();
    var i = 0;
    final aByteOffset = a.offsetInBytes + (aOffset << 3);
    if ((aByteOffset & 15) == 0 && (b.offsetInBytes & 15) == 0) {
      final pairs = length >> 1;
      final aSimd = Float64x2List.view(a.buffer, aByteOffset, pairs);
      final bSimd = Float64x2List.view(b.buffer, b.offsetInBytes, pairs);
      var p = 0;
      for (; p + 1 < pairs; p += 2) {
        acc0 += aSimd[p] * bSimd[p];
        acc1 += aSimd[p + 1] * bSimd[p + 1];
      }
      if (p < pairs) {
        acc0 += aSimd[p] * bSimd[p];
      }
      i = pairs << 1;
    } else {
      for (; i + 3 < length; i += 4) {
        final aIdx = aOffset + i;
        acc0 += Float64x2(a[aIdx], a[aIdx + 1]) * Float64x2(b[i], b[i + 1]);
        acc1 +=
            Float64x2(a[aIdx + 2], a[aIdx + 3]) * Float64x2(b[i + 2], b[i + 3]);
      }
      if (i + 1 < length) {
        final aIdx = aOffset + i;
        acc0 += Float64x2(a[aIdx], a[aIdx + 1]) * Float64x2(b[i], b[i + 1]);
        i += 2;
      }
    }
    final combined = acc0 + acc1;
    var sum = combined.x + combined.y;
    if (i < length) {
      sum += a[aOffset + i] * b[i];
    }
    return sum;
  }
}
