import 'dart:math' as math;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/numeric.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../../test_utils.dart';

Float64List _naiveDct(Float64List x, int type, bool ortho) {
  final n = x.length;
  final out = Float64List(n);
  if (type == 1) {
    final scale = math.sqrt(0.5 / (n - 1));
    for (var k = 0; k < n; k++) {
      var sum = x[0] + (k.isEven ? x[n - 1] : -x[n - 1]);
      if (ortho) {
        sum =
            x[0] * math.sqrt2 + (k.isEven ? x[n - 1] : -x[n - 1]) * math.sqrt2;
      }
      for (var m = 1; m < n - 1; m++) {
        sum += 2.0 * x[m] * math.cos(math.pi * m * k / (n - 1));
      }
      if (ortho) {
        final alphaK = (k == 0 || k == n - 1) ? 1.0 / math.sqrt2 : 1.0;
        out[k] = sum * alphaK * scale;
      } else {
        out[k] = sum;
      }
    }
  } else if (type == 2) {
    for (var k = 0; k < n; k++) {
      var sum = 0.0;
      for (var m = 0; m < n; m++) {
        sum += 2.0 * x[m] * math.cos(math.pi * k * (2 * m + 1) / (2.0 * n));
      }
      if (ortho) {
        sum *= k == 0 ? math.sqrt(0.25 / n) : math.sqrt(0.5 / n);
      }
      out[k] = sum;
    }
  } else if (type == 3) {
    for (var m = 0; m < n; m++) {
      var sum = ortho ? x[0] * math.sqrt2 : x[0];
      for (var k = 1; k < n; k++) {
        sum += 2.0 * x[k] * math.cos(math.pi * k * (2 * m + 1) / (2.0 * n));
      }
      out[m] = ortho ? sum * math.sqrt(0.5 / n) : sum;
    }
  } else {
    final scale = ortho ? math.sqrt(0.5 / n) : 1.0;
    for (var k = 0; k < n; k++) {
      var sum = 0.0;
      for (var m = 0; m < n; m++) {
        sum +=
            2.0 *
            x[m] *
            math.cos(math.pi * (2 * m + 1) * (2 * k + 1) / (4.0 * n));
      }
      out[k] = sum * scale;
    }
  }
  return out;
}

void main() {
  group('rfft and irfft', () {
    test('handles lengths 0 and 1 and validates arguments', () {
      final emptySpec = rfft(Float64List(0));
      check(emptySpec).isEmpty;
      check(irfft(emptySpec)).isEmpty;
      check(irfft(emptySpec, n: 0)).isEmpty;

      final oneSpec = rfft(Float64List.fromList([7.5]));
      check(oneSpec.length).equals(1);
      check(oneSpec[0].a).isCloseTo(7.5, 1e-12);
      check(oneSpec[0].b).equals(0.0);
      final oneRec = irfft(oneSpec, n: 1);
      check(oneRec.length).equals(1);
      check(oneRec[0]).isCloseTo(7.5, 1e-12);

      check(() => irfft(oneSpec)).throws<ArgumentError>();
      check(() => irfft(oneSpec, n: -1)).throws<ArgumentError>();
      check(() => irfft(oneSpec, n: 0)).throws<ArgumentError>();
      check(() => irfft(oneSpec, n: 4)).throws<ArgumentError>();
    });

    accelerationTest(
      'matches full fft across even, odd, and prime lengths',
      () {
        for (final n in [2, 3, 4, 5, 7, 8, 11, 16, 17, 32]) {
          final sig = Float64List.fromList([
            for (var i = 0; i < n; i++)
              math.sin(0.37 * i + 0.2) + 0.5 * math.cos(1.13 * i),
          ]);
          final spec = rfft(sig);
          check(spec.length).equals(n ~/ 2 + 1);

          final full = Float64ComplexList.fromList([
            for (var i = 0; i < n; i++) Complex(sig[i], 0.0),
          ]);
          fft(full);

          for (var k = 0; k < spec.length; k++) {
            check(spec[k].a).isCloseTo(full[k].a, 1e-10);
            check(spec[k].b).isCloseTo(full[k].b, 1e-10);
          }

          final recovered = n.isEven ? irfft(spec) : irfft(spec, n: n);
          check(recovered.length).equals(n);
          for (var i = 0; i < n; i++) {
            check(recovered[i]).isCloseTo(sig[i], 1e-10);
          }
        }
      },
      isSupported: Fft.isAvailable,
    );
  });

  group('window', () {
    test('generates periodic and symmetric windows for all types', () {
      check(window(WindowType.hann, 0)).isEmpty;
      check(window(WindowType.hamming, 1)).deepEquals([1.0]);
      check(() => window(WindowType.hann, -1)).throws<ArgumentError>();
      check(() => window(WindowType.kaiser, 4, beta: -1.0))
          .throws<ArgumentError>();
      check(() => window(WindowType.kaiser, 4, beta: double.nan))
          .throws<ArgumentError>();

      final rect = window(WindowType.rectangular, 5);
      check(rect).deepEquals([1.0, 1.0, 1.0, 1.0, 1.0]);

      // Symmetric Hann has zeros at both endpoints; periodic ends non-zero.
      final hannSym = window(WindowType.hann, 5, periodic: false);
      check(hannSym[0]).isCloseTo(0.0, 1e-12);
      check(hannSym[2]).isCloseTo(1.0, 1e-12);
      check(hannSym[4]).isCloseTo(0.0, 1e-12);
      final hannPer = window(WindowType.hann, 4, periodic: true);
      check(hannPer[0]).isCloseTo(0.0, 1e-12);
      check(hannPer[1]).isCloseTo(0.5, 1e-12);
      check(hannPer[2]).isCloseTo(1.0, 1e-12);
      check(hannPer[3]).isCloseTo(0.5, 1e-12);

      // Hamming endpoints ~ 0.08, peak 1.0.
      final hamSym = window(WindowType.hamming, 5, periodic: false);
      check(hamSym[0]).isCloseTo(0.08, 1e-12);
      check(hamSym[2]).isCloseTo(1.0, 1e-12);
      check(hamSym[4]).isCloseTo(0.08, 1e-12);

      // Blackman symmetric endpoints ~ 0, center 1.0.
      final blkSym = window(WindowType.blackman, 5, periodic: false);
      check(blkSym[0]).isCloseTo(0.0, 1e-12);
      check(blkSym[2]).isCloseTo(1.0, 1e-12);
      check(blkSym[4]).isCloseTo(0.0, 1e-12);

      // Kaiser beta=0 equals rectangular; beta=8.6 symmetric peaks at center.
      final k0 = window(WindowType.kaiser, 5, periodic: false, beta: 0.0);
      for (final v in k0) {
        check(v).isCloseTo(1.0, 1e-12);
      }
      final k8 = window(WindowType.kaiser, 5, periodic: false, beta: 8.6);
      check(k8[2]).isCloseTo(1.0, 1e-12);
      check(k8[0]).isCloseTo(k8[4], 1e-12);
      check(k8[0]).isLessThan(0.1);
    });
  });

  group('dct and idct', () {
    test('handles empty, length-1, and invalid types', () {
      check(dct(Float64List(0))).isEmpty;
      check(idct(Float64List(0))).isEmpty;
      check(() => dct(Float64List(2), type: 0)).throws<ArgumentError>();
      check(() => idct(Float64List(2), type: 5)).throws<ArgumentError>();
      check(() => dct(Float64List(1), type: 1)).throws<ArgumentError>();
      check(() => idct(Float64List(1), type: 1)).throws<ArgumentError>();

      final x1 = Float64List.fromList([3.5]);
      for (final type in [2, 3, 4]) {
        for (final ortho in [true, false]) {
          final fwd = dct(x1, type: type, ortho: ortho);
          final inv = idct(fwd, type: type, ortho: ortho);
          check(inv[0]).isCloseTo(3.5, 1e-12);
        }
      }
    });

    accelerationTest(
      'matches naive O(n^2) DFT-free definition and round-trips for types 1..4',
      () {
        for (final n in [4, 7, 8, 13]) {
          final x = Float64List.fromList([
            for (var i = 0; i < n; i++) math.sin(0.5 * i) + (i - 2) * 0.3,
          ]);
          for (final type in [1, 2, 3, 4]) {
            for (final ortho in [true, false]) {
              final expected = _naiveDct(x, type, ortho);
              final got = dct(x, type: type, ortho: ortho);
              for (var k = 0; k < n; k++) {
                check(got[k]).isCloseTo(expected[k], 1e-10);
              }
              final rec = idct(got, type: type, ortho: ortho);
              for (var k = 0; k < n; k++) {
                check(rec[k]).isCloseTo(x[k], 1e-10);
              }
            }
          }
        }
      },
      isSupported: Fft.isAvailable,
    );
  });

  group('stft and istft', () {
    accelerationTest(
      'reconstructs COLA signals with Hann, Hamming, and uncentered windows',
      () {
        final sig = Float64List.fromList([
          for (var i = 0; i < 64; i++)
            math.sin(2.0 * math.pi * i / 16.0) +
                0.3 * math.cos(2.0 * math.pi * i / 7.0),
        ]);
        final frames = stft(
          sig,
          windowSize: 16,
          hopSize: 8,
          windowType: WindowType.hann,
        );
        check(frames.isNotEmpty).isTrue;
        final rec = istft(
          frames,
          hopSize: 8,
          windowType: WindowType.hann,
          length: sig.length,
        );
        check(rec.length).equals(sig.length);
        for (var i = 0; i < sig.length; i++) {
          check(rec[i]).isCloseTo(sig[i], 1e-10);
        }

        // Default inferred length and uncentered STFT/ISTFT.
        final rectFrames = stft(
          sig,
          windowSize: 16,
          hopSize: 16,
          windowType: WindowType.rectangular,
          center: false,
        );
        final rectRec = istft(
          rectFrames,
          windowSize: 16,
          hopSize: 16,
          windowType: WindowType.rectangular,
          center: false,
        );
        for (var i = 0; i < sig.length; i++) {
          check(rectRec[i]).isCloseTo(sig[i], 1e-10);
        }
      },
      isSupported: Fft.isAvailable,
    );

    test('validates arguments and handles empty/short signals', () {
      check(() => stft(Float64List(8), windowSize: 0)).throws<ArgumentError>();
      check(() => stft(Float64List(8), hopSize: 0)).throws<ArgumentError>();
      check(
        stft(Float64List(8), windowSize: 8, hopSize: 4, center: false).length,
      ).equals(1);
      check(stft(Float64List(4), windowSize: 16, hopSize: 8, center: false))
          .isEmpty;
      check(istft(const [], length: 4)).deepEquals([0.0, 0.0, 0.0, 0.0]);
      check(() => istft(const [], hopSize: 0)).throws<ArgumentError>();
      check(() => istft(const [], length: -1)).throws<ArgumentError>();
      check(() => istft([Float64ComplexList(1)], hopSize: 1))
          .throws<ArgumentError>();
      check(() => istft([Float64ComplexList(3)], windowSize: 0, hopSize: 1))
          .throws<ArgumentError>();
      check(
        () => istft(
          [Float64ComplexList(5), Float64ComplexList(4)],
          windowSize: 8,
          hopSize: 4,
        ),
      ).throws<ArgumentError>();
    });
  });

  group('welchPsd', () {
    accelerationTest(
      'locates pure sinusoid peak and satisfies Parseval power theorem',
      () {
        const fs = 128.0;
        const n = 512;
        const freq = 16.0;
        const amp = 2.0;
        final sig = Float64List.fromList([
          for (var i = 0; i < n; i++)
            amp * math.sin(2.0 * math.pi * freq * i / fs),
        ]);

        final psd = welchPsd(sig, sampleRate: fs, segmentLength: 128);
        check(psd.frequencies.length).equals(65);
        check(psd.power.length).equals(65);

        var peakIdx = 0;
        var totalPower = 0.0;
        final df = psd.frequencies[1] - psd.frequencies[0];
        for (var k = 0; k < psd.power.length; k++) {
          if (psd.power[k] > psd.power[peakIdx]) peakIdx = k;
          totalPower += psd.power[k] * df;
        }
        check(psd.frequencies[peakIdx]).isCloseTo(freq, 1e-12);
        // Expected average power of A*sin(...) is A^2 / 2 = 2.0.
        check(totalPower).isCloseTo(0.5 * amp * amp, 1e-2);
      },
      isSupported: Fft.isAvailable,
    );

    accelerationTest('single rectangular segment matches raw periodogram', () {
      const fs = 16.0;
      final sig = Float64List.fromList([
        1.0,
        -2.0,
        3.0,
        0.5,
        -1.5,
        2.0,
        0.0,
        -3.0,
      ]);
      final psd = welchPsd(
        sig,
        sampleRate: fs,
        segmentLength: sig.length,
        overlap: 0,
        windowType: WindowType.rectangular,
        detrendMean: false,
      );
      final spec = rfft(sig);
      for (var k = 0; k < psd.power.length; k++) {
        final magSq = spec[k].a * spec[k].a + spec[k].b * spec[k].b;
        final doubled = (k > 0 && k < psd.power.length - 1) ? 2.0 : 1.0;
        check(psd.power[k])
            .isCloseTo(doubled * magSq / (fs * sig.length), 1e-12);
      }
    }, isSupported: Fft.isAvailable);

    test('validates arguments', () {
      final sig = Float64List(16);
      check(() => welchPsd(Float64List(0))).throws<ArgumentError>();
      check(() => welchPsd(sig, sampleRate: 0.0)).throws<ArgumentError>();
      check(() => welchPsd(sig, segmentLength: 0)).throws<ArgumentError>();
      check(() => welchPsd(sig, segmentLength: 32)).throws<ArgumentError>();
      check(() => welchPsd(sig, segmentLength: 8, overlap: -1))
          .throws<ArgumentError>();
      check(() => welchPsd(sig, segmentLength: 8, overlap: 8))
          .throws<ArgumentError>();
    });
  });
}
