import 'dart:math' as math;
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/numeric.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('filterSignal', () {
    test('handles empty signals and validates coefficients', () {
      final b = Float64List.fromList([0.5, 0.5]);
      final a = Float64List.fromList([1.0]);
      check(filterSignal(b, a, Float64List(0))).isEmpty;

      check(() => filterSignal(Float64List(0), a, Float64List(2)))
          .throws<ArgumentError>();
      check(() => filterSignal(b, Float64List(0), Float64List(2)))
          .throws<ArgumentError>();
      check(
        () => filterSignal(b, Float64List.fromList([0.0, 1.0]), Float64List(2)),
      ).throws<ArgumentError>();
      check(
        () =>
            filterSignal(b, Float64List.fromList([double.nan]), Float64List(2)),
      ).throws<ArgumentError>();
    });

    test('computes causal FIR moving average matching convolve', () {
      final b = Float64List.fromList([0.25, 0.5, 0.25]);
      final a = Float64List.fromList([2.0]); // scales b by 0.5
      final x = Float64List.fromList([1.0, 2.0, 4.0, 8.0, 3.0]);
      final y = filterSignal(b, a, x);
      final conv = convolve(x, [
        0.125,
        0.25,
        0.125,
      ], mode: ConvolutionMode.full);
      for (var i = 0; i < x.length; i++) {
        check(y[i]).isCloseTo(conv[i], 1e-12);
      }

      // Order-0 pure gain filter.
      final gain = filterSignal(
        Float64List.fromList([3.0]),
        Float64List.fromList([1.5]),
        x,
      );
      for (var i = 0; i < x.length; i++) {
        check(gain[i]).isCloseTo(2.0 * x[i], 1e-12);
      }
    });

    test('computes exact first- and second-order IIR step response', () {
      // Exponential smoothing: y[n] - 0.5 * y[n-1] = 0.5 * x[n]
      final b = Float64List.fromList([0.5]);
      final a = Float64List.fromList([1.0, -0.5]);
      final x = Float64List.fromList(List<double>.filled(8, 1.0));
      final y = filterSignal(b, a, x);
      for (var i = 0; i < x.length; i++) {
        check(y[i]).isCloseTo(1.0 - math.pow(0.5, i + 1), 1e-12);
      }

      // 2nd-order Butterworth-like IIR unit step settles to 1.0.
      final b2 = Float64List.fromList([
        0.067455273889,
        0.134910547778,
        0.067455273889,
      ]);
      final a2 = Float64List.fromList([1.0, -1.14298050254, 0.412801598096]);
      final longStep = Float64List.fromList(List<double>.filled(40, 1.0));
      final y2 = filterSignal(b2, a2, longStep);
      check(y2.last).isCloseTo(1.0, 1e-5);
    });
  });

  group('filterZeroPhase', () {
    test('preserves zero phase on sinusoidal mixtures and attenuates high frequency', () {
      // 2nd-order lowpass around fc ~ 0.1*fs
      final b = Float64List.fromList([
        0.067455273889,
        0.134910547778,
        0.067455273889,
      ]);
      final a = Float64List.fromList([1.0, -1.14298050254, 0.412801598096]);

      const n = 200;
      final cleanLow = Float64List(n);
      final noisy = Float64List(n);
      for (var i = 0; i < n; i++) {
        final low = math.sin(2.0 * math.pi * 0.02 * i);
        final high = 0.4 * math.sin(2.0 * math.pi * 0.42 * i);
        cleanLow[i] = low;
        noisy[i] = low + high;
      }

      final filtered = filterZeroPhase(b, a, noisy);
      check(filtered.length).equals(n);

      // Zero phase means interior peaks/zero-crossings align with cleanLow (no lag).
      var maxErr = 0.0;
      for (var i = 20; i < n - 20; i++) {
        maxErr = math.max(maxErr, (filtered[i] - cleanLow[i]).abs());
      }
      check(maxErr).isLessThan(0.03);
    });

    test('handles constant signals, empty, length-1, order-0, and singular I-A fallback', () {
      final b = Float64List.fromList([0.2, 0.3, 0.2]);
      final a = Float64List.fromList([1.0, -0.3]);

      check(filterZeroPhase(b, a, Float64List(0))).isEmpty;
      final one = filterZeroPhase(b, a, Float64List.fromList([2.0]));
      check(one.length).equals(1);
      check(one[0]).isCloseTo(2.0, 1e-12);

      // Order-0 pure gain squared:
      final order0 = filterZeroPhase(
        Float64List.fromList([2.0]),
        Float64List.fromList([1.0]),
        Float64List.fromList([1.0, 2.0, 3.0]),
      );
      check(order0).deepEquals([4.0, 8.0, 12.0]);

      // Constant signal stays constant with zero edge transient thanks to zi:
      final constant = Float64List.fromList(List<double>.filled(24, 5.0));
      final outConst = filterZeroPhase(b, a, constant);
      for (final v in outConst) {
        check(v).isCloseTo(5.0, 1e-11);
      }

      // Accumulator filter where sum(a) == 0 makes (I - A_companion) singular;
      // falls back gracefully without throwing.
      final diffLike = filterZeroPhase(
        Float64List.fromList([1.0, -1.0]),
        Float64List.fromList([1.0, -1.0]),
        Float64List.fromList([1.0, 2.0, 3.0, 4.0, 5.0]),
      );
      check(diffLike.length).equals(5);
      final singleAccum = filterZeroPhase(
        Float64List.fromList([1.0, 0.0]),
        Float64List.fromList([1.0, -1.0]),
        Float64List.fromList([2.0]),
      );
      check(singleAccum[0]).isCloseTo(2.0, 1e-12);
    });
  });

  double magResponse(Float64List b, Float64List a, double omega) {
    var bRe = 0.0;
    var bIm = 0.0;
    for (var i = 0; i < b.length; i++) {
      bRe += b[i] * math.cos(-omega * i);
      bIm += b[i] * math.sin(-omega * i);
    }
    var aRe = 0.0;
    var aIm = 0.0;
    for (var i = 0; i < a.length; i++) {
      aRe += a[i] * math.cos(-omega * i);
      aIm += a[i] * math.sin(-omega * i);
    }
    return math.sqrt(bRe * bRe + bIm * bIm) / math.sqrt(aRe * aRe + aIm * aIm);
  }

  group('designButterworth', () {
    test('hits -3 dB at cutoff for low-pass and high-pass orders 1..6', () {
      const sampleRate = 100.0;
      const cutoff = 15.0;
      const omegaC = 2.0 * math.pi * cutoff / sampleRate;
      const invSqrt2 = 1.0 / math.sqrt2;

      for (var order = 1; order <= 6; order++) {
        final lp = designButterworth(
          order,
          cutoff: cutoff,
          sampleRate: sampleRate,
        );
        check(magResponse(lp.b, lp.a, 0.0)).isCloseTo(1.0, 1e-10);
        check(magResponse(lp.b, lp.a, omegaC)).isCloseTo(invSqrt2, 1e-8);
        check(magResponse(lp.b, lp.a, math.pi)).isCloseTo(0.0, 1e-10);

        final hp = designButterworth(
          order,
          cutoff: cutoff,
          type: FilterType.highPass,
          sampleRate: sampleRate,
        );
        check(magResponse(hp.b, hp.a, math.pi)).isCloseTo(1.0, 1e-10);
        check(magResponse(hp.b, hp.a, omegaC)).isCloseTo(invSqrt2, 1e-8);
        check(magResponse(hp.b, hp.a, 0.0)).isCloseTo(0.0, 1e-10);
      }
    });

    test('hits -3 dB at both band edges for band-pass and band-stop', () {
      const fs = 200.0;
      const f1 = 20.0;
      const f2 = 60.0;
      const w1 = 2.0 * math.pi * f1 / fs;
      const w2 = 2.0 * math.pi * f2 / fs;
      const invSqrt2 = 1.0 / math.sqrt2;

      final bp = designButterworth(
        3,
        cutoff: f1,
        highCutoff: f2,
        type: FilterType.bandPass,
        sampleRate: fs,
      );
      check(magResponse(bp.b, bp.a, w1)).isCloseTo(invSqrt2, 1e-7);
      check(magResponse(bp.b, bp.a, w2)).isCloseTo(invSqrt2, 1e-7);
      check(magResponse(bp.b, bp.a, 0.0)).isCloseTo(0.0, 1e-10);
      check(magResponse(bp.b, bp.a, math.pi)).isCloseTo(0.0, 1e-10);

      final bs = designButterworth(
        3,
        cutoff: f1,
        highCutoff: f2,
        type: FilterType.bandStop,
        sampleRate: fs,
      );
      check(magResponse(bs.b, bs.a, w1)).isCloseTo(invSqrt2, 1e-7);
      check(magResponse(bs.b, bs.a, w2)).isCloseTo(invSqrt2, 1e-7);
      check(magResponse(bs.b, bs.a, 0.0)).isCloseTo(1.0, 1e-10);
      check(magResponse(bs.b, bs.a, math.pi)).isCloseTo(1.0, 1e-10);
    });

    test('separates a two-tone sinusoid with filterZeroPhase', () {
      const fs = 100.0;
      const n = 400;
      final low = Float64List(n);
      final mixed = Float64List(n);
      for (var i = 0; i < n; i++) {
        final t = i / fs;
        final sLow = math.sin(2.0 * math.pi * 3.0 * t);
        final sHigh = 0.8 * math.sin(2.0 * math.pi * 35.0 * t);
        low[i] = sLow;
        mixed[i] = sLow + sHigh;
      }

      final f = designButterworth(4, cutoff: 10.0, sampleRate: fs);
      final out = filterZeroPhase(f.b, f.a, mixed);
      var maxErr = 0.0;
      for (var i = 40; i < n - 40; i++) {
        maxErr = math.max(maxErr, (out[i] - low[i]).abs());
      }
      check(maxErr).isLessThan(0.02);
    });

    test('validates arguments', () {
      check(() => designButterworth(0, cutoff: 0.3)).throws<ArgumentError>();
      check(() => designButterworth(2, cutoff: 0.0)).throws<ArgumentError>();
      check(() => designButterworth(2, cutoff: 1.0)).throws<ArgumentError>();
      check(() => designButterworth(2, cutoff: 0.3, sampleRate: 0.0))
          .throws<ArgumentError>();
      check(() => designButterworth(2, cutoff: 0.3, highCutoff: 0.6))
          .throws<ArgumentError>();
      check(() => designButterworth(2, cutoff: 0.3, type: FilterType.bandPass))
          .throws<ArgumentError>();
      check(
        () => designButterworth(
          2,
          cutoff: 0.5,
          highCutoff: 0.3,
          type: FilterType.bandStop,
        ),
      ).throws<ArgumentError>();
    });
  });

  group('designFir', () {
    test(
      'produces symmetric linear-phase coefficients across filter types',
      () {
        final a = Float64List.fromList([1.0]);
        final lp = designFir(51, cutoff: 0.25);
        final hp = designFir(51, cutoff: 0.25, type: FilterType.highPass);
        final bp = designFir(
          61,
          cutoff: 0.2,
          highCutoff: 0.5,
          type: FilterType.bandPass,
        );
        final bs = designFir(
          61,
          cutoff: 0.2,
          highCutoff: 0.5,
          type: FilterType.bandStop,
        );

        for (final h in [lp, hp, bp, bs]) {
          for (var i = 0; i < h.length ~/ 2; i++) {
            check(h[i]).isCloseTo(h[h.length - 1 - i], 1e-12);
          }
        }

        check(magResponse(lp, a, 0.0)).isCloseTo(1.0, 1e-10);
        check(magResponse(lp, a, math.pi)).isLessThan(0.02);

        check(magResponse(hp, a, math.pi)).isCloseTo(1.0, 1e-2);
        check(magResponse(hp, a, 0.0)).isLessThan(0.01);

        check(magResponse(bp, a, math.pi * 0.35)).isCloseTo(1.0, 1e-10);
        check(magResponse(bp, a, 0.0)).isLessThan(0.02);
        check(magResponse(bp, a, math.pi)).isLessThan(0.02);

        check(magResponse(bs, a, 0.0)).isCloseTo(1.0, 1e-10);
        check(magResponse(bs, a, math.pi * 0.35)).isLessThan(0.02);
      },
    );

    test(
      'validates arguments including odd length for high-pass and band-stop',
      () {
        check(() => designFir(0, cutoff: 0.3)).throws<ArgumentError>();
        check(() => designFir(10, cutoff: 0.3, type: FilterType.highPass))
            .throws<ArgumentError>();
        check(
          () => designFir(
            10,
            cutoff: 0.2,
            highCutoff: 0.5,
            type: FilterType.bandStop,
          ),
        ).throws<ArgumentError>();
      },
    );
  });
}
