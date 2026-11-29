# Hardware Acceleration Design & Decisions

## Status

All planned 1.0 hardware-acceleration work in `package:data/acceleration.dart` (`Blas`, `Lapack`, `Fft`, `Vforce`) is complete and verified in CI across macOS (`Accelerate.framework`), Linux (`OpenBLAS` / `LAPACKE` / `FFTW3`), Windows (MSYS2 UCRT64 `libopenblas.dll` / `libfftw3-3.dll` via cached `DynamicLibrary.lookup` leaf closures), Web JS (`dart2js`), and Web Wasm (`dart2wasm`).

## Recorded Architectural Decisions

- **No Native Assets (`hook/build.dart`)**: Avoid bundling prebuilt native binaries or adding `hooks` / `code_assets` / `native_toolchain_c` dependencies so pure-Dart, Flutter, and Web builds never break in constrained environments. Users install system OpenBLAS/LAPACKE/FFTW3 packages on Linux and Windows as documented in `README.md`, while macOS/iOS use built-in `Accelerate.framework`.
- **Scalar `dart:math` for Non-Apple `Vforce` Transcendentals**: `VforceDart` vectorizes `vsqrt`, reductions (`sum`, `mean`, `variance`), `convolve`, and `correlate` with `Float64x2` SIMD, while non-Apple `vsin`, `vcos`, `vexp`, `vlog`, and `vpow` retain scalar `dart:math` calls for accuracy and simplicity.
- **Hybrid Symbol Binding (`library_loader_ffi.dart`)**: POSIX targets retain `_posixDlopen(..., RTLD_GLOBAL)` + `@ffi.Native(..., isLeaf: true)` zero-copy `.address` calls; Windows (`useDynamicLookup`) resolves DLL exports via cached `lookupSymbol<NativeFunction<...>>().asFunction(..., isLeaf: true)` closures with `Arena` buffer copies.
- **OpenBLAS / Reference BLAS Symbol Probing**: Maintain `hasSymbol` fallback probing for both C (`cblas_*`, `LAPACKE_*`) and Fortran (`*_`) symbol names across Linux and Windows distributions.

## Ongoing Maintenance & Benchmarks

- Keep `Blas.isAvailable`, `Lapack.isAvailable`, `Fft.isAvailable`, and `Vforce.isAvailable` assertions enabled in CI across `linux-accelerated`, `macos`, and `windows`.
- Track native FFI vs pure-Dart SIMD throughput with `dart run bin/benchmark_runner.dart -s numeric`.
