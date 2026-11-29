# Design: Cross-Platform Hardware Acceleration & Native Assets

## 1. Context & Current State

`package:data/acceleration.dart` (`lib/src/acceleration/`) provides unified hardware-accelerated facades (`Blas`, `Lapack`, `Fft`, `Vforce`) orchestrated by `AccelerationManager` (`AccelerationMode.auto`, `AccelerationMode.accelerated`, `AccelerationMode.dart`) and `dispatcher.dart`, with pure-Dart fallbacks in `*_dart.dart` and Web stubs in `*_stub.dart`:

- **Library loading** (`lib/src/acceleration/utils/library_loader_ffi.dart`): probes platform dynamic libraries (`Accelerate.framework` on macOS/iOS; `libopenblas.so`/`liblapacke.so`/`libfftw3.so` on Linux/Android; `openblas.dll`/`liblapacke.dll`/`fftw3.dll` on Windows) and calls POSIX `dlopen(..., RTLD_GLOBAL)` via `_posixDlopen`.
- **Native bindings** (`blas_native.dart`, `lapack_native.dart`, `fft_native.dart`, `vforce_native.dart`): declare `@ffi.Native(..., isLeaf: true)` external functions without an `assetId`, using `Float64List.address` / `Float32List.address` for zero-copy leaf calls.
- **CI** (`.github/workflows/dart.yml`): runs `ubuntu-latest` without installing OpenBLAS/FFTW3 and has no macOS, Windows, or `dart2wasm` jobs.

## 2. Problem & Gaps

1. **Windows FFI symbol resolution failure (1.0 Blocker)**:
   - On Windows, `_openLibraries` in `library_loader_ffi.dart` skips `_posixDlopen` (lines 42–47). Opening a DLL via `ffi.DynamicLibrary.open(name)` does **not** register its symbols in the process-global symbol table queried by bare `@ffi.Native(symbol: ...)` without `assetId`. When `openblas.dll` or `fftw3.dll` is present, `hasSymbol` returns `true` (`lib.providesSymbol`), but invoking the `@ffi.Native` external throws `ArgumentError` (failed symbol lookup) at runtime.
2. **No Native Assets (`hook/build.dart`)**:
   - Linux, Windows, and Android users receive pure-Dart fallbacks unless system OpenBLAS/LAPACKE/FFTW3 shared libraries happen to be installed on default loader paths.
3. **Apple-only `Vforce`**:
   - `_loadVdspLibraries()` returns `[]` on Linux, Windows, and Android. `Vforce` transcendentals (`vsin`, `vcos`, `vexp`, `vlog`, `vsqrt`, `vpow`) and reductions (`sum`, `mean`, `variance`, `convolve`, `correlate`) run scalar Dart loops outside Apple platforms.
4. **Thin LAPACK & precision/complex coverage**:
   - `Lapack` exposes only `dpotrf`, `dgesv`, `dgels`, `dsyev`, `ssyev`, and `dgesvd`. `LUDecomposition` and `QRDecomposition` do not call LAPACK (`dgetrf`/`dgeqrf`), there is no non-symmetric eigensolver (`dgeev`), no float32 `s*` solvers (`spotrf`, `sgesv`, `sgels`, `sgesvd`), and no complex BLAS/LAPACK (`zgemm`, `zgesv`, `zgeev`).
5. **Untested native backends & Wasm in CI**:
   - CI never exercises Apple Accelerate, OpenBLAS/FFTW on Linux, Windows FFI, or `dart test --platform chrome -c dart2wasm`.

## 3. Proposed API & Architecture

### 3.1 Fix Windows Symbol Lookup (`library_loader_ffi.dart` + `*_native.dart`)

Two compatible mechanisms, preserving leaf-call performance:

- **Hybrid POSIX `@ffi.Native` + Windows `DynamicLibrary.lookup` fix (Implemented)**:
  Because Dart restricts `TypedData.address` exclusively to `@ffi.Native(..., isLeaf: true)` external declarations (passing `.address` to `asFunction` closures is a compile-time error), POSIX platforms (`!useDynamicLookup`) preserve zero-copy `@ffi.Native` + `.address` fast paths via `RTLD_GLOBAL`, while Windows (`useDynamicLookup == true`) resolves symbols directly from opened DLLs via `lookupSymbol<ffi.NativeFunction<...>>(...).asFunction(..., isLeaf: true)` cached closures and `Arena` buffer marshaling (`copyFloat64ToArena` / `copyFloat32ToArena`).
- **Longer-term Native Assets (`hook/build.dart`)**:
  Optionally bundle/link via `package:hooks` when `@ffi.Native(assetId: ...)` targets a build-hook-resolved asset, keeping pure-Dart fallback when no native library is present or on Web/Wasm.

### 3.2 Cross-Platform `Vforce` SIMD (`vforce_dart.dart`)

Accelerate `vforce_dart.dart` using `Float64x2List` / `Float32x4List` views for reductions (`sum`, `mean`, `variance`), `vsqrt`, `convolve`, and `correlate`, plus vector polynomial minimax approximations (or optional `libmvec` / SLEEF probing on Linux) so non-Apple platforms gain 2–4× speedup even in pure Dart.

### 3.3 Expanded `Lapack` & `Blas` Surface

Add to `lib/src/acceleration/lapack/lapack.dart` (with `*_dart.dart`, `*_native.dart`, `*_stub.dart` parity):

- `dgetrf` / `sgetrf` (LU factorization with pivots) and `dgetri` *(implemented)*
- `dgeqrf` / `dorgqr` (Householder QR factorization) *(implemented)*
- `dgeev` / `zgeev` (general non-symmetric & complex eigenvalues/eigenvectors) *(implemented)*
- `spotrf`, `sgesv`, `sgels`, `sgesvd` (single-precision parity) *(implemented)*
- `Blas.zgemm`, `Blas.zgemv`, `Lapack.zgesv`, `Lapack.zgeev` (complex double precision on `Float64ComplexList`) *(implemented)*

### 3.4 CI Matrix (`.github/workflows/dart.yml`)

- `ubuntu-latest`: runs default suite + dedicated `linux-accelerated` job installing `libopenblas-dev liblapacke-dev libfftw3-dev` and asserting native backends load. *(implemented)*
- `macos-latest`: verifies Apple Accelerate (`Blas`, `Lapack`, `Fft`, `Vforce`) loads and passes `AccelerationMode.accelerated` tests. *(implemented)*
- `windows-latest`: installs MSYS2 UCRT64 OpenBLAS (`libopenblas.dll`) + FFTW3 (`libfftw3-3.dll`), adds `/ucrt64/bin` to `PATH`, asserts `Blas.isAvailable && Lapack.isAvailable && Fft.isAvailable`, and runs full accelerated test suite. *(implemented)*
- Web CI: runs `dart test --platform chrome -c dart2wasm` alongside JS Chrome tests. *(implemented)*

## 4. Implementation Status

- **Phase 1 (Complete)**:
  1. Fixed Windows FFI symbol binding via cached `lookupSymbol<NativeFunction<...>>().asFunction(..., isLeaf: true)` in `blas_native.dart`, `lapack_native.dart`, `fft_native.dart`, and `vforce_native.dart` (preserving `_posixDlopen` `RTLD_GLOBAL` + `@ffi.Native(..., isLeaf: true)` `.address` zero-copy fast paths on POSIX).
  2. Added `linux-accelerated` (OpenBLAS/LAPACKE/FFTW3), `macos-latest`, `windows-latest` (MSYS2 UCRT64 OpenBLAS + FFTW3), and Chrome `dart2wasm` jobs with explicit native-backend availability checks in `.github/workflows/dart.yml`.
- **Phase 2 (Complete)**:
  1. Added `dgetrf`, `dgetri`, `dgeqrf`, `dorgqr`, `dgeev`, plus single-precision `spotrf`, `sgetrf`, `sgesv`, `sgels`, `sgesvd`, and wired them into `LUDecomposition`, `QRDecomposition`, `CholeskyDecomposition`, `EigenvalueDecomposition`, and `solveDirect`, plus `Blas.dtrsm`/`strsm`/`dnrm2`/`snrm2` wiring across LU/Cholesky/QR triangular solves and `MatrixNormExtension.normFrobenius`.
  2. Vectorized `vforce_dart.dart` reductions (`sum`, `mean`, `variance`), `vsqrt`, `convolve`, and `correlate` with `Float64x2` / `Float64x2List.view`, and wired `TypedSeries`, `stats`, and contiguous `Tensor` (`sqrt`, `exp`, `log`) `Float64List` paths to `Vforce`.
- **Phase 3 (Complete)**:
  1. Complex BLAS/LAPACK (`Blas.zgemm`, `Blas.zgemv`, `Lapack.zgesv`, `Lapack.zgeev`) implemented on `Float64ComplexList` and wired into `tensor` `matmul`, `Matrix` GEMV, `solveDirect`, and `ComplexEigenvalueDecomposition` (`Matrix<Complex>.eigenvalue`).

## 5. Verification & Benchmarks

- Every routine in `Blas`, `Lapack`, `Fft`, and `Vforce` verified across `AccelerationMode.auto`, `AccelerationMode.dart`, and `AccelerationMode.accelerated` using `accelerationTest` on macOS, Linux (with OpenBLAS + FFTW3), and Windows (with MSYS2 UCRT64 OpenBLAS + FFTW3).
- Measure `asFunction(isLeaf: true)` vs `@ffi.Native(isLeaf: true)` overhead with `dart run bin/benchmark_runner.dart -s numeric` (ensuring `ddot 10,000` and `dgemm 64x64` do not regress).
- Verify `dart test --platform chrome -c dart2wasm` passes cleanly.

## 6. Recorded Architecture Decisions

- **No Native Assets (`hook/build.dart`)**: Avoid bundling native binaries or introducing `hooks` / `code_assets` / `native_toolchain_c` dependencies so pure-Dart/Flutter/Web builds never break in constrained environments. Users install system OpenBLAS/LAPACKE/FFTW3 packages on Linux/Windows as documented in `README.md`, while macOS/iOS use built-in `Accelerate.framework`.
- **Scalar `dart:math` for Non-Apple `Vforce` Transcendentals**: `vsqrt` and all reductions/convolutions in `VforceDart` use `Float64x2` SIMD, while non-Apple `vsin`, `vcos`, `vexp`, `vlog`, and `vpow` retain scalar `dart:math` calls for accuracy and simplicity.
- **Windows CI OpenBLAS & FFTW3 Provisioning**: CI provisions `mingw-w64-ucrt-x86_64-openblas` and `mingw-w64-ucrt-x86_64-fftw` via `msys2/setup-msys2@v2` and verifies `Blas.isAvailable && Lapack.isAvailable && Fft.isAvailable` so Windows FFI dynamic symbol resolution is exercised against real DLLs on every push.
- **OpenBLAS vs Reference BLAS/LAPACKE on Windows/Linux**: Some Linux distros package `cblas_` symbols in `libblas.so` vs `libopenblas.so`, and LAPACKE vs Fortran `dgesv_` symbol naming (`dgesv_` vs `LAPACKE_dgesv`). Maintain `hasSymbol` fallback probing for both Fortran `_` and C symbols.
