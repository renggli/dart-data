import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:data/src/acceleration/lapack/lapack_validation.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('validateSvdArgs', () {
    test('returns normalized layout for valid full and economy SVD', () {
      final full = validateSvdArgs(
        jobu: 'a',
        jobvt: 's',
        m: 4,
        n: 3,
        aLength: 12,
        aOffset: 0,
        lda: 3,
        sLength: 3,
        sOffset: 0,
        uLength: 16,
        uOffset: 0,
        ldu: null,
        vtLength: 9,
        vtOffset: 0,
        ldvt: null,
      );
      check(full).isNotNull();
      check(full!.normJobu).equals('A');
      check(full.normJobvt).equals('S');
      check(full.minMN).equals(3);
      check(full.uCols).equals(4);
      check(full.vtRows).equals(3);
      check(full.effLdu).equals(4);
      check(full.effLdvt).equals(3);
    });

    test('rejects invalid job flags, dimensions, and undersized buffers', () {
      check(
        validateSvdArgs(
          jobu: 'X',
          jobvt: 'N',
          m: 2,
          n: 2,
          aLength: 4,
          aOffset: 0,
          lda: 2,
          sLength: 2,
          sOffset: 0,
          uLength: null,
          uOffset: 0,
          ldu: null,
          vtLength: null,
          vtOffset: 0,
          ldvt: null,
        ),
      ).isNull;
      check(
        validateSvdArgs(
          jobu: 'A',
          jobvt: 'N',
          m: 2,
          n: 2,
          aLength: 4,
          aOffset: 0,
          lda: 2,
          sLength: 2,
          sOffset: 0,
          uLength: 3,
          uOffset: 0,
          ldu: 2,
          vtLength: null,
          vtOffset: 0,
          ldvt: null,
        ),
      ).isNull;
      check(
        validateSvdArgs(
          jobu: 'N',
          jobvt: 'N',
          m: 2,
          n: 2,
          aLength: 3,
          aOffset: 0,
          lda: 2,
          sLength: 2,
          sOffset: 0,
          uLength: null,
          uOffset: 0,
          ldu: null,
          vtLength: null,
          vtOffset: 0,
          ldvt: null,
        ),
      ).isNull;
      check(
        validateSvdArgs(
          jobu: 'A',
          jobvt: 'A',
          m: 2,
          n: 2,
          aLength: 4,
          aOffset: -1,
          lda: 2,
          sLength: 2,
          sOffset: 0,
          uLength: 4,
          uOffset: 0,
          ldu: 2,
          vtLength: 4,
          vtOffset: 0,
          ldvt: 2,
        ),
      ).isNull;
      check(
        validateSvdArgs(
          jobu: 'A',
          jobvt: 'A',
          m: 2,
          n: 2,
          aLength: 4,
          aOffset: 0,
          lda: 2,
          sLength: 2,
          sOffset: 0,
          uLength: 4,
          uOffset: -1,
          ldu: 2,
          vtLength: 4,
          vtOffset: 0,
          ldvt: 2,
        ),
      ).isNull;
      check(
        validateSvdArgs(
          jobu: 'A',
          jobvt: 'A',
          m: 2,
          n: 2,
          aLength: 4,
          aOffset: 0,
          lda: 2,
          sLength: 2,
          sOffset: 0,
          uLength: 4,
          uOffset: 0,
          ldu: 2,
          vtLength: 4,
          vtOffset: -1,
          ldvt: 2,
        ),
      ).isNull;
    });
  });

  group('isMatrixFinite', () {
    test('detects NaN and infinity in Float64List and Float32List', () {
      final f64 = Float64List.fromList([1.0, 2.0, 3.0, 4.0]);
      check(isMatrixFinite64(f64, 0, 2, 2, 2)).isTrue;
      f64[2] = double.nan;
      check(isMatrixFinite64(f64, 0, 2, 2, 2)).isFalse;

      final f32 = Float32List.fromList([1.0, 2.0, 3.0, double.infinity]);
      check(isMatrixFinite32(f32, 0, 2, 2, 2)).isFalse;
      f32[3] = 4.0;
      check(isMatrixFinite32(f32, 0, 2, 2, 2)).isTrue;
    });
  });
}
