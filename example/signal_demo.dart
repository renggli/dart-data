import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:data/numeric.dart';

void main() {
  stdout.writeln('=== Package:Data Signal Processing & Spectral Demo ===\n');

  // 1. Real FFT & Orthonormal DCT
  stdout.writeln('1. Real FFT (rfft/irfft) & Orthonormal DCT (dct/idct)');
  const n = 16;
  final wave = Float64List.fromList([
    for (var i = 0; i < n; i++)
      math.sin(2.0 * math.pi * 2.0 * i / n) +
          0.5 * math.cos(2.0 * math.pi * 5.0 * i / n),
  ]);
  final spectrum = rfft(wave);
  final recoveredWave = irfft(spectrum, n: n);
  var rfftErr = 0.0;
  for (var i = 0; i < n; i++) {
    rfftErr = math.max(rfftErr, (wave[i] - recoveredWave[i]).abs());
  }

  final coeffs = dct(wave);
  final recoveredDct = idct(coeffs);
  var dctErr = 0.0;
  for (var i = 0; i < n; i++) {
    dctErr = math.max(dctErr, (wave[i] - recoveredDct[i]).abs());
  }
  stdout.writeln(
    '   rfft bins: ${spectrum.length}, max round-trip error: ${rfftErr.toStringAsExponential(2)}',
  );
  stdout.writeln(
    '   DCT-II max round-trip error: ${dctErr.toStringAsExponential(2)}\n',
  );

  // 2. Short-Time Fourier Transform (STFT / ISTFT)
  stdout.writeln('2. Short-Time Fourier Transform (STFT / ISTFT)');
  final chirp = Float64List.fromList([
    for (var i = 0; i < 128; i++)
      math.sin(2.0 * math.pi * 0.05 * i + 0.002 * i * i),
  ]);
  final frames = stft(
    chirp,
    windowSize: 32,
    hopSize: 16,
    windowType: WindowType.hann,
  );
  final reconstructed = istft(
    frames,
    windowSize: 32,
    hopSize: 16,
    windowType: WindowType.hann,
    length: chirp.length,
  );
  var stftErr = 0.0;
  for (var i = 0; i < chirp.length; i++) {
    stftErr = math.max(stftErr, (chirp[i] - reconstructed[i]).abs());
  }
  stdout.writeln(
    '   Frames: ${frames.length}, bins per frame: ${frames.first.length}, '
    'max error: ${stftErr.toStringAsExponential(2)}\n',
  );

  // 3. Butterworth IIR & Windowed-Sinc FIR Zero-Phase Filtering
  stdout.writeln('3. Digital Filter Design & Zero-Phase Filtering');
  const fs = 100.0;
  const sampleCount = 400;
  final cleanLow = Float64List(sampleCount);
  final noisy = Float64List(sampleCount);
  for (var i = 0; i < sampleCount; i++) {
    final t = i / fs;
    final low = math.sin(2.0 * math.pi * 3.0 * t);
    final high = 0.8 * math.sin(2.0 * math.pi * 35.0 * t);
    cleanLow[i] = low;
    noisy[i] = low + high;
  }

  final butter = designButterworth(4, cutoff: 10.0, sampleRate: fs);
  final filteredIir = filterZeroPhase(butter.b, butter.a, noisy);
  final fir = designFir(51, cutoff: 10.0, sampleRate: fs);
  final filteredFir = filterZeroPhase(fir, Float64List.fromList([1.0]), noisy);

  double interiorRms(Float64List a, Float64List b) {
    var sumSq = 0.0;
    const margin = 40;
    final count = a.length - 2 * margin;
    for (var i = margin; i < a.length - margin; i++) {
      final d = a[i] - b[i];
      sumSq += d * d;
    }
    return math.sqrt(sumSq / count);
  }

  stdout.writeln(
    '   Butterworth(4, 10 Hz) residual RMS: '
    '${interiorRms(filteredIir, cleanLow).toStringAsFixed(5)}',
  );
  stdout.writeln(
    '   FIR(51 taps, 10 Hz)   residual RMS: '
    '${interiorRms(filteredFir, cleanLow).toStringAsFixed(5)}\n',
  );

  // 4. Welch Power Spectral Density (PSD)
  stdout.writeln('4. Welch Power Spectral Density (PSD)');
  const psdFs = 128.0;
  const psdLen = 512;
  const toneFreq = 16.0;
  const toneAmp = 2.0;
  final tone = Float64List.fromList([
    for (var i = 0; i < psdLen; i++)
      toneAmp * math.sin(2.0 * math.pi * toneFreq * i / psdFs),
  ]);
  final psd = welchPsd(tone, sampleRate: psdFs, segmentLength: 128);
  var peakIdx = 0;
  var totalPower = 0.0;
  final df = psd.frequencies[1] - psd.frequencies[0];
  for (var k = 0; k < psd.power.length; k++) {
    if (psd.power[k] > psd.power[peakIdx]) peakIdx = k;
    totalPower += psd.power[k] * df;
  }
  stdout.writeln(
    '   Peak frequency: ${psd.frequencies[peakIdx].toStringAsFixed(2)} Hz '
    '(expected: $toneFreq Hz)',
  );
  stdout.writeln(
    '   Integrated power: ${totalPower.toStringAsFixed(4)} '
    '(expected A^2/2 = ${(0.5 * toneAmp * toneAmp).toStringAsFixed(4)})',
  );
}
