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
}
