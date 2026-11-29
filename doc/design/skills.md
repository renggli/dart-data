# Design: Bundling First-Party Agent Skills in `package:data`

## 1. Context & Current State

Dart and Flutter packages distribute AI agent skills via the `package:skills` / `skills_lint` ecosystem:

- Workspace-only skills live in `.agents/skills/` (currently containing generic Dart tooling skills such as `dart-add-unit-test`, `dart-run-static-analysis`, `dart-use-primary-constructors`, etc.), and `.agents/` is excluded from pub.dev archives in `.pubignore`.
- Package-distributed consumer skills live in a top-level `skills/` directory at the repository root, which **is included** in the published `pub.dev` archive so consumers can run `dart run skills@ get` to install `package:data` guidance into their local agent environment.

Currently, `package:data` ships **no** `skills/` directory. Because `package:data` spans 10 subsystems (~117k LOC) with strict idioms (Dart 3.14 `new()` primary constructors, `package:data/<subsystem>.dart` targeted imports, zero-cost `Float64Matrix`/`Float64Vector`/`Float64Tensor` extension types, `Fn.*` / `Add.of` / `Mul.of` / `Pow.of` symbolic ASTs, and `AccelerationMode`), AI coding agents without package skills frequently hallucinate old `0.15.x` APIs (`package:data/matrix.dart`, `Vector.fromString`), import the full `package:data/data.dart` umbrella into web/Flutter bundles, or construct invalid symbolic ASTs.

## 2. Problem & Gaps

1. **No consumer skills in `skills/`**: Downstream users and their AI agents get zero guided knowledge when depending on `package:data`.
2. **High hallucination risk on 1.0 APIs**:
   - `0.16.0` removed `matrix.dart`, `vector.dart`, `Vector.fromString`, `Matrix.fromString`, `Vector.fromTensor`, `Matrix.fromTensor`, `Vector.distance`, and lazy matrix/vector operators. Agents trained on older Dart code will emit broken code without skills.
   - `symbolic` has non-obvious invariants (no `Sub`/`Div`/`Neg`/`Exp` classes; use `Fn.*`, `Variable`, `Expr.parse`, `Assumptions`, and distinguish `RealNumber` vs `IntegerNumber`/`FractionNumber`).
   - `numeric` uses solution-oriented names (`solve`, `minimize`, `integrate`, `solveOde`, `curveFit`) with typed method enums rather than algorithm-named functions.
3. **No automated lint or snippet verification for skills**: Without `skills_lint` and code-example tests, skill files can drift from the actual 1.0 API.

## 3. Proposed API & Architecture

### 3.1 Directory Layout & Naming Rules

Follow the `package:skills` / `skills_lint` specification:

- Place consumer skills in top-level `skills/` (published to pub.dev; do **not** add `skills/` to `.pubignore`).
- Keep `.agents/` in `.pubignore` (maintainer/workspace-only).
- Prefix every skill folder and `name:` frontmatter field with `data-` to prevent collisions across packages:

```text
skills/
├── data-overview/
│   └── SKILL.md
├── data-linear-tensor/
│   └── SKILL.md
├── data-dataframe/
│   └── SKILL.md
├── data-numeric-stats/
│   └── SKILL.md
└── data-symbolic/
    └── SKILL.md
```

### 3.2 Skill Scope (5 Focused Skills, Progressive Disclosure)

Keep each `SKILL.md` concise (< 250 lines) with high-signal rules, anti-patterns, and runnable Dart 3.14 snippets:

1. **`skills/data-overview/SKILL.md`**:
   - Import targeted libraries (`package:data/linear.dart`, `stats.dart`, `numeric.dart`, `dataframe.dart`, `tensor.dart`, `symbolic.dart`, `polynomial.dart`, `special.dart`, `type.dart`, `acceleration.dart`) instead of `package:data/data.dart` in Flutter/Web apps to minimize bundle size.
   - `DataType` selection (`DataType.float64`, `DataType.complex`, `DataType.fraction`), `AccelerationManager` / `AccelerationMode`, and migration notes from `0.15.x` (no `matrix.dart` or `vector.dart`).
2. **`skills/data-linear-tensor/SKILL.md`**:
   - `Matrix`, `Vector`, `Float64Matrix`, `Float64Vector`, `Tensor`, `Float64Tensor`, `Layout`, `Slice`, `einsum`.
   - Decompositions (`lu`, `qr`, `cholesky`, `svd`, `eigenvalue`), `solveVector`, `solveIterative`, sparse `CooMatrix`/`CsrMatrix`/`CscMatrix`.
   - Eager arithmetic semantics (operators produce concrete results; views use `slice`/`transpose`/`subMatrix`).
3. **`skills/data-dataframe/SKILL.md`**:
   - `DataFrame` / `Series` construction (`fromColumns`, `fromCsv`, `fromJson`, `fromRecords`, `fromArrowIpc`), `ValidityMask`, `GroupBy` (`Agg`), `join` (`JoinType`, `JoinMethod`), and Arrow C Data `exportTo`/`importFrom`.
4. **`skills/data-numeric-stats/SKILL.md`**:
   - Solution-oriented numeric entrypoints (`solve`, `solveSystem`, `integrate`, `minimize`, `solveOde`, `curveFit`, `fitNonlinear`, `fft`, `sampleCurve`) with method enums.
   - `stats` probability distributions (27 continuous/discrete/multivariate), hypothesis tests (`tTestOneSample`, `tTestTwoSample`, `oneWayAnova`, `chiSquaredTest`, etc.), `pca`, and `Bootstrap` / `Jackknife`.
5. **`skills/data-symbolic/SKILL.md`**:
   - Canonical AST construction (`Variable`, `IntegerNumber`, `FractionNumber`, `ComplexNumber`, `Fn.*`, `Add.of`, `Mul.of`, `Pow.of`, `Expr.parse`).
   - `Assumptions` & `VariableBounds`, `.simplify()`, `.derivative()`, `.integrate()`, `.limit()`, `.series()`, `.solve()`, `.solveOde()`, and bytecode compilation (`.toFunction1D()`, `.toComplexFunction1D()`).
   - Avoiding `RealNumber` where exact rational/algebraic simplification is expected.

### 3.3 Validation & CI Integration

- Add `skills_lint` (via `dart pub global run skills_lint` or dev dependency if zero-runtime-impact) to `.github/workflows/dart.yml` to enforce valid YAML frontmatter, `data-` naming prefix, and directory structure.
- Extract and compile/execute Dart code blocks inside `skills/*/SKILL.md` in `test/doc_examples_test.dart` (or a dedicated test) so skill examples never rot across API updates.

## 4. Implementation Plan / Phases

- **Phase 1 (1.0 Must-Have)**:
  1. Author the 5 `skills/data-*/SKILL.md` files grounded strictly in the 1.0 public API.
  2. Validate with `skills_lint` and add snippet verification to `test/doc_examples_test.dart`.
  3. Mention `dart run skills@ get` in `README.md` for AI-assisted workflows.
- **Phase 2 (Post-1.0 Refinement)**:
  1. Update skills alongside new subsystem releases (e.g., `DataFrame` vectorized `Series` operators, `ChebyshevSeries`, `OrdinaryLeastSquares`).
  2. Add optional `references/` files only if any skill grows beyond ~300 lines.

## 5. Verification & Benchmarks

- Run `skills_lint` with 0 errors/warnings.
- Run `dart pub publish --dry-run` and confirm `skills/data-*/SKILL.md` is included in the archive while `.agents/` remains excluded.
- Compile and run all Dart fenced blocks from `skills/*/SKILL.md` in CI.

## 6. Open Decisions / Risks

- **Granularity (5 skills vs 10 per-subsystem skills)**: 5 skills keep metadata token overhead low for agents scanning `SKILL.md` headers; splitting further is easy later if `symbolic` or `dataframe` grows significantly.
- **Dev-dependency vs global tool for `skills_lint`**: Check whether `skills_lint` has clean dependency constraints compatible with `sdk: ^3.14.0` before adding to `dev_dependencies`, or invoke it in CI via `dart pub global run`.
