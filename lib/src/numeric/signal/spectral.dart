import 'dart:math' as math;
import 'dart:typed_data';

import '../../acceleration/fft/fft.dart' as acc;
import '../../special/bessel.dart';
import '../../type/types/complex.dart';

/// Window functions for spectral analysis and filter design.
enum WindowType {
  /// Uniform rectangular (boxcar) window with value `1.0`.
  rectangular,

  /// Raised cosine Hann window for smooth spectral sidelobe attenuation.
  hann,

  /// Generalized cosine Hamming window reducing the nearest sidelobe.
  hamming,

  /// Three-term cosine Blackman window with very low sidelobe leakage.
  blackman,

  /// Parametric Kaiser-Bessel window tuned via shape parameter `beta`.
  kaiser,
}

/// Computes the one-sided Discrete Fourier Transform (DFT) of a real-valued
/// [signal].
///
/// Exploits Hermitian symmetry `X[N - k] = conj(X[k])` to return the `N ~/ 2 + 1`
/// non-redundant frequency bins `[0, ..., N ~/ 2]` as a [Float64ComplexList].
/// For even-length signals, uses a half-length complex packing scheme requiring a
/// single `N ~/ 2`-point FFT.
///
/// ```dart
/// final spectrum = rfft(Float64List.fromList([1.0, 2.0, 3.0, 4.0]));
/// final recovered = irfft(spectrum);
/// ```
Float64ComplexList rfft(Float64List signal) {
  final n = signal.length;
  if (n == 0) return Float64ComplexList(0);
  if (n == 1) {
    final out = Float64ComplexList(1);
    out.data[0] = signal[0];
    return out;
  }

  if (n.isOdd) {
    final buf = Float64ComplexList(n);
    final bData = buf.data;
    for (var i = 0; i < n; i++) {
      bData[2 * i] = signal[i];
    }
    acc.Fft.fft(buffer: buf);
    final bins = n ~/ 2 + 1;
    final out = Float64ComplexList(bins);
    out.data.setRange(0, 2 * bins, bData);
    return out;
  }

  final m = n ~/ 2;
  final packed = Float64ComplexList(m);
  final pData = packed.data;
  pData.setRange(0, n, signal);
  acc.Fft.fft(buffer: packed);

  final out = Float64ComplexList(m + 1);
  final oData = out.data;
  final z0Re = pData[0];
  final z0Im = pData[1];
  oData[0] = z0Re + z0Im;
  oData[2 * m] = z0Re - z0Im;

  for (var k = 1; k < m; k++) {
    final zRe = pData[2 * k];
    final zIm = pData[2 * k + 1];
    final zcRe = pData[2 * (m - k)];
    final zcIm = pData[2 * (m - k) + 1];

    // E[k] = 0.5 * (Z[k] + conj(Z[m - k]))
    final eRe = 0.5 * (zRe + zcRe);
    final eIm = 0.5 * (zIm - zcIm);
    // O[k] = -0.5 * i * (Z[k] - conj(Z[m - k]))
    final oRe = 0.5 * (zIm + zcIm);
    final oIm = -0.5 * (zRe - zcRe);

    final angle = -2.0 * math.pi * k / n;
    final wRe = math.cos(angle);
    final wIm = math.sin(angle);

    oData[2 * k] = eRe + (wRe * oRe - wIm * oIm);
    oData[2 * k + 1] = eIm + (wRe * oIm + wIm * oRe);
  }
  return out;
}

/// Computes the inverse of [rfft], reconstructing a real-valued time-domain
/// signal from a one-sided complex [spectrum].
///
/// By default, the output length is `2 * (spectrum.length - 1)` when
/// [spectrum] is non-empty (producing an even-length signal). Pass an explicit
/// output length [n] to recover odd-length signals (`spectrum.length == n ~/ 2 + 1`).
///
/// Throws [ArgumentError] if [n] is negative or incompatible with
/// `spectrum.length`.
Float64List irfft(Float64ComplexList spectrum, {int? n}) {
  final bins = spectrum.length;
  final int outLen;
  if (n == null) {
    if (bins == 0) return Float64List(0);
    if (bins == 1) {
      throw ArgumentError(
        'Cannot infer whether 1-bin spectrum corresponds to n = 1 or ambiguous length; specify n explicitly.',
      );
    }
    outLen = 2 * (bins - 1);
  } else {
    if (n < 0) {
      throw ArgumentError.value(n, 'n', 'Length must be non-negative');
    }
    if (n == 0) {
      if (bins != 0) {
        throw ArgumentError.value(
          bins,
          'spectrum.length',
          'Expected empty spectrum for n = 0',
        );
      }
      return Float64List(0);
    }
    if (bins != n ~/ 2 + 1) {
      throw ArgumentError.value(
        bins,
        'spectrum.length',
        'Expected ${n ~/ 2 + 1} bins for n = $n, got $bins',
      );
    }
    outLen = n;
  }

  if (outLen == 1) {
    return Float64List.fromList([spectrum.data[0]]);
  }

  final sData = spectrum.data;
  final full = Float64ComplexList(outLen);
  final fData = full.data;
  fData[0] = sData[0];

  final limit = outLen.isEven ? bins - 1 : bins;
  for (var k = 1; k < limit; k++) {
    final re = sData[2 * k];
    final im = sData[2 * k + 1];
    fData[2 * k] = re;
    fData[2 * k + 1] = im;
    final mirror = 2 * (outLen - k);
    fData[mirror] = re;
    fData[mirror + 1] = -im;
  }
  if (outLen.isEven) {
    fData[2 * (bins - 1)] = sData[2 * (bins - 1)];
  }

  acc.Fft.fft(buffer: full, inverse: true);
  final result = Float64List(outLen);
  for (var i = 0; i < outLen; i++) {
    result[i] = fData[2 * i];
  }
  return result;
}

/// Generates a 1-dimensional window sequence of length [length] for the
/// specified [type].
///
/// When [periodic] is `true` (default, suitable for FFT/STFT spectral analysis),
/// divides the cosine phase by `length` (equivalently evaluating a `length + 1`
/// symmetric window without its final sample). When [periodic] is `false`
/// (suitable for symmetric FIR filter design), divides by `length - 1`.
///
/// [beta] controls the Kaiser window shape parameter (default `14.0`, higher
/// values widen the main lobe and suppress sidelobes); throws [ArgumentError]
/// if [length] is negative or [beta] is negative or non-finite for
/// [WindowType.kaiser].
Float64List window(
  WindowType type,
  int length, {
  bool periodic = true,
  double beta = 14.0,
}) => _buildWindow(type, length, periodic: periodic, beta: beta);

Float64List _buildWindow(
  WindowType type,
  int length, {
  bool periodic = true,
  double beta = 14.0,
}) {
  if (length < 0) {
    throw ArgumentError.value(length, 'length', 'Length must be non-negative');
  }
  if (type == WindowType.kaiser && (beta < 0.0 || !beta.isFinite)) {
    throw ArgumentError.value(
      beta,
      'beta',
      'Kaiser beta must be non-negative and finite',
    );
  }
  if (length == 0) return Float64List(0);
  if (length == 1) return Float64List.fromList([1.0]);

  final out = Float64List(length);
  if (type == WindowType.rectangular) {
    out.fillRange(0, length, 1.0);
    return out;
  }

  final m = periodic ? length : length - 1;
  switch (type) {
    case WindowType.rectangular:
      return out;
    case WindowType.hann:
      for (var i = 0; i < length; i++) {
        out[i] = 0.5 * (1.0 - math.cos(2.0 * math.pi * i / m));
      }
    case WindowType.hamming:
      for (var i = 0; i < length; i++) {
        out[i] = 0.54 - 0.46 * math.cos(2.0 * math.pi * i / m);
      }
    case WindowType.blackman:
      for (var i = 0; i < length; i++) {
        final phase = 2.0 * math.pi * i / m;
        out[i] = 0.42 - 0.5 * math.cos(phase) + 0.08 * math.cos(2.0 * phase);
      }
    case WindowType.kaiser:
      final half = m / 2.0;
      final invI0 = 1.0 / besselI(0, beta);
      for (var i = 0; i < length; i++) {
        final ratio = (i - half) / half;
        final arg = math.sqrt(math.max(0.0, 1.0 - ratio * ratio));
        out[i] = besselI(0, beta * arg) * invI0;
      }
  }
  return out;
}

/// Computes the Discrete Cosine Transform (DCT) of real sequence [x].
///
/// Supports DCT types `1`, `2` (default, standard orthonormal DCT-II), `3`, and
/// `4` in `O(n log n)` time via [acc.Fft.fft]. When [orthonormal] is `true`
/// (default), applies orthogonal scaling so [idct] with identical parameters is
/// the exact matrix transpose/inverse.
///
/// Throws [ArgumentError] if [type] is not in `{1, 2, 3, 4}`, or if `type == 1`
/// with fewer than 2 samples.
Float64List dct(Float64List x, {int type = 2, bool orthonormal = true}) {
  if (type < 1 || type > 4) {
    throw ArgumentError.value(type, 'type', 'DCT type must be 1, 2, 3, or 4');
  }
  final n = x.length;
  if (n == 0) return Float64List(0);
  if (n == 1) {
    if (type == 1) {
      throw ArgumentError('DCT type 1 requires input length >= 2, got $n.');
    }
    if (type == 2 || type == 3) {
      return Float64List.fromList([if (orthonormal) x[0] else 2.0 * x[0]]);
    }
    return Float64List.fromList([if (orthonormal) x[0] else math.sqrt2 * x[0]]);
  }

  switch (type) {
    case 1:
      return _dct1(x, ortho: orthonormal);
    case 2:
      return _dct2(x, ortho: orthonormal);
    case 3:
      return _dct3(x, ortho: orthonormal);
    case 4:
      return _dct4(x, ortho: orthonormal);
    default:
      throw ArgumentError.value(
        type,
        'type',
        'Unsupported DCT type',
      ); // coverage:ignore-line
  }
}

/// Computes the Inverse Discrete Cosine Transform (IDCT) of real sequence [x].
///
/// Matches the convention and normalization of [dct] for [type] in `{1, 2, 3, 4}`
/// and [orthonormal].
Float64List idct(Float64List x, {int type = 2, bool orthonormal = true}) {
  if (type < 1 || type > 4) {
    throw ArgumentError.value(type, 'type', 'IDCT type must be 1, 2, 3, or 4');
  }
  final n = x.length;
  if (n == 0) return Float64List(0);
  if (n == 1) {
    if (type == 1) {
      throw ArgumentError('IDCT type 1 requires input length >= 2, got $n.');
    }
    if (type == 2 || type == 3) {
      return Float64List.fromList([if (orthonormal) x[0] else 0.5 * x[0]]);
    }
    return Float64List.fromList([if (orthonormal) x[0] else x[0] / math.sqrt2]);
  }

  switch (type) {
    case 1:
      final res = _dct1(x, ortho: orthonormal);
      if (!orthonormal) {
        final scale = 0.5 / (n - 1);
        for (var i = 0; i < n; i++) {
          res[i] *= scale;
        }
      }
      return res;
    case 2:
      final res = _dct3(x, ortho: orthonormal);
      if (!orthonormal) {
        final scale = 0.5 / n;
        for (var i = 0; i < n; i++) {
          res[i] *= scale;
        }
      }
      return res;
    case 3:
      final res = _dct2(x, ortho: orthonormal);
      if (!orthonormal) {
        final scale = 0.5 / n;
        for (var i = 0; i < n; i++) {
          res[i] *= scale;
        }
      }
      return res;
    case 4:
      final res = _dct4(x, ortho: orthonormal);
      if (!orthonormal) {
        final scale = 0.5 / n;
        for (var i = 0; i < n; i++) {
          res[i] *= scale;
        }
      }
      return res;
    default:
      throw ArgumentError.value(
        type,
        'type',
        'Unsupported IDCT type',
      ); // coverage:ignore-line
  }
}

/// Computes the Short-Time Fourier Transform (STFT) of a real [signal].
///
/// Splits [signal] into overlapping frames of length [windowSize] spaced by
/// [hopSize] samples, multiplies each frame by a periodic [window] window
/// (using [beta] for [WindowType.kaiser]), and computes its one-sided real FFT
/// via [rfft]. When [center] is `true` (default), zero-pads `windowSize ~/ 2`
/// samples on each side so frame `t` is centered at sample `t * hopSize`.
List<Float64ComplexList> stft(
  Float64List signal, {
  int windowSize = 256,
  int hopSize = 128,
  WindowType window = WindowType.hann,
  bool center = true,
  double beta = 14.0,
}) {
  if (windowSize <= 0) {
    throw ArgumentError.value(
      windowSize,
      'windowSize',
      'Window size must be positive',
    );
  }
  if (hopSize <= 0) {
    throw ArgumentError.value(hopSize, 'hopSize', 'Hop size must be positive');
  }
  final win = _buildWindow(window, windowSize, periodic: true, beta: beta);
  final pad = center ? windowSize ~/ 2 : 0;
  final paddedLen = signal.length + 2 * pad;
  final padded = pad == 0
      ? signal
      : (Float64List(paddedLen)..setRange(pad, pad + signal.length, signal));

  if (paddedLen < windowSize) return const <Float64ComplexList>[];

  final frameCount = 1 + (paddedLen - windowSize) ~/ hopSize;
  final frames = <Float64ComplexList>[];
  final frameBuf = Float64List(windowSize);
  for (var f = 0; f < frameCount; f++) {
    final start = f * hopSize;
    for (var i = 0; i < windowSize; i++) {
      frameBuf[i] = padded[start + i] * win[i];
    }
    frames.add(rfft(frameBuf));
  }
  return frames;
}

/// Reconstructs a real time-domain signal from STFT frequency frames [frames]
/// via overlap-add synthesis.
///
/// Uses the specified [windowSize] (inferred as `2 * (bins - 1)` when omitted),
/// [hopSize], [window], and [center] trimming matching [stft]. If [length]
/// is provided, slices or zero-pads the reconstructed signal to exact [length].
Float64List istft(
  List<Float64ComplexList> frames, {
  int? windowSize,
  int hopSize = 128,
  WindowType window = WindowType.hann,
  bool center = true,
  int? length,
  double beta = 14.0,
}) {
  if (hopSize <= 0) {
    throw ArgumentError.value(hopSize, 'hopSize', 'Hop size must be positive');
  }
  if (length != null && length < 0) {
    throw ArgumentError.value(length, 'length', 'Length must be non-negative');
  }
  if (frames.isEmpty) {
    return Float64List(length ?? 0);
  }

  final bins = frames.first.length;
  final winSize =
      windowSize ??
      (bins <= 1
          ? throw ArgumentError(
              'Cannot infer windowSize from $bins frequency bins; pass windowSize explicitly.',
            )
          : 2 * (bins - 1));
  if (winSize <= 0) {
    throw ArgumentError.value(
      winSize,
      'windowSize',
      'Window size must be positive',
    );
  }
  final expectedBins = winSize ~/ 2 + 1;
  for (var f = 0; f < frames.length; f++) {
    if (frames[f].length != expectedBins) {
      throw ArgumentError(
        'Frame $f has ${frames[f].length} bins, expected $expectedBins for windowSize = $winSize.',
      );
    }
  }

  final win = _buildWindow(window, winSize, periodic: true, beta: beta);
  final fullLen = winSize + (frames.length - 1) * hopSize;
  final out = Float64List(fullLen);
  final weightSum = Float64List(fullLen);

  for (var f = 0; f < frames.length; f++) {
    final timeFrame = irfft(frames[f], n: winSize);
    final start = f * hopSize;
    for (var i = 0; i < winSize; i++) {
      final w = win[i];
      out[start + i] += timeFrame[i] * w;
      weightSum[start + i] += w * w;
    }
  }

  for (var i = 0; i < fullLen; i++) {
    final norm = weightSum[i];
    if (norm > 1e-12) {
      out[i] /= norm;
    }
  }

  final trim = center ? winSize ~/ 2 : 0;
  final unpaddedEnd = math.max(trim, fullLen - trim);
  final available = unpaddedEnd - trim;
  final targetLen = length ?? available;
  final result = Float64List(targetLen);
  final copyLen = math.min(targetLen, available);
  if (copyLen > 0) {
    result.setRange(0, copyLen, out, trim);
  }
  return result;
}

/// One-sided frequency grid and power spectral density estimate from [welchPsd].
typedef PowerSpectrum = ({Float64List frequencies, Float64List power});

/// Estimates the one-sided power spectral density (PSD) of a real [signal]
/// using Welch's averaged modified periodogram method.
///
/// Splits [signal] into overlapping segments of length [segmentLength]
/// (default `min(256, signal.length)`), optionally removes each segment mean
/// when [detrend] is `true`, multiplies by a periodic [window] window,
/// and averages the squared [rfft] magnitudes normalized by
/// `sampleRate * sum(w[i]^2)`.
///
/// Interior one-sided frequency bins are doubled (excluding DC and Nyquist for
/// even [segmentLength]) so integrating `power` over frequency matches signal
/// power via Parseval's theorem.
///
/// Throws [ArgumentError] if [signal] is empty or any parameter is invalid.
PowerSpectrum welchPsd(
  Float64List signal, {
  double sampleRate = 1.0,
  int? segmentLength,
  int? overlap,
  WindowType window = WindowType.hann,
  bool detrend = true,
  double beta = 14.0,
}) {
  if (signal.isEmpty) {
    throw ArgumentError.value(
      signal.length,
      'signal.length',
      'Signal cannot be empty.',
    );
  }
  if (!sampleRate.isFinite || sampleRate <= 0.0) {
    throw ArgumentError.value(
      sampleRate,
      'sampleRate',
      'sampleRate must be positive and finite.',
    );
  }
  final nperseg = segmentLength ?? math.min(256, signal.length);
  if (nperseg < 1 || nperseg > signal.length) {
    throw ArgumentError.value(
      nperseg,
      'segmentLength',
      'segmentLength must be between 1 and signal.length (${signal.length}).',
    );
  }
  final noverlap = overlap ?? (nperseg ~/ 2);
  if (noverlap < 0 || noverlap >= nperseg) {
    throw ArgumentError.value(
      noverlap,
      'overlap',
      'overlap must be between 0 and segmentLength - 1 (${nperseg - 1}).',
    );
  }

  final win = _buildWindow(window, nperseg, periodic: true, beta: beta);
  var winEnergy = 0.0;
  for (var i = 0; i < nperseg; i++) {
    winEnergy += win[i] * win[i];
  }
  if (winEnergy <= 0.0 || !winEnergy.isFinite) {
    throw ArgumentError('Window energy must be positive and finite.');
  }

  final step = nperseg - noverlap;
  final segCount = 1 + (signal.length - nperseg) ~/ step;
  final bins = nperseg ~/ 2 + 1;
  final psd = Float64List(bins);
  final segBuf = Float64List(nperseg);

  for (var s = 0; s < segCount; s++) {
    final start = s * step;
    var mean = 0.0;
    if (detrend) {
      for (var i = 0; i < nperseg; i++) {
        mean += signal[start + i];
      }
      mean /= nperseg;
    }
    for (var i = 0; i < nperseg; i++) {
      segBuf[i] = (signal[start + i] - mean) * win[i];
    }
    final spec = rfft(segBuf);
    final sData = spec.data;
    for (var k = 0; k < bins; k++) {
      final re = sData[2 * k];
      final im = sData[2 * k + 1];
      psd[k] += re * re + im * im;
    }
  }

  final scale = 1.0 / (segCount * sampleRate * winEnergy);
  final lastDoubled = nperseg.isEven ? bins - 1 : bins;
  for (var k = 0; k < bins; k++) {
    var factor = scale;
    if (k >= 1 && k < lastDoubled) {
      factor *= 2.0;
    }
    psd[k] *= factor;
  }

  final frequencies = Float64List(bins);
  final df = sampleRate / nperseg;
  for (var k = 0; k < bins; k++) {
    frequencies[k] = k * df;
  }
  return (frequencies: frequencies, power: psd);
}

Float64List _dct1(Float64List x, {required bool ortho}) {
  final n = x.length;
  final m = 2 * (n - 1);
  final buf = Float64ComplexList(m);
  final bData = buf.data;
  const sqrt2 = math.sqrt2;

  bData[0] = ortho ? x[0] * sqrt2 : x[0];
  bData[2 * (n - 1)] = ortho ? x[n - 1] * sqrt2 : x[n - 1];
  for (var i = 1; i < n - 1; i++) {
    bData[2 * i] = x[i];
    bData[2 * (m - i)] = x[i];
  }
  acc.Fft.fft(buffer: buf);

  final out = Float64List(n);
  if (ortho) {
    final scale = math.sqrt(0.5 / (n - 1));
    out[0] = bData[0] * scale / sqrt2;
    out[n - 1] = bData[2 * (n - 1)] * scale / sqrt2;
    for (var k = 1; k < n - 1; k++) {
      out[k] = bData[2 * k] * scale;
    }
  } else {
    for (var k = 0; k < n; k++) {
      out[k] = bData[2 * k];
    }
  }
  return out;
}

Float64List _dct2(Float64List x, {required bool ortho}) {
  final n = x.length;
  final buf = Float64ComplexList(n);
  final bData = buf.data;
  for (var m = 0; m < n; m++) {
    final target = m.isEven ? m ~/ 2 : n - 1 - m ~/ 2;
    bData[2 * target] = x[m];
  }
  acc.Fft.fft(buffer: buf);

  final out = Float64List(n);
  final step = -math.pi / (2.0 * n);
  for (var k = 0; k < n; k++) {
    final angle = step * k;
    final c = math.cos(angle);
    final s = math.sin(angle);
    out[k] = 2.0 * (c * bData[2 * k] - s * bData[2 * k + 1]);
  }
  if (ortho) {
    out[0] *= math.sqrt(0.25 / n);
    final scale = math.sqrt(0.5 / n);
    for (var k = 1; k < n; k++) {
      out[k] *= scale;
    }
  }
  return out;
}

Float64List _dct3(Float64List x, {required bool ortho}) {
  final n = x.length;
  final buf = Float64ComplexList(n);
  final bData = buf.data;
  const sqrt2 = math.sqrt2;
  bData[0] = ortho ? x[0] * sqrt2 : x[0];
  final step = math.pi / (2.0 * n);
  for (var k = 1; k < n; k++) {
    final xk = x[k];
    final angle = step * k;
    final re = xk * math.cos(angle);
    final im = xk * math.sin(angle);
    bData[2 * k] += re;
    bData[2 * k + 1] += im;
    final mk = n - k;
    bData[2 * mk] += re;
    bData[2 * mk + 1] -= im;
  }
  acc.Fft.fft(buffer: buf, inverse: true);

  final out = Float64List(n);
  final postScale = ortho ? math.sqrt(0.5 * n) : n.toDouble();
  for (var m = 0; m < n; m++) {
    final src = m.isEven ? m ~/ 2 : n - 1 - m ~/ 2;
    out[m] = bData[2 * src] * postScale;
  }
  return out;
}

Float64List _dct4(Float64List x, {required bool ortho}) {
  final n = x.length;
  final buf = Float64ComplexList(2 * n);
  final bData = buf.data;
  final preStep = -math.pi / (2.0 * n);
  for (var m = 0; m < n; m++) {
    final xm = x[m];
    final angle = preStep * m;
    bData[2 * m] = xm * math.cos(angle);
    bData[2 * m + 1] = xm * math.sin(angle);
  }
  acc.Fft.fft(buffer: buf);

  final out = Float64List(n);
  final postScale = ortho ? 2.0 * math.sqrt(0.5 / n) : 2.0;
  final baseAngle = -math.pi / (4.0 * n);
  for (var k = 0; k < n; k++) {
    final angle = baseAngle * (2 * k + 1);
    final c = math.cos(angle);
    final s = math.sin(angle);
    out[k] = postScale * (c * bData[2 * k] - s * bData[2 * k + 1]);
  }
  return out;
}
