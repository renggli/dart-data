// coverage:ignore-file
import 'dart:typed_data';

import '../../type/types/complex.dart';

/// Stub for native LAPACK when FFI is unavailable.
abstract final class LapackNative {
  static bool get isAvailable => false;
  static bool get hasDpotrf => false;
  static bool get hasDgesv => false;
  static bool get hasDgels => false;
  static bool get hasDsyev => false;
  static bool get hasSsyev => false;
  static bool get hasDgesvd => false;
  static bool get hasDgetrf => false;
  static bool get hasDgetri => false;
  static bool get hasDgeqrf => false;
  static bool get hasDorgqr => false;
  static bool get hasDgeev => false;
  static bool get hasSpotrf => false;
  static bool get hasSgetrf => false;
  static bool get hasSgesv => false;
  static bool get hasSgels => false;
  static bool get hasSgesvd => false;
  static bool get hasZgesv => false;
  static bool get hasZgeev => false;

  static bool? dpotrf({
    required int uplo,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
  }) => null;

  static bool? dgesv({
    required int n,
    required int nrhs,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List b,
    required int bOffset,
    required int ldb,
  }) => null;

  static bool? dgels({
    required int m,
    required int n,
    required int nrhs,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List b,
    required int bOffset,
    required int ldb,
  }) => null;

  static bool? dsyev({
    required String jobz,
    required int uplo,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List w,
    required int wOffset,
  }) => null;

  static bool? ssyev({
    required String jobz,
    required int uplo,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List w,
    required int wOffset,
  }) => null;

  static bool? dgesvd({
    required String jobu,
    required String jobvt,
    required int m,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List s,
    required int sOffset,
    Float64List? u,
    int uOffset = 0,
    int? ldu,
    Float64List? vt,
    int vtOffset = 0,
    int? ldvt,
  }) => null;

  static bool? dgetrf({
    required int m,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Int32List ipiv,
    required int ipivOffset,
  }) => null;

  static bool? dgetri({
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Int32List ipiv,
    required int ipivOffset,
  }) => null;

  static bool? dgeqrf({
    required int m,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List tau,
    required int tauOffset,
  }) => null;

  static bool? dorgqr({
    required int m,
    required int n,
    required int k,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List tau,
    required int tauOffset,
  }) => null;

  static bool? dgeev({
    required String jobvl,
    required String jobvr,
    required int n,
    required Float64List a,
    required int aOffset,
    required int lda,
    required Float64List wr,
    required int wrOffset,
    required Float64List wi,
    required int wiOffset,
    Float64List? vl,
    int vlOffset = 0,
    int? ldvl,
    Float64List? vr,
    int vrOffset = 0,
    int? ldvr,
  }) => null;

  static bool? spotrf({
    required int uplo,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
  }) => null;

  static bool? sgetrf({
    required int m,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Int32List ipiv,
    required int ipivOffset,
  }) => null;

  static bool? sgesv({
    required int n,
    required int nrhs,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List b,
    required int bOffset,
    required int ldb,
  }) => null;

  static bool? sgels({
    required int m,
    required int n,
    required int nrhs,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List b,
    required int bOffset,
    required int ldb,
  }) => null;

  static bool? sgesvd({
    required String jobu,
    required String jobvt,
    required int m,
    required int n,
    required Float32List a,
    required int aOffset,
    required int lda,
    required Float32List s,
    required int sOffset,
    Float32List? u,
    int uOffset = 0,
    int? ldu,
    Float32List? vt,
    int vtOffset = 0,
    int? ldvt,
  }) => null;

  static bool? zgesv({
    required int n,
    required int nrhs,
    required Float64ComplexList a,
    required int aOffset,
    required int lda,
    Int32List? ipiv,
    int ipivOffset = 0,
    required Float64ComplexList b,
    required int bOffset,
    required int ldb,
  }) => null;

  static bool? zgeev({
    required String jobvl,
    required String jobvr,
    required int n,
    required Float64ComplexList a,
    required int aOffset,
    required int lda,
    required Float64ComplexList w,
    required int wOffset,
    Float64ComplexList? vl,
    int vlOffset = 0,
    int? ldvl,
    Float64ComplexList? vr,
    int vrOffset = 0,
    int? ldvr,
  }) => null;
}
