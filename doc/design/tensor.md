# Design: Tensor Ergonomics, Indexing & Unboxed Fast Paths

## 1. Context & Current State

`package:data/tensor.dart` implements generalized N-dimensional strided arrays:

- Core types: `Tensor<T>` (`lib/src/tensor/tensor.dart`), `Layout` and `Slice` (`lib/src/tensor/layout.dart`), and zero-cost extension type `Float64Tensor` (`lib/src/tensor/float64_tensor.dart`).
- Operations (`lib/src/tensor/operations/`):
  - `operation.dart`: elementwise `+`, `-`, `*`, `/`, unary `-`, `abs`, `sqrt`, `exp`, `log`, `<`, `<=`, `>`, `>=`, `equalTo`, `notEqualTo`, logical `~`, `&`, `|`, `^` (`OperationTensorExtension`, `LogicalTensorExtension`).
  - `manipulation.dart`: `concatenate`, `stack`, `split`, `splitWithSizes`, `tile`, `pad`.
  - `reduction.dart`: `sum`, `prod`, `mean`, `min`, `max`, `variance`, `std`, `norm`, `argmin`, `argmax`, `all`, `any`.
  - `matmul.dart` & `contraction.dart` & `einsum.dart`: batched `matmul` (via `Blas`), `tensordot`, `innerProduct`, `outerProduct`, `einsum`.
- Dependency invariants (`test/deps_test.dart`): `tensor` depends only on `type` and `acceleration`.

## 2. Problem & Gaps

1. **Missing standard constructors**: No `Tensor.zeros`, `Tensor.ones`, `Tensor.eye`, `Tensor.arange`, or `Tensor.linspace` (users must call `Tensor.filled(0.0, shape: ...)`).
2. **Incomplete elementwise math & clamping**: `OperationTensorExtension` has `abs`/`sqrt`/`exp`/`log` (using `Vforce` on `double`), but lacks `sin`, `cos`, `tan`, `pow`, `clip`, `floor`, `ceil`, `round`.
3. **Missing conditional selection, indexing & sorting**: No `where(condition, x, y)`, boolean-mask indexing, `take` / `gather` / `scatter`, `repeat`, `sort` / `argsort`, or `cumsum` / `cumprod`.
4. **Incomplete `Float64Tensor` fast paths**: `Float64Tensor` (`lib/src/tensor/float64_tensor.dart`) specializes `+`, `-`, `*`, `/`, unary `-`, and layout views (`reshape`, `transpose`, `swapAxes`, `squeeze`, `unsqueeze`, `flip`, `getRange`, `slice`), but lacks unboxed extension methods for `matmul`, reductions (`sum`, `mean`, `min`, `max`, `variance`, `std`, `norm`), and `Vforce` transcendentals (`sin`, `cos`, `exp`, `log`, `sqrt`).
5. **Removed `Tensor` ↔ `Matrix`/`Vector` constructors**: `0.16.0` removed `Vector.fromTensor` and `Matrix.fromTensor` in favor of `Float64Matrix`/`Float64Vector`, leaving no zero-copy `Tensor` → `Matrix`/`Vector` view conversion when reshaping rank-1/rank-2 tensors for linear algebra.

## 3. Proposed API & Architecture

### 3.1 Creation Factories (`Tensor<T>`)

```dart
factory Tensor.zeros(List<int> shape, {DataType<T>? type});
factory Tensor.ones(List<int> shape, {DataType<T>? type});
static Tensor<T> eye<T>(int rows, {int? cols, int offset = 0, DataType<T>? type});
static Tensor<double> arange(double start, double stop, {double step = 1.0});
static Tensor<double> linspace(double start, double stop, int count, {bool endpoint = true});
```

### 3.2 Elementwise Math, Selection & Indexing (`lib/src/tensor/operations/`)

- Extend `OperationTensorExtension<T>` with `sin()`, `cos()`, `tan()`, `pow(Object exponent)`, `clip(T min, T max)`, `floor()`, `ceil()`, `round()`, dispatching contiguous `Float64List` buffers through `Vforce` (`vsin`, `vcos`, `vpow`, etc.).
- Add `Tensor.where<T>(Tensor<bool> condition, Tensor<T> x, Tensor<T> y)` (broadcasting all three shapes).
- Add axis-aware indexing & cumulative ops in `manipulation.dart` / `reduction.dart`:
  - `Tensor<T> gather(int axis, Tensor<int> indices)` and `Tensor<T> take(Tensor<int> indices, {int? axis})`
  - `Tensor<T> repeat(int repeats, {int? axis})`
  - `Tensor<T> cumsum({int? axis})` and `Tensor<T> cumprod({int? axis})`
  - `Tensor<T> sort({int axis = -1, bool descending = false})` and `Tensor<int> argsort({int axis = -1, bool descending = false})`

### 3.3 `Float64Tensor` Unboxed Completion

Mirror the unboxed contiguous fast paths in `Float64Tensor`:

- `Float64Tensor matmul(Float64Tensor other)`
- `double sumAll()`, `Float64Tensor sum({List<int>? axes, bool keepDims = false})`, `mean`, `min`, `max`, `norm()`
- `Float64Tensor abs()`, `sqrt()`, `exp()`, `log()`, `sin()`, `cos()`, `pow(double exponent)`, `clip(double min, double max)`

### 3.4 Zero-Copy `Tensor` ↔ `Matrix`/`Vector` Bridge (`linear` subsystem)

Because `tensor` must never depend on `linear` (`test/deps_test.dart`), place zero-copy view extensions on `Tensor<T>` inside `lib/src/linear/` (exported by `lib/linear.dart`):

```dart
extension TensorLinearViewExtension<T> on Tensor<T> {
  /// Zero-copy [Matrix] view sharing this rank-2 tensor's [data] and [layout].
  Matrix<T> asMatrixView();

  /// Zero-copy [Vector] view sharing this rank-1 tensor's [data] and [layout].
  Vector<T> asVectorView();
}
```

(Verify `Matrix` and `Vector` internal `Layout` representation supports arbitrary rank-2 / rank-1 strided `Tensor`s without copying.)

## 4. Implementation Plan / Phases

- **Phase 1 (1.0 Must-Have)**:
  1. Add `Tensor.zeros`, `Tensor.ones`, `Tensor.eye`, `Tensor.arange`, `Tensor.linspace`.
  2. Add `TensorLinearViewExtension` (`asMatrixView`, `asVectorView`) in `lib/src/linear/` and document the zero-copy bridge in the `0.16`/`1.0` migration notes.
  3. Add `Tensor.where`, `clip`, `sin`, `cos`, `pow`, `cumsum`, and `Float64Tensor` unboxed `matmul`/`sum`/`mean`/`Vforce` ops.
- **Phase 2 (Indexing & Sorting)**:
  1. Implement `gather`, `take`, `scatter`, `repeat`, `sort`, `argsort`, `cumprod`, `floor`, `ceil`, `round`.
  2. Add boolean mask selection (`maskSelect(Tensor<bool> mask)`).

## 5. Verification & Benchmarks

- Mirror tests in `test/tensor/tensor_test.dart`, `test/tensor/float64_tensor_test.dart`, and `test/tensor/operations/*_test.dart` covering non-contiguous (transposed/sliced/broadcasted) layouts, empty tensors, and Chrome/VM parity.
- Verify `sharesMemoryWith` invariants for `asMatrixView()`/`asVectorView()`.
- Benchmark `Float64Tensor` elementwise `Vforce` ops and `matmul` in `bin/benchmark_runner.dart`.

## 6. Open Decisions / Risks

- **Static factories vs top-level functions for `arange` / `linspace`**: `numeric.dart` already exports `linearSpaced`; keep `Tensor.arange` / `Tensor.linspace` as static constructors on `Tensor` (and `Float64Tensor`) to avoid top-level name collisions while offering familiar tensor ergonomics.
- **Non-contiguous `Float64Tensor` fast paths**: Ensure `Float64Tensor` extension methods fall back cleanly to strided `Tensor<double>` loops whenever `!isContiguous || offset != 0`.
