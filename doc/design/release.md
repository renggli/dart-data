# 1.0 Launch Checklist & Pre-1.0 Iteration

## 1. Blockers & Missing Pieces for a 1.0 Launch

### Packaging & pub.dev Hygiene

- **Leaked runtime dependency (`pubspec.yaml`)**: `args: ^2.7.0` is in `dependencies` but only imported by `bin/benchmark_runner.dart` and `bin/cas_runner.dart` (`bin/` is excluded via `.pubignore`). Move `args` to `dev_dependencies`.
- **Missing pub.dev entrypoint example (`example/`)**: Add `example/example.dart` (or `example/main.dart`) for the pub.dev Example tab and `pana` scoring, plus runnable demos for `dataframe`, `tensor`, and `acceleration` leveraging the CSV datasets in `example/data/`.
- **Incomplete `pubspec.yaml` metadata & changelog**: Add `repository` and `issue_tracker` fields alongside `homepage`, bump the version to `1.0.0`, and add the `1.0.0` release notes to `CHANGELOG.md`.
- **Leaked test-only public API**: Hide or remove `ArrowIpc.encodeForTesting` (`lib/src/dataframe/arrow/arrow_ipc.dart`), currently annotated `@visibleForTesting` while exported publicly via `lib/dataframe.dart`.
- **Documentation discrepancies**:
  - Expand `lib/symbolic.dart` library documentation from a single-line summary to a full overview and runnable examples matching the other `lib/*.dart` entrypoints.
  - Reconcile the Arrow IPC description in `README.md` ("streaming/file format") with actual IPC stream support in `lib/src/dataframe/arrow/arrow_ipc.dart` (or implement the Arrow File Format per `dataframe.md`).
  - Update `lib/data.dart` description of `symbolic.dart` from "JIT compilation" to bytecode VM compilation.
  - Document Arrow IPC and Arrow C Data interoperability in `lib/dataframe.dart`.

## 2. Other Items to Iterate On Before 1.0

- **API Freeze & SemVer Surface Audit**:
  - Audit every `export` in `lib/*.dart` across all 10 public libraries to ensure internal helpers (`encodeForTesting`, unstable `Op`/`BytecodeEvaluator` internals, `CompressedPolynomial`/`DensePolynomial` implementations) are not exposed unintentionally.
  - Verify naming symmetry across subsystems (for example `Matrix.pseudoinverse` vs `pinv`, `Polynomial.chebyshevT` vs symbolic `chebyshevT`, `DataFrame.filter(List<bool>)` vs `filterBy`).
- **Package Boundary / Targeted Imports Guidance**:
  - Document prominently in `README.md` that production, web, and Flutter apps should import targeted sub-libraries (`package:data/linear.dart`, `package:data/stats.dart`, etc.) instead of the umbrella `package:data/data.dart` to minimize compile time and JS/Wasm bundle size, and benchmark tree-shaken bundle sizes per library.
- **External CAS Corpus Transparency (`bin/cas_runner.dart`)**:
  - Document pass rates and realistic boundaries for the external SymPy integration and differentiation corpora (`_integrate`, `_differentiate`) in `bin/README.md` alongside the built-in suites so 1.0 users understand what `integrate`, `solve`, and `solveOde` guarantee versus leave unevaluated.
- **pub.dev Score Automation (`pana`)**:
  - Add `dart pub global run pana --no-warning` validation to CI to verify a clean pub.dev score prior to publishing `1.0.0`.
- **Pre-release Bake**:
  - Cut a `1.0.0-rc.1` (or `0.16.0` on pub.dev first) to validate `pana`, pub.dev API documentation rendering, Flutter compatibility, and consumer feedback before tagging `1.0.0`.

## 3. Subsystem Design Docs

- [acceleration.md](acceleration.md): Hardware acceleration status and recorded architectural decisions.
- [dataframe.md](dataframe.md): DataFrame expressions, temporal/categorical types, and Arrow IPC/File support.
- [linear.md](linear.md): Sparse linear algebra, preconditioned Krylov solvers, and dense extensions.
- [numeric.md](numeric.md): Signal processing, multi-dimensional quadrature, and ODE/optimization extensions.
- [polynomial.md](polynomial.md): Polynomial / symbolic boundary alignment and multivariate factorization.
- [skills.md](skills.md): Agent skills packaging under `skills/`.
- [stats.md](stats.md): Applied regression models, KDE, multiple-testing corrections, and extra distributions.
- [tensor.md](tensor.md): Tensor reductions along axes, element-wise `Vforce` ops, and `Float64Tensor` fast paths.
