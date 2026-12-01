import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/src/acceleration/vforce/vforce_dart.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('VforceDart Edge Cases', () {
    test('mean on empty list returns NaN', () {
      final empty = Float64List(0);
      check(VforceDart.mean(x: empty, n: 0)).isNaN;
    });

    test('variance on empty or single element list', () {
      final empty = Float64List(0);
      check(VforceDart.variance(x: empty, n: 0, population: false)).isNaN;

      final single = Float64List.fromList([42.0]);
      check(VforceDart.variance(x: single, n: 1, population: false)).isNaN;
      check(VforceDart.variance(x: single, n: 1, population: true)).equals(0.0);
    });

    test('variance avoids sum-of-squares overflow on huge values', () {
      final huge = Float64List.fromList(
        List<double>.generate(20, (i) => i.isEven ? 0.0 : 6e153),
      );
      final popVar = VforceDart.variance(
        x: huge,
        n: huge.length,
        population: true,
      );
      check(popVar.isFinite).isTrue;
      check(popVar).isCloseTo(9e306, 1e294);
    });

    test('convolve and correlate with invalid/short filter', () {
      final signal = Float64List.fromList([1.0, 2.0]);
      final filter = Float64List.fromList([1.0, 2.0, 3.0]);
      final out = Float64List(0);
      VforceDart.convolve(
        signal: signal,
        filter: filter,
        output: out,
        resultLength: 0,
      );
      check(out.length).equals(0);
    });

    test('convolve and correlate handle aliased signal and filter views', () {
      final signal = Float64List.fromList([1.0, 2.0, 3.0, 4.0]);
      final filter = Float64List.fromList([1.0, 2.0, 3.0]);
      final convOut = Float64List.sublistView(signal, 1, 3);
      VforceDart.convolve(
        signal: signal,
        filter: filter,
        output: convOut,
        resultLength: 2,
      );
      check(convOut[0]).isCloseTo(10.0, 1e-10);
      check(convOut[1]).isCloseTo(16.0, 1e-10);

      final signal2 = Float64List.fromList([1.0, 2.0, 3.0, 4.0]);
      final corrOut = Float64List.sublistView(signal2, 1, 3);
      VforceDart.correlate(
        signal: signal2,
        filter: filter,
        output: corrOut,
        resultLength: 2,
      );
      check(corrOut[0]).isCloseTo(14.0, 1e-10);
      check(corrOut[1]).isCloseTo(20.0, 1e-10);

      final filterBuf = Float64List.fromList([1.0, 2.0, 3.0]);
      final filterOut = Float64List.sublistView(filterBuf, 0, 1);
      VforceDart.convolve(
        signal: Float64List.fromList([1.0, 2.0, 3.0]),
        filter: filterBuf,
        output: filterOut,
        resultLength: 1,
      );
      check(filterOut[0]).isCloseTo(10.0, 1e-10);

      final filterBuf2 = Float64List.fromList([1.0, 2.0, 3.0]);
      final filterOut2 = Float64List.sublistView(filterBuf2, 0, 1);
      VforceDart.correlate(
        signal: Float64List.fromList([1.0, 2.0, 3.0]),
        filter: filterBuf2,
        output: filterOut2,
        resultLength: 1,
      );
      check(filterOut2[0]).isCloseTo(14.0, 1e-10);
    });

    test('mean and variance avoid overflow on extreme finite inputs', () {
      final maxPair = Float64List.fromList([1e308, 1e308]);
      check(VforceDart.mean(x: maxPair, n: 2)).isCloseTo(1e308, 1e294);
      check(VforceDart.variance(x: maxPair, n: 2, population: false))
          .equals(0.0);
      check(VforceDart.variance(x: maxPair, n: 2, population: true))
          .equals(0.0);

      final symmetricMax = Float64List.fromList([-1e308, 1e308]);
      check(VforceDart.mean(x: symmetricMax, n: 2)).equals(0.0);

      final spread = Float64List.fromList([-1e155, 1e155]);
      final sampleVar = VforceDart.variance(x: spread, n: 2, population: false);
      check(sampleVar).equals(double.infinity);
    });
  });

  group('VforceDart SIMD Paths & Alignment', () {
    test('vsqrt handles varied lengths and unaligned views', () {
      for (final len in [0, 1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 1001]) {
        final rawIn = Float64List.fromList(
          List<double>.generate(len + 1, (i) => (i + 1) * (i + 1).toDouble()),
        );
        final rawOut = Float64List(len + 1);
        final alignedIn = Float64List.sublistView(rawIn, 0, len);
        final alignedOut = Float64List.sublistView(rawOut, 0, len);
        VforceDart.vsqrt(input: alignedIn, output: alignedOut, n: len);
        for (var i = 0; i < len; i++) {
          check(alignedOut[i]).isCloseTo(i + 1.0, 1e-12);
        }

        final unalignedIn = Float64List.sublistView(rawIn, 1);
        final unalignedOut = Float64List.sublistView(rawOut, 1);
        VforceDart.vsqrt(input: unalignedIn, output: unalignedOut, n: len);
        for (var i = 0; i < len; i++) {
          check(unalignedOut[i]).isCloseTo(i + 2.0, 1e-12);
        }
      }
      final nonFinite = Float64List.fromList([
        double.nan,
        double.infinity,
        4.0,
      ]);
      final nonFiniteOut = Float64List(3);
      VforceDart.vsqrt(input: nonFinite, output: nonFiniteOut, n: 3);
      check(nonFiniteOut[0]).isNaN;
      check(nonFiniteOut[1]).equals(double.infinity);
      check(nonFiniteOut[2]).equals(2.0);
    });

    test(
      'sum, mean, and variance handle varied lengths and unaligned views',
      () {
        for (final len in [0, 1, 2, 3, 4, 5, 7, 8, 15, 16, 17, 1001]) {
          final raw = Float64List.fromList(
            List<double>.generate(len + 1, (i) => i + 1.0),
          );
          final aligned = Float64List.sublistView(raw, 0, len);
          final expectedSum = len * (len + 1) / 2.0;
          check(VforceDart.sum(x: aligned, n: len))
              .isCloseTo(expectedSum, 1e-9);
          if (len > 0) {
            check(VforceDart.mean(x: aligned, n: len))
                .isCloseTo((len + 1) / 2.0, 1e-9);
            final popVar = VforceDart.variance(
              x: aligned,
              n: len,
              population: true,
            );
            final expectedPopVar = (len * len - 1) / 12.0;
            check(popVar).isCloseTo(expectedPopVar, 1e-9);
          }

          final unaligned = Float64List.sublistView(raw, 1);
          final expectedUnalignedSum = len * (len + 3) / 2.0;
          check(VforceDart.sum(x: unaligned, n: len))
              .isCloseTo(expectedUnalignedSum, 1e-9);
          if (len >= 2) {
            check(VforceDart.variance(x: unaligned, n: len, population: false))
                .isCloseTo(len * (len + 1) / 12.0, 1e-9);
          }
        }

        check(
          VforceDart.sum(
            x: Float64List.fromList([1.0, 2.0, double.nan, 4.0, 5.0]),
            n: 5,
          ),
        ).isNaN;
        check(
          VforceDart.mean(
            x: Float64List.fromList([1.0, double.infinity, 3.0, 4.0]),
            n: 4,
          ),
        ).equals(double.infinity);
        check(
          VforceDart.variance(
            x: Float64List.fromList([1.0, double.nan, 3.0, 4.0]),
            n: 4,
            population: false,
          ),
        ).isNaN;
      },
    );

    test(
      'convolve and correlate SIMD paths with >= 4 filter taps and offsets',
      () {
        for (final fLen in [4, 5, 7, 8, 17]) {
          final signal = Float64List.fromList(
            List<double>.generate(fLen + 10, (i) => (i + 1).toDouble()),
          );
          final filter = Float64List.fromList(
            List<double>.generate(fLen, (i) => (i + 1) * 0.5),
          );
          final resultLength = signal.length - fLen + 1;
          final convOut = Float64List(resultLength);
          final corrOut = Float64List(resultLength);
          VforceDart.convolve(
            signal: signal,
            filter: filter,
            output: convOut,
            resultLength: resultLength,
          );
          VforceDart.correlate(
            signal: signal,
            filter: filter,
            output: corrOut,
            resultLength: resultLength,
          );
          for (var n = 0; n < resultLength; n++) {
            var expectedConv = 0.0;
            var expectedCorr = 0.0;
            for (var p = 0; p < fLen; p++) {
              expectedConv += signal[n + p] * filter[fLen - 1 - p];
              expectedCorr += signal[n + p] * filter[p];
            }
            check(convOut[n]).isCloseTo(expectedConv, 1e-10);
            check(corrOut[n]).isCloseTo(expectedCorr, 1e-10);
          }

          // Unaligned signal and filter views
          final sigBuf = Float64List.fromList([99.0, ...signal]);
          final filtBuf = Float64List.fromList([99.0, ...filter]);
          final sigUnaligned = Float64List.sublistView(sigBuf, 1);
          final filtUnaligned = Float64List.sublistView(filtBuf, 1);
          final unalignedOut = Float64List(resultLength);
          VforceDart.convolve(
            signal: sigUnaligned,
            filter: filtUnaligned,
            output: unalignedOut,
            resultLength: resultLength,
          );
          for (var n = 0; n < resultLength; n++) {
            check(unalignedOut[n]).isCloseTo(convOut[n], 1e-10);
          }
        }
      },
    );
  });
}
