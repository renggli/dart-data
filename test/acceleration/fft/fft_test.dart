import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/type.dart';
import 'package:test/scaffolding.dart';

import '../test_utils.dart';

void main() {
  group('Fft Transforms', () {
    accelerationTest('1D FFT / IFFT in-place roundtrip (powers of 2)', () {
      for (final n in [8, 1024, 16384]) {
        final buffer = Float64ComplexList(n);
        for (var i = 0; i < n; i++) {
          buffer[i] = Complex((i % 17).toDouble(), ((n - i) % 13).toDouble());
        }
        final orig = Float64List.fromList(buffer.data);

        Fft.fft(buffer: buffer);
        Fft.fft(buffer: buffer, inverse: true);

        for (var i = 0; i < n; i++) {
          check(buffer[i].a).isCloseTo(orig[2 * i], 1e-9);
          check(buffer[i].b).isCloseTo(orig[2 * i + 1], 1e-9);
        }
      }
    }, isSupported: Fft.isAvailable);

    accelerationTest('1D FFT / IFFT in-place roundtrip (odd/prime sizes)', () {
      for (final n in [3, 5, 7, 13]) {
        final buffer = Float64ComplexList(n);
        for (var i = 0; i < n; i++) {
          buffer[i] = Complex(i.toDouble(), (n - i).toDouble());
        }
        final orig = Float64List.fromList(buffer.data);

        Fft.fft(buffer: buffer);
        Fft.fft(buffer: buffer, inverse: true);

        for (var i = 0; i < n; i++) {
          check(buffer[i].a).isCloseTo(orig[2 * i], 1e-10);
          check(buffer[i].b).isCloseTo(orig[2 * i + 1], 1e-10);
        }
      }
    }, isSupported: Fft.isAvailable);

    accelerationTest('2D FFT / IFFT in-place roundtrip (power of 2)', () {
      final buffer = Float64ComplexList(16); // 4x4
      for (var i = 0; i < 16; i++) {
        buffer[i] = Complex(i.toDouble(), 0.0);
      }
      final orig = Float64List.fromList(buffer.data);

      Fft.fft2(buffer: buffer, rows: 4, columns: 4);
      Fft.fft2(buffer: buffer, rows: 4, columns: 4, inverse: true);

      for (var i = 0; i < 16; i++) {
        check(buffer[i].a).isCloseTo(orig[2 * i], 1e-10);
      }
    }, isSupported: Fft.isAvailable);

    accelerationTest(
      '2D FFT / IFFT in-place roundtrip (arbitrary dimensions)',
      () {
        const rows = 3;
        const cols = 5;
        final buffer = Float64ComplexList(rows * cols);
        for (var i = 0; i < rows * cols; i++) {
          buffer[i] = Complex(i.toDouble(), (rows * cols - i).toDouble());
        }
        final orig = Float64List.fromList(buffer.data);

        Fft.fft2(buffer: buffer, rows: rows, columns: cols);
        Fft.fft2(buffer: buffer, rows: rows, columns: cols, inverse: true);

        for (var i = 0; i < rows * cols; i++) {
          check(buffer[i].a).isCloseTo(orig[2 * i], 1e-10);
          check(buffer[i].b).isCloseTo(orig[2 * i + 1], 1e-10);
        }
      },
      isSupported: Fft.isAvailable,
    );

    accelerationTest('1D and 2D FFT on odd-offset Float64ComplexList views and small powers of 2', () {
      for (final n in [2, 4, 8]) {
        final raw = Float64List(2 * n + 1);
        for (var i = 0; i < n; i++) {
          raw[1 + 2 * i] = (i + 1).toDouble();
          raw[1 + 2 * i + 1] = -(i + 1).toDouble();
        }
        final oddSlice = Float64List.sublistView(raw, 1, 1 + 2 * n);
        final buffer = Float64ComplexList.fromData(oddSlice);
        final orig = Float64List.fromList(oddSlice);

        Fft.fft(buffer: buffer);
        if (n == 2) {
          // X[0] = (1 - i) + (2 - 2i) = 3 - 3i, X[1] = -1 + i
          check(buffer[0].a).isCloseTo(3.0, 1e-10);
          check(buffer[0].b).isCloseTo(-3.0, 1e-10);
          check(buffer[1].a).isCloseTo(-1.0, 1e-10);
          check(buffer[1].b).isCloseTo(1.0, 1e-10);
        }
        Fft.fft(buffer: buffer, inverse: true);

        for (var i = 0; i < n; i++) {
          check(buffer[i].a).isCloseTo(orig[2 * i], 1e-10);
          check(buffer[i].b).isCloseTo(orig[2 * i + 1], 1e-10);
        }

        // 2D FFT on odd-offset view for n x n
        final total = n * n;
        final raw2d = Float64List(2 * total + 1);
        for (var i = 0; i < total; i++) {
          raw2d[1 + 2 * i] = (i + 1).toDouble();
          raw2d[1 + 2 * i + 1] = -(i + 1).toDouble();
        }
        final oddSlice2d = Float64List.sublistView(raw2d, 1, 1 + 2 * total);
        final buffer2d = Float64ComplexList.fromData(oddSlice2d);
        final orig2d = Float64List.fromList(oddSlice2d);

        Fft.fft2(buffer: buffer2d, rows: n, columns: n);
        Fft.fft2(buffer: buffer2d, rows: n, columns: n, inverse: true);

        for (var i = 0; i < total; i++) {
          check(buffer2d[i].a).isCloseTo(orig2d[2 * i], 1e-10);
          check(buffer2d[i].b).isCloseTo(orig2d[2 * i + 1], 1e-10);
        }
      }

      // Fft.fft2 buffer length mismatch and negative dimensions throw ArgumentError
      check(() => Fft.fft2(buffer: Float64ComplexList(3), rows: 2, columns: 2))
          .throws<ArgumentError>();
      check(() => Fft.fft2(buffer: Float64ComplexList(4), rows: 0, columns: 4))
          .throws<ArgumentError>();
      check(() => Fft.fft2(buffer: Float64ComplexList(4), rows: -2, columns: 2))
          .throws<ArgumentError>();
      check(() => Fft.fft2(buffer: Float64ComplexList(4), rows: 2, columns: -2))
          .throws<ArgumentError>();

      // Fft.nextPowerOf2 forwards cleanly
      check(Fft.nextPowerOf2(value: 0)).equals(1);
      check(Fft.nextPowerOf2(value: 8)).equals(8);
      check(Fft.nextPowerOf2(value: 9)).equals(16);
    }, isSupported: Fft.isAvailable);

    accelerationTest(
      '1D and 2D FFT / IFFT handle f*2^p and composite non-power-of-two sizes',
      () {
        for (final n in [12, 24, 30, 48]) {
          final buffer = Float64ComplexList(n);
          for (var i = 0; i < n; i++) {
            buffer[i] = Complex((i + 1).toDouble(), ((n - i) % 5).toDouble());
          }
          final orig = Float64List.fromList(buffer.data);

          Fft.fft(buffer: buffer);
          Fft.fft(buffer: buffer, inverse: true);

          for (var i = 0; i < n; i++) {
            check(buffer[i].a).isCloseTo(orig[2 * i], 1e-9);
            check(buffer[i].b).isCloseTo(orig[2 * i + 1], 1e-9);
          }
        }

        const rows = 12;
        const cols = 20;
        final buffer2d = Float64ComplexList(rows * cols);
        for (var i = 0; i < rows * cols; i++) {
          buffer2d[i] = Complex((i % 11).toDouble(), ((i * 3) % 7).toDouble());
        }
        final orig2d = Float64List.fromList(buffer2d.data);

        Fft.fft2(buffer: buffer2d, rows: rows, columns: cols);
        Fft.fft2(buffer: buffer2d, rows: rows, columns: cols, inverse: true);

        for (var i = 0; i < rows * cols; i++) {
          check(buffer2d[i].a).isCloseTo(orig2d[2 * i], 1e-9);
          check(buffer2d[i].b).isCloseTo(orig2d[2 * i + 1], 1e-9);
        }
      },
      isSupported: Fft.isAvailable,
    );

    accelerationTest('1D and 2D large power-of-2 (8192) and repeated prime-length FFT round-trip cleanly', () {
      // Large power-of-2 exercises split-complex vDSP fallback on Apple platforms.
      const bigN = 8192;
      final buf1d = Float64ComplexList(bigN);
      for (var i = 0; i < bigN; i++) {
        buf1d[i] = Complex((i % 13) - 6.0, ((i * 5) % 11) - 5.0);
      }
      final orig1d = Float64List.fromList(buf1d.data);
      Fft.fft(buffer: buf1d);
      Fft.fft(buffer: buf1d, inverse: true);
      for (var i = 0; i < bigN; i += 257) {
        check(buf1d[i].a).isCloseTo(orig1d[2 * i], 1e-8);
        check(buf1d[i].b).isCloseTo(orig1d[2 * i + 1], 1e-8);
      }

      // 2D FFT with large power-of-2 column dimension (row split-complex path).
      const rows = 2;
      final buf2d = Float64ComplexList(rows * bigN);
      for (var i = 0; i < rows * bigN; i++) {
        buf2d[i] = Complex((i % 7).toDouble(), ((i * 3) % 5).toDouble());
      }
      final orig2d = Float64List.fromList(buf2d.data);
      Fft.fft2(buffer: buf2d, rows: rows, columns: bigN);
      Fft.fft2(buffer: buf2d, rows: rows, columns: bigN, inverse: true);
      for (var i = 0; i < rows * bigN; i += 521) {
        check(buf2d[i].a).isCloseTo(orig2d[2 * i], 1e-8);
        check(buf2d[i].b).isCloseTo(orig2d[2 * i + 1], 1e-8);
      }

      // 2D FFT with large power-of-2 row dimension (column split-complex path).
      const cols = 2;
      final buf2dTall = Float64ComplexList(bigN * cols);
      for (var i = 0; i < bigN * cols; i++) {
        buf2dTall[i] = Complex(((i * 5) % 9).toDouble(), (i % 4).toDouble());
      }
      final orig2dTall = Float64List.fromList(buf2dTall.data);
      Fft.fft2(buffer: buf2dTall, rows: bigN, columns: cols);
      Fft.fft2(buffer: buf2dTall, rows: bigN, columns: cols, inverse: true);
      for (var i = 0; i < bigN * cols; i += 521) {
        check(buf2dTall[i].a).isCloseTo(orig2dTall[2 * i], 1e-8);
        check(buf2dTall[i].b).isCloseTo(orig2dTall[2 * i + 1], 1e-8);
      }

      // Repeated prime-length FFT exercises cached unsupported vDSP setup lookup.
      for (var trial = 0; trial < 3; trial++) {
        final primeBuf = Float64ComplexList.fromList([
          for (var i = 0; i < 17; i++) Complex(i.toDouble(), -i * 0.5),
        ]);
        final origPrime = Float64List.fromList(primeBuf.data);
        Fft.fft(buffer: primeBuf);
        Fft.fft(buffer: primeBuf, inverse: true);
        for (var i = 0; i < 17; i++) {
          check(primeBuf[i].a).isCloseTo(origPrime[2 * i], 1e-9);
          check(primeBuf[i].b).isCloseTo(origPrime[2 * i + 1], 1e-9);
        }
      }
    }, isSupported: Fft.isAvailable);
  });
}
