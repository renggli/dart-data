// coverage:ignore-file
import 'dart:ffi' as ffi;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../type/types/complex.dart';
import '../utils/library_loader_ffi.dart';

/// Native FFT bindings via dart:ffi supporting Apple vDSP (macOS/iOS) and
/// FFTW3 (Linux/Android/Windows) using direct leaf typed data addresses.
abstract final class FftNative {
  /// Whether native FFT is available.
  static bool get isAvailable => _backend != _FftBackend.none;

  /// Computes 1D in-place complex FFT on [buffer] of size [length].
  static bool fft1d({
    required Float64ComplexList buffer,
    required int length,
    required bool inverse,
  }) => switch (_backend) {
    _FftBackend.vdsp => _fft1dVdsp(
      buffer: buffer,
      length: length,
      inverse: inverse,
    ),
    _FftBackend.fftw => _fft1dFftw(
      buffer: buffer,
      length: length,
      inverse: inverse,
    ),
    _FftBackend.none => false,
  };

  /// Computes 2D in-place complex FFT on flat row-major [buffer].
  static bool fft2d({
    required Float64ComplexList buffer,
    required int rows,
    required int cols,
    required bool inverse,
  }) => switch (_backend) {
    _FftBackend.vdsp => _fft2dVdsp(
      buffer: buffer,
      rows: rows,
      cols: cols,
      inverse: inverse,
    ),
    _FftBackend.fftw => _fft2dFftw(
      buffer: buffer,
      rows: rows,
      cols: cols,
      inverse: inverse,
    ),
    _FftBackend.none => false,
  };

  // --- vDSP Implementation (macOS / iOS) ---

  static ffi.Pointer<ffi.Void>? _getVdspSetup(int n, bool inverse) {
    if (!_hasVdsp) return null;
    final cache = inverse ? _vdspInvSetups : _vdspFwdSetups;
    final existing = cache[n];
    if (existing != null) return existing;
    if (cache.length >= _maxCacheSize) {
      final oldestKey = cache.keys.first;
      final evicted = cache.remove(oldestKey);
      if (evicted != null && evicted != ffi.nullptr) {
        _vdspDftDestroySetupD(evicted);
      }
    }
    final created = _vdspDftInterleavedCreateSetupD(
      ffi.nullptr,
      n,
      inverse ? _vDspDftInverse : _vDspDftForward,
      _vDspDftInterleavedComplextoComplex,
    );
    cache[n] = created;
    return created;
  }

  static void _butterfly2or4(
    Float64List data,
    int offset,
    int n,
    bool inverse,
  ) {
    if (n == 2) {
      final r0 = data[offset];
      final i0 = data[offset + 1];
      final r1 = data[offset + 2];
      final i1 = data[offset + 3];
      data[offset] = r0 + r1;
      data[offset + 1] = i0 + i1;
      data[offset + 2] = r0 - r1;
      data[offset + 3] = i0 - i1;
    } else if (n == 4) {
      final r0 = data[offset];
      final i0 = data[offset + 1];
      final r1 = data[offset + 2];
      final i1 = data[offset + 3];
      final r2 = data[offset + 4];
      final i2 = data[offset + 5];
      final r3 = data[offset + 6];
      final i3 = data[offset + 7];
      final er0 = r0 + r2;
      final ei0 = i0 + i2;
      final er1 = r0 - r2;
      final ei1 = i0 - i2;
      final or0 = r1 + r3;
      final oi0 = i1 + i3;
      final or1 = r1 - r3;
      final oi1 = i1 - i3;
      final tr = inverse ? -oi1 : oi1;
      final ti = inverse ? or1 : -or1;
      data[offset] = er0 + or0;
      data[offset + 1] = ei0 + oi0;
      data[offset + 2] = er1 + tr;
      data[offset + 3] = ei1 + ti;
      data[offset + 4] = er0 - or0;
      data[offset + 5] = ei0 - oi0;
      data[offset + 6] = er1 - tr;
      data[offset + 7] = ei1 - ti;
    }
  }

  static bool _fft1dVdsp({
    required Float64ComplexList buffer,
    required int length,
    required bool inverse,
  }) {
    if (length <= 1) return true;
    if (buffer.length < length) return false;

    final data = buffer.data;
    if (length == 2 || length == 4) {
      _butterfly2or4(data, 0, length, inverse);
    } else {
      final setup = _getVdspSetup(length, inverse);
      if (setup != null && setup != ffi.nullptr) {
        if (data.offsetInBytes % 16 == 0) {
          _vdspDftInterleavedExecuteD(setup, data.address, data.address);
        } else {
          final totalFloats = 2 * length;
          final aligned = Float64List(totalFloats)
            ..setRange(0, totalFloats, data);
          _vdspDftInterleavedExecuteD(setup, aligned.address, aligned.address);
          data.setRange(0, totalFloats, aligned);
        }
      } else if ((length & (length - 1)) == 0 &&
          _fft1dVdspSplitComplex(data, _log2(length), inverse)) {
        // Handled by native vDSP split-complex radix-2 FFT.
      } else if (_hasFftw) {
        return _fft1dFftw(buffer: buffer, length: length, inverse: inverse);
      } else {
        return false;
      }
    }

    if (inverse) {
      final factor = 1.0 / length;
      final totalFloats = 2 * length;
      for (var i = 0; i < totalFloats; i++) {
        data[i] *= factor;
      }
    }
    return true;
  }

  static ffi.Pointer<ffi.Void>? _getVdspFftSetup(int log2n) {
    if (!_hasVdspSplitFft) return null;
    if (_vdspFftSetup != ffi.nullptr && log2n <= _vdspFftSetupLog2n) {
      return _vdspFftSetup;
    }
    final targetLog2 = log2n < 16 ? 16 : log2n;
    final created = _vdspCreateFftSetupD(targetLog2, _kFftRadix2);
    if (created == ffi.nullptr) return null;
    if (_vdspFftSetup != ffi.nullptr) {
      _vdspDestroyFftSetupD(_vdspFftSetup);
    }
    _vdspFftSetup = created;
    _vdspFftSetupLog2n = targetLog2;
    return created;
  }

  /// Computes a large power-of-2 1D complex FFT via Apple vDSP split-complex
  /// radix-2 kernels (`vDSP_fft_zipD`).
  static bool _fft1dVdspSplitComplex(
    Float64List data,
    int log2n,
    bool inverse,
  ) {
    final setup = _getVdspFftSetup(log2n);
    if (setup == null || setup == ffi.nullptr) return false;
    final n = 1 << log2n;
    return using((arena) {
      final splitPtr = arena<_DspDoubleSplitComplex>();
      final realPtr = arena<ffi.Double>(n);
      final imagPtr = arena<ffi.Double>(n);
      splitPtr.ref.realp = realPtr;
      splitPtr.ref.imagp = imagPtr;

      _vdspCtozD(data.address, 2, splitPtr, 1, n);
      _vdspFftZipD(
        setup,
        splitPtr,
        1,
        log2n,
        inverse ? _vDspDftInverse : _vDspDftForward,
      );
      _vdspZtocD(splitPtr, 1, data.address, 2, n);
      return true;
    });
  }

  static bool _fft2dVdsp({
    required Float64ComplexList buffer,
    required int rows,
    required int cols,
    required bool inverse,
  }) {
    if (rows <= 0 || cols <= 0) return true;
    final total = rows * cols;
    if (buffer.length < total) return false;

    final rawSetupCols = (cols != 1 && cols != 2 && cols != 4)
        ? _getVdspSetup(cols, inverse)
        : null;
    final setupCols = (rawSetupCols != null && rawSetupCols != ffi.nullptr)
        ? rawSetupCols
        : null;
    final colsLog2 = (cols > 4 && setupCols == null && (cols & (cols - 1)) == 0)
        ? _log2(cols)
        : 0;

    final rawSetupRows = (rows != 1 && rows != 2 && rows != 4)
        ? _getVdspSetup(rows, inverse)
        : null;
    final setupRows = (rawSetupRows != null && rawSetupRows != ffi.nullptr)
        ? rawSetupRows
        : null;
    final rowsLog2 = (rows > 4 && setupRows == null && (rows & (rows - 1)) == 0)
        ? _log2(rows)
        : 0;

    // Acquire a single shared split-complex setup sized for max(colsLog2, rowsLog2)
    // so requesting the row setup can never destroy the column setup.
    final maxSplitLog2 = colsLog2 > rowsLog2 ? colsLog2 : rowsLog2;
    final splitSetup = maxSplitLog2 > 0 ? _getVdspFftSetup(maxSplitLog2) : null;
    final splitColsSetup = colsLog2 > 0 ? splitSetup : null;
    final splitRowsSetup = rowsLog2 > 0 ? splitSetup : null;

    final colsSupported =
        cols == 1 ||
        cols == 2 ||
        cols == 4 ||
        setupCols != null ||
        splitColsSetup != null;
    final rowsSupported =
        rows == 1 ||
        rows == 2 ||
        rows == 4 ||
        setupRows != null ||
        splitRowsSetup != null;

    if (!colsSupported || !rowsSupported) {
      if (_hasFftw) {
        return _fft2dFftw(
          buffer: buffer,
          rows: rows,
          cols: cols,
          inverse: inverse,
        );
      }
      return false;
    }

    final data = buffer.data;
    final rowStride = cols << 1;
    final direction = inverse ? _vDspDftInverse : _vDspDftForward;

    // 1. In-place 1D row transforms directly on contiguous row slices
    if (cols == 2 || cols == 4) {
      var rowOffset = 0;
      for (var r = 0; r < rows; r++, rowOffset += rowStride) {
        _butterfly2or4(data, rowOffset, cols, inverse);
      }
    } else if (setupCols != null) {
      if (data.offsetInBytes % 16 == 0) {
        var rowOffset = 0;
        for (var r = 0; r < rows; r++, rowOffset += rowStride) {
          final rowSlice = Float64List.sublistView(
            data,
            rowOffset,
            rowOffset + rowStride,
          );
          _vdspDftInterleavedExecuteD(
            setupCols,
            rowSlice.address,
            rowSlice.address,
          );
        }
      } else {
        final rowBuffer = Float64List(rowStride);
        var rowOffset = 0;
        for (var r = 0; r < rows; r++, rowOffset += rowStride) {
          rowBuffer.setRange(0, rowStride, data, rowOffset);
          _vdspDftInterleavedExecuteD(
            setupCols,
            rowBuffer.address,
            rowBuffer.address,
          );
          data.setRange(rowOffset, rowOffset + rowStride, rowBuffer);
        }
      }
    } else if (splitColsSetup != null) {
      using((arena) {
        final splitPtr = arena<_DspDoubleSplitComplex>();
        splitPtr.ref.realp = arena<ffi.Double>(cols);
        splitPtr.ref.imagp = arena<ffi.Double>(cols);
        var rowOffset = 0;
        for (var r = 0; r < rows; r++, rowOffset += rowStride) {
          final rowSlice = Float64List.sublistView(
            data,
            rowOffset,
            rowOffset + rowStride,
          );
          _vdspCtozD(rowSlice.address, 2, splitPtr, 1, cols);
          _vdspFftZipD(splitColsSetup, splitPtr, 1, colsLog2, direction);
          _vdspZtocD(splitPtr, 1, rowSlice.address, 2, cols);
        }
      });
    }

    // 2. In-place 1D column transforms with pointer stepping
    if (rows > 1) {
      final colBuffer = Float64List(rows << 1);
      if (splitRowsSetup != null) {
        using((arena) {
          final splitPtr = arena<_DspDoubleSplitComplex>();
          splitPtr.ref.realp = arena<ffi.Double>(rows);
          splitPtr.ref.imagp = arena<ffi.Double>(rows);
          for (var c = 0; c < cols; c++) {
            var srcIdx = c << 1;
            var colIdx = 0;
            for (var r = 0; r < rows; r++) {
              colBuffer[colIdx] = data[srcIdx];
              colBuffer[colIdx + 1] = data[srcIdx + 1];
              colIdx += 2;
              srcIdx += rowStride;
            }
            _vdspCtozD(colBuffer.address, 2, splitPtr, 1, rows);
            _vdspFftZipD(splitRowsSetup, splitPtr, 1, rowsLog2, direction);
            _vdspZtocD(splitPtr, 1, colBuffer.address, 2, rows);
            var dstIdx = c << 1;
            colIdx = 0;
            for (var r = 0; r < rows; r++) {
              data[dstIdx] = colBuffer[colIdx];
              data[dstIdx + 1] = colBuffer[colIdx + 1];
              colIdx += 2;
              dstIdx += rowStride;
            }
          }
        });
      } else {
        for (var c = 0; c < cols; c++) {
          var srcIdx = c << 1;
          var colIdx = 0;
          for (var r = 0; r < rows; r++) {
            colBuffer[colIdx] = data[srcIdx];
            colBuffer[colIdx + 1] = data[srcIdx + 1];
            colIdx += 2;
            srcIdx += rowStride;
          }
          if (rows == 2 || rows == 4) {
            _butterfly2or4(colBuffer, 0, rows, inverse);
          } else if (setupRows != null) {
            _vdspDftInterleavedExecuteD(
              setupRows,
              colBuffer.address,
              colBuffer.address,
            );
          }
          var dstIdx = c << 1;
          colIdx = 0;
          for (var r = 0; r < rows; r++) {
            data[dstIdx] = colBuffer[colIdx];
            data[dstIdx + 1] = colBuffer[colIdx + 1];
            colIdx += 2;
            dstIdx += rowStride;
          }
        }
      }
    }

    if (inverse) {
      final factor = 1.0 / total;
      final totalFloats = 2 * total;
      for (var i = 0; i < totalFloats; i++) {
        data[i] *= factor;
      }
    }
    return true;
  }

  // --- FFTW3 Implementation (Linux / Android / Windows) ---

  static ffi.Pointer<ffi.Void>? _getFftw1dPlan(int n, bool inverse) {
    if (!_hasFftw) return null;
    final cache = inverse ? _fftw1dInvPlans : _fftw1dFwdPlans;
    final existing = cache[n];
    if (existing != null) return existing;
    if (cache.length >= _maxCacheSize) {
      final oldestKey = cache.keys.first;
      final evicted = cache.remove(oldestKey);
      if (evicted != null && evicted != ffi.nullptr) {
        if (useDynamicLookup) {
          _dynFftwDestroyPlan?.call(evicted);
        } else {
          _fftwDestroyPlan(evicted);
        }
      }
    }
    final ffi.Pointer<ffi.Void> created;
    if (useDynamicLookup) {
      final fn = _dynFftwPlanDft1d;
      if (fn == null) return null;
      created = fn(
        n,
        ffi.nullptr,
        ffi.nullptr,
        inverse ? _fftwBackward : _fftwForward,
        _fftwEstimate | _fftwUnaligned,
      );
    } else {
      created = _fftwPlanDft1d(
        n,
        ffi.nullptr,
        ffi.nullptr,
        inverse ? _fftwBackward : _fftwForward,
        _fftwEstimate | _fftwUnaligned,
      );
    }
    if (created != ffi.nullptr) {
      cache[n] = created;
    }
    return created;
  }

  static ffi.Pointer<ffi.Void>? _getFftw2dPlan(
    int rows,
    int cols,
    bool inverse,
  ) {
    if (!_hasFftw) return null;
    final key = (rows << 32) | cols;
    final cache = inverse ? _fftw2dInvPlans : _fftw2dFwdPlans;
    final existing = cache[key];
    if (existing != null) return existing;
    if (cache.length >= _maxCacheSize) {
      final oldestKey = cache.keys.first;
      final evicted = cache.remove(oldestKey);
      if (evicted != null && evicted != ffi.nullptr) {
        if (useDynamicLookup) {
          _dynFftwDestroyPlan?.call(evicted);
        } else {
          _fftwDestroyPlan(evicted);
        }
      }
    }
    final ffi.Pointer<ffi.Void> created;
    if (useDynamicLookup) {
      final fn = _dynFftwPlanDft2d;
      if (fn == null) return null;
      created = fn(
        rows,
        cols,
        ffi.nullptr,
        ffi.nullptr,
        inverse ? _fftwBackward : _fftwForward,
        _fftwEstimate | _fftwUnaligned,
      );
    } else {
      created = _fftwPlanDft2d(
        rows,
        cols,
        ffi.nullptr,
        ffi.nullptr,
        inverse ? _fftwBackward : _fftwForward,
        _fftwEstimate | _fftwUnaligned,
      );
    }
    if (created != ffi.nullptr) {
      cache[key] = created;
    }
    return created;
  }

  static bool _fft1dFftw({
    required Float64ComplexList buffer,
    required int length,
    required bool inverse,
  }) {
    if (!_hasFftw) return false;
    if (buffer.length < length) return false;
    if (length <= 1) return true;

    final plan = _getFftw1dPlan(length, inverse);
    if (plan == null || plan == ffi.nullptr) {
      return false;
    }

    final data = buffer.data;
    final totalFloats = 2 * length;
    if (useDynamicLookup) {
      final fn = _dynFftwExecuteDft;
      if (fn == null) return false;
      using((arena) {
        final bufPtr = copyFloat64ToArena(arena, data, 0, totalFloats);
        fn(plan, bufPtr, bufPtr);
        copyFloat64FromArena(bufPtr, data, 0, totalFloats);
      });
    } else {
      _fftwExecuteDft(plan, data.address, data.address);
    }

    if (inverse) {
      final factor = 1.0 / length;
      for (var i = 0; i < totalFloats; i++) {
        data[i] *= factor;
      }
    }
    return true;
  }

  static bool _fft2dFftw({
    required Float64ComplexList buffer,
    required int rows,
    required int cols,
    required bool inverse,
  }) {
    if (!_hasFftw) return false;
    if (rows <= 0 || cols <= 0) return true;
    final total = rows * cols;
    if (buffer.length < total) return false;
    if (total <= 1) return true;

    final plan = _getFftw2dPlan(rows, cols, inverse);
    if (plan == null || plan == ffi.nullptr) {
      return false;
    }

    final data = buffer.data;
    final totalFloats = 2 * total;
    if (useDynamicLookup) {
      final fn = _dynFftwExecuteDft;
      if (fn == null) return false;
      using((arena) {
        final bufPtr = copyFloat64ToArena(arena, data, 0, totalFloats);
        fn(plan, bufPtr, bufPtr);
        copyFloat64FromArena(bufPtr, data, 0, totalFloats);
      });
    } else {
      _fftwExecuteDft(plan, data.address, data.address);
    }

    if (inverse) {
      final factor = 1.0 / total;
      for (var i = 0; i < totalFloats; i++) {
        data[i] *= factor;
      }
    }
    return true;
  }

  static int _log2(int value) {
    var v = value;
    var log = 0;
    while (v > 1) {
      v >>= 1;
      log++;
    }
    return log;
  }

  static final List<ffi.DynamicLibrary> _libs = platformFftLibraries;

  static final bool _hasVdsp =
      hasSymbol('vDSP_DFT_Interleaved_CreateSetupD', _libs) &&
      hasSymbol('vDSP_DFT_Interleaved_ExecuteD', _libs);

  static final bool _hasVdspSplitFft =
      hasSymbol('vDSP_create_fftsetupD', _libs) &&
      hasSymbol('vDSP_destroy_fftsetupD', _libs) &&
      hasSymbol('vDSP_fft_zipD', _libs) &&
      hasSymbol('vDSP_ctozD', _libs) &&
      hasSymbol('vDSP_ztocD', _libs);

  static final bool _hasFftw =
      hasSymbol('fftw_plan_dft_1d', _libs) &&
      hasSymbol('fftw_execute_dft', _libs) &&
      hasSymbol('fftw_destroy_plan', _libs);

  static final _FftBackend _backend = () {
    if (_hasVdsp) return _FftBackend.vdsp;
    if (_hasFftw) return _FftBackend.fftw;
    return _FftBackend.none;
  }();

  static const int _maxCacheSize = 64;

  static final Map<int, ffi.Pointer<ffi.Void>> _vdspFwdSetups = {};
  static final Map<int, ffi.Pointer<ffi.Void>> _vdspInvSetups = {};
  static ffi.Pointer<ffi.Void> _vdspFftSetup = ffi.nullptr;
  static int _vdspFftSetupLog2n = 0;

  static final Map<int, ffi.Pointer<ffi.Void>> _fftw1dFwdPlans = {};
  static final Map<int, ffi.Pointer<ffi.Void>> _fftw1dInvPlans = {};
  static final Map<int, ffi.Pointer<ffi.Void>> _fftw2dFwdPlans = {};
  static final Map<int, ffi.Pointer<ffi.Void>> _fftw2dInvPlans = {};

  static final _dynFftwPlanDft1d =
      lookupSymbol<ffi.NativeFunction<_FftwPlanDft1dNative>>(
        'fftw_plan_dft_1d',
        _libs,
      )?.asFunction<_FftwPlanDft1dDart>(isLeaf: true);
  static final _dynFftwPlanDft2d =
      lookupSymbol<ffi.NativeFunction<_FftwPlanDft2dNative>>(
        'fftw_plan_dft_2d',
        _libs,
      )?.asFunction<_FftwPlanDft2dDart>(isLeaf: true);
  static final _dynFftwDestroyPlan =
      lookupSymbol<ffi.NativeFunction<_FftwDestroyPlanNative>>(
        'fftw_destroy_plan',
        _libs,
      )?.asFunction<_FftwDestroyPlanDart>(isLeaf: true);
  static final _dynFftwExecuteDft =
      lookupSymbol<ffi.NativeFunction<_FftwExecuteDftNative>>(
        'fftw_execute_dft',
        _libs,
      )?.asFunction<_FftwExecuteDftDart>(isLeaf: true);
}

typedef _FftwPlanDft1dNative = ffi.Pointer<ffi.Void> Function(
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Uint32,
);
typedef _FftwPlanDft1dDart = ffi.Pointer<ffi.Void> Function(
  int,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  int,
  int,
);

typedef _FftwPlanDft2dNative = ffi.Pointer<ffi.Void> Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  ffi.Int32,
  ffi.Uint32,
);
typedef _FftwPlanDft2dDart = ffi.Pointer<ffi.Void> Function(
  int,
  int,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
  int,
  int,
);

typedef _FftwDestroyPlanNative = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _FftwDestroyPlanDart = void Function(ffi.Pointer<ffi.Void>);

typedef _FftwExecuteDftNative = ffi.Void Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
);
typedef _FftwExecuteDftDart = void Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Double>,
  ffi.Pointer<ffi.Double>,
);

// --- FFI Function Bindings ---

@ffi.Native<ffi.Void Function(ffi.Pointer<ffi.Void>)>(
  symbol: 'vDSP_DFT_DestroySetupD',
  isLeaf: true,
)
external void _vdspDftDestroySetupD(ffi.Pointer<ffi.Void> setup);

@ffi.Native<
  ffi.Pointer<ffi.Void> Function(
    ffi.Pointer<ffi.Void>,
    ffi.Uint64,
    ffi.Int32,
    ffi.Uint32,
  )
>(symbol: 'vDSP_DFT_Interleaved_CreateSetupD', isLeaf: true)
external ffi.Pointer<ffi.Void> _vdspDftInterleavedCreateSetupD(
  ffi.Pointer<ffi.Void> previous,
  int length,
  int direction,
  int dataType,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Void>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Double>,
  )
>(symbol: 'vDSP_DFT_Interleaved_ExecuteD', isLeaf: true)
external void _vdspDftInterleavedExecuteD(
  ffi.Pointer<ffi.Void> setup,
  ffi.Pointer<ffi.Double> inReal,
  ffi.Pointer<ffi.Double> outReal,
);

final class _DspDoubleSplitComplex extends ffi.Struct {
  external ffi.Pointer<ffi.Double> realp;
  external ffi.Pointer<ffi.Double> imagp;
}

@ffi.Native<ffi.Pointer<ffi.Void> Function(ffi.Uint64, ffi.Int32)>(
  symbol: 'vDSP_create_fftsetupD',
  isLeaf: true,
)
external ffi.Pointer<ffi.Void> _vdspCreateFftSetupD(int log2n, int radix);

@ffi.Native<ffi.Void Function(ffi.Pointer<ffi.Void>)>(
  symbol: 'vDSP_destroy_fftsetupD',
  isLeaf: true,
)
external void _vdspDestroyFftSetupD(ffi.Pointer<ffi.Void> setup);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Double>,
    ffi.IntPtr,
    ffi.Pointer<_DspDoubleSplitComplex>,
    ffi.IntPtr,
    ffi.Uint64,
  )
>(symbol: 'vDSP_ctozD', isLeaf: true)
external void _vdspCtozD(
  ffi.Pointer<ffi.Double> c,
  int ic,
  ffi.Pointer<_DspDoubleSplitComplex> z,
  int iz,
  int n,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<_DspDoubleSplitComplex>,
    ffi.IntPtr,
    ffi.Pointer<ffi.Double>,
    ffi.IntPtr,
    ffi.Uint64,
  )
>(symbol: 'vDSP_ztocD', isLeaf: true)
external void _vdspZtocD(
  ffi.Pointer<_DspDoubleSplitComplex> z,
  int iz,
  ffi.Pointer<ffi.Double> c,
  int ic,
  int n,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Void>,
    ffi.Pointer<_DspDoubleSplitComplex>,
    ffi.IntPtr,
    ffi.Uint64,
    ffi.Int32,
  )
>(symbol: 'vDSP_fft_zipD', isLeaf: true)
external void _vdspFftZipD(
  ffi.Pointer<ffi.Void> setup,
  ffi.Pointer<_DspDoubleSplitComplex> c,
  int ic,
  int log2n,
  int direction,
);

@ffi.Native<
  ffi.Pointer<ffi.Void> Function(
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Uint32,
  )
>(symbol: 'fftw_plan_dft_1d', isLeaf: true)
external ffi.Pointer<ffi.Void> _fftwPlanDft1d(
  int n,
  ffi.Pointer<ffi.Double> inBuf,
  ffi.Pointer<ffi.Double> outBuf,
  int sign,
  int flags,
);

@ffi.Native<
  ffi.Pointer<ffi.Void> Function(
    ffi.Int32,
    ffi.Int32,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Double>,
    ffi.Int32,
    ffi.Uint32,
  )
>(symbol: 'fftw_plan_dft_2d', isLeaf: true)
external ffi.Pointer<ffi.Void> _fftwPlanDft2d(
  int n0,
  int n1,
  ffi.Pointer<ffi.Double> inBuf,
  ffi.Pointer<ffi.Double> outBuf,
  int sign,
  int flags,
);

@ffi.Native<ffi.Void Function(ffi.Pointer<ffi.Void>)>(
  symbol: 'fftw_destroy_plan',
  isLeaf: true,
)
external void _fftwDestroyPlan(ffi.Pointer<ffi.Void> plan);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Void>,
    ffi.Pointer<ffi.Double>,
    ffi.Pointer<ffi.Double>,
  )
>(symbol: 'fftw_execute_dft', isLeaf: true)
external void _fftwExecuteDft(
  ffi.Pointer<ffi.Void> plan,
  ffi.Pointer<ffi.Double> inBuf,
  ffi.Pointer<ffi.Double> outBuf,
);

enum _FftBackend { none, vdsp, fftw }

const int _vDspDftForward = 1;
const int _vDspDftInverse = -1;
const int _vDspDftInterleavedComplextoComplex = 0;
const int _kFftRadix2 = 0;

const int _fftwForward = -1;
const int _fftwBackward = 1;
const int _fftwUnaligned = 1 << 1;
const int _fftwEstimate = 1 << 6;
