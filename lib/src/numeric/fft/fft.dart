import 'dart:typed_data';

import 'package:more/number.dart' show Complex;

import '../../acceleration/fft/fft.dart' as acc;
import '../../acceleration/vforce/vforce.dart';
import '../../type/types/complex.dart';

/// Computes the 1-dimensional Discrete Fourier Transform (FFT) in-place on
/// [buffer].
///
/// Conceptually, the Fast Fourier Transform acts like a prism: it decomposes a
/// signal measured over time into its constituent sinusoidal frequencies and
/// their corresponding amplitudes and phases. Formally, it computes
/// `X_k = ∑_{n=0}^{N-1} x_n · exp(-2πi·k·n/N)` in O(N log N) time for arbitrary
/// signal lengths (using Cooley-Tukey radix-2 for power-of-2 lengths and
/// Bluestein's chirp Z-transform for arbitrary lengths).
///
/// If [buffer] is a [Float64ComplexList], the transform executes directly
/// in-place on its internal interleaved storage array with zero memory
/// allocations or copies.
///
/// If [buffer] is a `List<Complex>`, the transform operates in-place,
/// replacing elements with their transformed complex values.
///
/// ```dart
/// final buffer = Float64ComplexList.fromList([
///   const Complex(1.0, 0.0),
///   const Complex(1.0, 0.0),
///   const Complex(0.0, 0.0),
///   const Complex(0.0, 0.0),
/// ]);
/// fft(buffer);
/// fft(buffer, inverse: true);
/// ```
void fft(List<Complex> buffer, {bool inverse = false}) {
  if (buffer is Float64ComplexList) {
    acc.Fft.fft(buffer: buffer, inverse: inverse);
    return;
  }

  final length = buffer.length;
  if (length <= 1) return;

  final temp = Float64ComplexList(length);
  final data = temp.data;
  for (var i = 0; i < length; i++) {
    final c = buffer[i];
    data[2 * i] = c.a.toDouble();
    data[2 * i + 1] = c.b.toDouble();
  }
  acc.Fft.fft(buffer: temp, inverse: inverse);
  for (var i = 0; i < length; i++) {
    buffer[i] = Complex(data[2 * i], data[2 * i + 1]);
  }
}

/// Computes the 2-dimensional Discrete Fourier Transform in-place on flat
/// row-major [flat] buffer of dimensions [rows] x [columns].
///
/// Conceptually, 2D FFT analyzes 2D grids (such as images or spatial fields) to
/// identify directional wave patterns, textures, and spatial frequencies.
/// Formally, it computes the separable 2D DFT by transforming rows then columns
/// in O(M·N·log(M·N)) time with hardware acceleration when available.
///
/// If [flat] is a [Float64ComplexList], the transform executes directly
/// in-place on its internal interleaved storage array with zero memory
/// allocations or copies.
///
/// The dimensions [rows] and [columns] must each be a power of 2 (or zero with
/// an empty [flat] buffer), and the length of [flat] must equal
/// `rows * columns`.
///
/// ```dart
/// final image = Float64ComplexList.fromList([
///   const Complex(1.0, 0.0), const Complex(2.0, 0.0),
///   const Complex(3.0, 0.0), const Complex(4.0, 0.0),
/// ]);
/// fft2(image, rows: 2, columns: 2);
/// fft2(image, rows: 2, columns: 2, inverse: true);
/// ```
void fft2(
  List<Complex> flat, {
  required int rows,
  required int columns,
  bool inverse = false,
}) {
  if (rows < 0) {
    throw ArgumentError.value(rows, 'rows', 'Rows must be non-negative');
  }
  if (columns < 0) {
    throw ArgumentError.value(
      columns,
      'columns',
      'Columns must be non-negative',
    );
  }
  if (rows == 0 || columns == 0) {
    if (flat.isNotEmpty) {
      throw ArgumentError.value(
        flat.length,
        'flat.length',
        'Buffer must be empty when rows or columns is zero ($rows * $columns = 0)',
      );
    }
    return;
  }
  if ((rows & (rows - 1)) != 0) {
    throw ArgumentError.value(rows, 'rows', 'Rows must be a power of 2');
  }
  if ((columns & (columns - 1)) != 0) {
    throw ArgumentError.value(
      columns,
      'columns',
      'Columns must be a power of 2',
    );
  }
  final total = rows * columns;
  if (flat.length != total) {
    throw ArgumentError.value(
      flat.length,
      'flat.length',
      'Buffer length must equal rows * columns ($rows * $columns = $total)',
    );
  }

  if (flat is Float64ComplexList) {
    acc.Fft.fft2(buffer: flat, rows: rows, columns: columns, inverse: inverse);
    return;
  }

  final temp = Float64ComplexList(total);
  final data = temp.data;
  for (var i = 0; i < total; i++) {
    final c = flat[i];
    data[2 * i] = c.a.toDouble();
    data[2 * i + 1] = c.b.toDouble();
  }
  acc.Fft.fft2(buffer: temp, rows: rows, columns: columns, inverse: inverse);
  for (var i = 0; i < total; i++) {
    flat[i] = Complex(data[2 * i], data[2 * i + 1]);
  }
}

/// Mode of 1-dimensional discrete linear convolution and cross-correlation.
enum ConvolutionMode {
  /// The output is the full linear operation of length `N + M - 1`.
  full,

  /// The output has the same length as the input signal, centered with respect
  /// to the full result.
  same,

  /// The output consists only of those elements that do not rely on
  /// zero-padding, of length `max(N - M + 1, 0)`.
  valid,
}

/// Computes the 1-dimensional discrete linear convolution of [signal] and
/// [filter].
///
/// Conceptually, convolution filters or transforms an input signal by sliding
/// a filter kernel across it and computing weighted sums. Formally, it computes
/// `(s * f)[n] = ∑_p s[p] · f[n - p]` according to the chosen [mode].
///
/// ```dart
/// final signal = [1.0, 2.0, 3.0, 4.0];
/// final filter = [0.5, 0.5];
/// final full = convolve(signal, filter);
/// final valid = convolve(signal, filter, mode: ConvolutionMode.valid);
/// ```
List<double> convolve(
  Iterable<num> signal,
  Iterable<num> filter, {
  ConvolutionMode mode = ConvolutionMode.full,
}) {
  final s = _toFloat64List(signal);
  final f = _toFloat64List(filter);
  final n = s.length;
  final m = f.length;

  if (n == 0 || m == 0) return Float64List(0);

  switch (mode) {
    case ConvolutionMode.valid:
      return Vforce.convolve(signal: s, filter: f);
    case ConvolutionMode.full:
      final padded = Float64List(n + 2 * m - 2);
      padded.setRange(m - 1, m - 1 + n, s);
      return Vforce.convolve(signal: padded, filter: f);
    case ConvolutionMode.same:
      final padded = Float64List(n + 2 * m - 2);
      padded.setRange(m - 1, m - 1 + n, s);
      final full = Vforce.convolve(signal: padded, filter: f);
      final start = (m - 1) ~/ 2;
      return full.sublist(start, start + n);
  }
}

/// Computes the 1-dimensional discrete cross-correlation of [signal] and
/// [filter].
///
/// Conceptually, cross-correlation measures the similarity of two waveforms as
/// a function of the displacement of one relative to the other. Formally, for
/// [ConvolutionMode.valid] (default), it computes
/// `r[n] = ∑_{p=0}^{P-1} s[n + p] · f[p]` for valid overlap length
/// `max(signal.length - filter.length + 1, 0)`. Supports [ConvolutionMode.full]
/// and [ConvolutionMode.same] with zero-padding.
///
/// ```dart
/// final signal = [1.0, 2.0, 3.0, 4.0];
/// final pattern = [2.0, 3.0];
/// final match = correlate(signal, pattern);
/// ```
List<double> correlate(
  Iterable<num> signal,
  Iterable<num> filter, {
  ConvolutionMode mode = ConvolutionMode.valid,
}) {
  final s = _toFloat64List(signal);
  final f = _toFloat64List(filter);
  final n = s.length;
  final m = f.length;

  if (n == 0 || m == 0) return Float64List(0);

  switch (mode) {
    case ConvolutionMode.valid:
      return Vforce.correlate(signal: s, filter: f);
    case ConvolutionMode.full:
      final padded = Float64List(n + 2 * m - 2);
      padded.setRange(m - 1, m - 1 + n, s);
      return Vforce.correlate(signal: padded, filter: f);
    case ConvolutionMode.same:
      final padded = Float64List(n + 2 * m - 2);
      padded.setRange(m - 1, m - 1 + n, s);
      final full = Vforce.correlate(signal: padded, filter: f);
      final start = (m - 1) ~/ 2;
      return full.sublist(start, start + n);
  }
}

Float64List _toFloat64List(Iterable<num> input) {
  if (input is Float64List) return input;
  if (input is List<num>) {
    final len = input.length;
    final out = Float64List(len);
    for (var i = 0; i < len; i++) {
      out[i] = input[i].toDouble();
    }
    return out;
  }
  return Float64List.fromList([for (final x in input) x.toDouble()]);
}
