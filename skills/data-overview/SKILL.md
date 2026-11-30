---
name: data-overview
description: Architectural guide and import rules for package:data 1.0, covering targeted subsystem imports, DataType descriptors, AccelerationManager configuration, and migration from 0.15.x APIs.
---

# Dart Data Overview (`package:data` 1.0)

Use targeted subsystem imports in production, Web, and Flutter code to minimize compile time and tree-shaken JS/Wasm bundle size instead of importing the umbrella `package:data/data.dart`:

| Subsystem | Targeted Import | Purpose |
| --- | --- | --- |
| Type System | `package:data/type.dart` | `DataType`, `Field`, `Equality`, `Complex`, `Fraction`, `Quaternion` |
| Special Functions | `package:data/special.dart` | `gamma`, `beta`, `erf`, `besselJ`/`Y`/`I`/`K`, `lambertW`, elliptic/hypergeometric |
| Acceleration | `package:data/acceleration.dart` | `Blas`, `Lapack`, `Fft`, `Vforce`, `AccelerationManager`, `AccelerationMode` |
| Tensors | `package:data/tensor.dart` | Strided `Tensor`, `Float64Tensor`, `Layout`, `Slice`, contractions, `einsum` |
| Linear Algebra | `package:data/linear.dart` | `Matrix`, `Vector`, `Float64Matrix`/`Vector`, decompositions, sparse & Krylov |
| Polynomials | `package:data/polynomial.dart` | `Polynomial`, `RationalFunction.pade`, `ChebyshevSeries`, orthogonal families |
| Numeric Analysis | `package:data/numeric.dart` | `solve`, `integrate`, `minimize`, `solveOde`, `fitNonlinear`, `rfft`, `sampleCurve` |
| Statistics | `package:data/stats.dart` | 30 distributions, hypothesis tests, `OrdinaryLeastSquares`, `fitGlm`, `KernelDensity` |
| DataFrames | `package:data/dataframe.dart` | Columnar `DataFrame`, `Series`, joins, grouping, CSV/JSON/Arrow IPC & C Data |
| Symbolic CAS | `package:data/symbolic.dart` | Exact `Expr` AST, calculus, solvers, LaTeX/MathML, bytecode VM evaluators |

## Core Patterns & Idioms

- **Canonical `DataType` Allocation**: Pass explicit `DataType` descriptors (`DataType.float64`, `DataType.float32`, `DataType.int32`, `DataType.complex`, `DataType.fraction`) when creating homogeneous buffers or empty containers.
- **Hardware Acceleration Control**: Native BLAS/LAPACK/FFT/vForce kernels activate automatically in `AccelerationMode.auto`. Enforce native execution or pure-Dart fallback cleanly with a `try`/`finally` restore:

```dart
import 'package:data/acceleration.dart';
import 'package:data/type.dart';

void main() {
  final previousMode = AccelerationManager.mode;
  try {
    AccelerationManager.mode = AccelerationMode.dart;
    final list = DataType.float64.newList(4, fillValue: 2.0);
    final total = Vforce.sum(x: list);
    assert(total == 8.0);
  } finally {
    AccelerationManager.mode = previousMode;
  }
}
```

## Removed 0.15.x Patterns (Do Not Use)

- Do **not** import removed `package:data/matrix.dart` or `package:data/vector.dart`; import `package:data/linear.dart`.
- Do **not** call removed `Vector.fromString` or `Matrix.fromString`; parse values with `DataType.cast` or `DataFrame.fromCsv`.
- Do **not** call removed `Vector.fromTensor` or `Matrix.fromTensor`; use `tensor.asVectorView()` and `tensor.asMatrixView()` from `package:data/linear.dart`.
- Do **not** call removed `Vector.distance` / `distanceSquared`; use `(a - b).norm()`.
- Arithmetic operators on `Matrix`, `Vector`, `Tensor`, and `Polynomial` are **eager** (use `slice`/`transpose`/`subMatrix` for zero-copy views).
