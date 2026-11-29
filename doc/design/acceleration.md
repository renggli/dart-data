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

- **Immediate 1.0 fix (DynamicLibrary `lookup` caching with leaf `asFunction(isLeaf: true)`)**:
  Replace bare `@ffi.Native` globals (which require `RTLD_GLOBAL`) on non-Apple or Windows platforms—or unify native function pointers across all platforms via `DynamicLibrary.lookup<ffi.NativeFunction<...>>(symbol).asFunction<...>(isLeaf: true)` cached in `late final` static fields inside `BlasNative`, `LapackNative`, `FftNative`, and `VforceNative`. `asFunction(..., isLeaf: true)` works identically on macOS, Linux, Android, and Windows without relying on `RTLD_GLOBAL` process-global pollution, and eliminates symbol collisions if another package loads a different BLAS/FFTW.
- **Longer-term Native Assets (`hook/build.dart`)**:
  Optionally bundle/link via `package:hooks` when `@ffi.Native(assetId: ...)` targets a build-hook-resolved asset, keeping pure-Dart fallback when no native library is present or on Web/Wasm.

### 3.2 Cross-Platform `Vforce` SIMD (`vforce_dart.dart`)

Accelerate `vforce_dart.dart` using `Float64x2List` / `Float32x4List` views for reductions (`sum`, `mean`, `variance`), `vsqrt`, `convolve`, and `correlate`, plus vector polynomial minimax approximations (or optional `libmvec` / SLEEF probing on Linux) so non-Apple platforms gain 2–4× speedup even in pure Dart.

### 3.3 Expanded `Lapack` & `Blas` Surface

Add to `lib/src/acceleration/lapack/lapack.dart` (with `*_dart.dart`, `*_native.dart`, `*_stub.dart` parity):

- `dgetrf` / `sgetrf` (LU factorization with pivots) and `dgetri`
- `dgeqrf` / `dorgqr` (Householder QR factorization)
- `dgeev` (general non-symmetric eigenvalues/eigenvectors)
- `spotrf`, `sgesv`, `sgels`, `sgesvd` (single-precision parity)
- `Blas.zgemm`, `Blas.zgemv`, `Lapack.zgesv` (complex double precision on `Float64ComplexList`)

### 3.4 CI Matrix (`.github/workflows/dart.yml`)

- `ubuntu-latest`: run default suite + a dedicated accelerated job installing `libopenblas-dev liblapacke-dev libfftw3-dev` and testing `AccelerationMode.accelerated`.
- `macos-latest`: verify Apple Accelerate (`Blas`, `Lapack`, `Fft`, `Vforce`) under `AccelerationMode.accelerated`.
- `windows-latest`: verify pure-Dart suite + OpenBLAS/FFTW DLL symbol resolution.
- Web CI: add `dart test --platform chrome -c dart2wasm` alongside JS Chrome tests.

## 4. Implementation Plan / Phases

- **Phase 1 (1.0 Must-Have)**:
  1. Fix Windows FFI symbol binding via cached `lookup<NativeFunction<...>>().asFunction(..., isLeaf: true)` in `blas_native.dart`, `lapack_native.dart`, `fft_native.dart`, and `vforce_native.dart` (remove `_posixDlopen` `RTLD_GLOBAL` hack).
  2. Add `macos-latest`, `windows-latest`, Linux OpenBLAS/FFTW, and Chrome `dart2wasm` jobs to `.github/workflows/dart.yml`.
- **Phase 2 (Performance & Precision Parity)**:
  1. Add `dgetrf`, `dgeqrf`, `dgeev`, and float32 `s*` LAPACK routines.
  2. Vectorize `vforce_dart.dart` reductions and `vsqrt`/`convolve` with `Float64x2List`.
- **Phase 3 (Native Assets & Complex BLAS/LAPACK)**:
  1. Prototype `hook/build.dart` (`package:hooks`) for optional OpenBLAS/FFTW bundling without adding mandatory build-time C toolchain requirements for pure-Dart users.
  2. Add complex `z*` BLAS/LAPACK bindings operating on `Float64ComplexList`.

## 5. Verification & Benchmarks

- Every routine in `Blas`, `Lapack`, `Fft`, and `Vforce` verified across `AccelerationMode.auto`, `AccelerationMode.dart`, and `AccelerationMode.accelerated` using `accelerationTest` on macOS, Linux (with OpenBLAS + FFTW3), and Windows.
- Measure `asFunction(isLeaf: true)` vs `@ffi.Native(isLeaf: true)` overhead with `dart run bin/benchmark_runner.dart -s numeric` (ensuring `ddot 10,000` and `dgemm 64x64` do not regress).
- Verify `dart test --platform chrome -c dart2wasm` passes cleanly.

## 6. Open Decisions / Risks

- **Native Assets vs Zero-Toolchain UX**: Requiring a C compiler or large prebuilt binaries in `hook/build.dart` can break Flutter/Dart builds in constrained environments. Any `hook/build.dart` must degrade gracefully to pure Dart when native toolchains/artifacts are unavailable.
- **OpenBLAS vs Reference BLAS/LAPACKE on Windows/Linux**: Some Linux distros package `cblas_` symbols in `libblas.so` vs `libopenblas.so`, and LAPACKE vs Fortran `dgesv_` symbol naming (`dgesv_` vs `LAPACKE_dgesv`). Maintain `hasSymbol` fallback probing for both Fortran `_` and C symbols.
