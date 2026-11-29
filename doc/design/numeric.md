# Design: Signal Processing, Multi-D Quadrature, ODE & Optimization

## 1. Context & Current State

`package:data/numeric.dart` (`lib/src/numeric/`) implements core numerical analysis algorithms with zero dependency on `symbolic`:

- **Calculus**: `derivative` (`calculus/derivative.dart`), `gradient`, `hessian`, `jacobian`.
- **Integration & Root Finding**: `integrate` (`integration/integration.dart` supporting `IntegrationMethod.gaussKronrod` and `IntegrationMethod.simpson`, infinite intervals, and `poles`), `solve` (`RootMethod.brent`, `RootMethod.newtonRaphson`, `RootMethod.bisection`), `solveSystem`.
- **ODEs** (`lib/src/numeric/ode/`): `solveOde` with `OdeMethod.rk4`, `OdeMethod.dormandPrince45`, and `OdeMethod.bdf2`, returning `OdeSolution`.
- **Optimization** (`lib/src/numeric/optimization/`): `minimize` with `OptimizationMethod` (`brent`, `nelderMead`, `bfgs`, `lbfgs`) plus `constrained.dart` (`BoxBound`, augmented Lagrangian, and smooth box-transformation).
- **Signal Processing & Interpolation**: `fft`, `fft2`, `convolve`, `correlate` (`fft/fft.dart`), 1D/2D interpolators (`LinearInterpolation`, `CubicSpline`, `PchipInterpolation`, `LagrangeInterpolation`, `StepInterpolation`, `BilinearInterpolation`, `BicubicInterpolation`), `curveFit`, `fitNonlinear`, `sampleCurve`.

## 2. Problem & Gaps

1. **Signal processing & spectral transforms**:
   - `fft.dart` only provides complex `fft` / `fft2` and 1D `convolve` / `correlate`. Missing real-to-complex `rfft` / `irfft` (half-spectrum symmetry), window functions (`hann`, `hamming`, `blackman`, `kaiser`), Short-Time Fourier Transform (`stft` / `istft`), Discrete Cosine Transform (`dct` / `idct`), and FIR/IIR filtering (`lfilter`, `filtfilt`).
2. **1D-only quadrature**:
   - `integrate` only integrates univariate functions `double Function(double)`. Missing 2D (`integrate2D` / `dblquad`-equivalent) and N-D adaptive cubature.
3. **ODE solver feature gaps**:
   - `solveOde` lacks root-finding event detection (`events` callbacks to locate zero crossings or terminate integration cleanly), continuous dense output (`OdeSolution.at(t)` interpolating between adaptive solver steps), and a higher-order implicit stiff solver (such as `radau5` or 4th-order Rosenbrock) beyond `OdeMethod.bdf2`.
4. **Optimization gaps**:
   - `OptimizationMethod.lbfgs` with `BoxBound`s currently routes through `constrained.dart`'s nonlinear coordinate transforms rather than native active-set / generalized Cauchy-point L-BFGS-B.
   - No linear programming solver (`solveLinearProgram`) for simplex / interior-point constrained optimization.

## 3. Proposed API & Architecture

### 3.1 Signal Processing (`lib/src/numeric/fft/` or `signal/`)

```dart
Float64ComplexList rfft(Float64List signal);
Float64List irfft(Float64ComplexList spectrum, {int? n});

Float64List dct(Float64List x, {int type = 2});
Float64List idct(Float64List x, {int type = 2});

enum WindowType { hann, hamming, blackman, rectangular }
Float64List window(WindowType type, int length, {bool periodic = true});

List<Float64ComplexList> stft(
  Float64List signal, {
  int windowSize = 256,
  int hopSize = 128,
  WindowType windowType = WindowType.hann,
});

Float64List filterSignal(Float64List b, Float64List a, Float64List x);
Float64List filtfilt(Float64List b, Float64List a, Float64List x);
```

### 3.2 Multi-Dimensional Quadrature (`lib/src/numeric/integration/`)

```dart
double integrate2D(
  double Function(double x, double y) function,
  double ax,
  double bx,
  double Function(double x) ay,
  double Function(double x) by, {
  IntegrationMethod method = IntegrationMethod.gaussKronrod,
  double tolerance = 1e-8,
});

double integrateN(
  double Function(Vector<double> x) function,
  Vector<double> lower,
  Vector<double> upper, {
  double tolerance = 1e-6,
  int maxEvaluations = 100000,
});
```

### 3.3 ODE Events, Dense Output & Higher-Order Stiff Solver (`lib/src/numeric/ode/`)

- Extend `OdeSolution` with continuous interpolation `Vector<double> at(double t)` (storing Dormand-Prince 45 7-stage dense-output polynomial coefficients per accepted step, or cubic Hermite interpolation for `rk4`/`bdf2`).
- Add `OdeEvent` callbacks (`double Function(double t, Vector<double> y) condition`, `bool terminal`, `int direction`) solved to machine tolerance via Brent (`solve`) inside step intervals.
- Add `OdeMethod.radau5` (3-stage 5th-order implicit Runge-Kutta with adaptive step size and finite-difference or user-supplied Jacobian).

### 3.4 Native L-BFGS-B & Linear Programming (`lib/src/numeric/optimization/`)

- Implement native projected-gradient / Cauchy-point active-set L-BFGS-B in `minimize` when only `bounds` are present with `OptimizationMethod.lbfgs` (or a dedicated bound-constrained path), handling active bounds exactly instead of asymptotic `tanh`/`exp` transforms.
- Add `solveLinearProgram` (revised simplex with Bland's rule anti-cycling) for `min cᵀx` subject to `A_ub x ≤ b_ub`, `A_eq x = b_eq`, and `BoxBound`s.

## 4. Implementation Plan / Phases

- **Phase 1 (1.0 Must-Have)**:
  1. Add `rfft` / `irfft`, `window`, and `dct` / `idct` built cleanly on top of existing `fft` (`Fft.fft`).
  2. Add `OdeSolution.at(double t)` dense output and `OdeEvent` root-finding support in `solveOde`.
  3. Implement native active-set L-BFGS-B for `BoxBound` constraints in `minimize`.
- **Phase 2 (Quadrature, Stiff ODEs & Filtering)**:
  1. Add `integrate2D` and `integrateN` (Genz-Malik adaptive cubature).
  2. Add `OdeMethod.radau5`.
  3. Add `stft`/`istft`, `filterSignal`, and `filtfilt`.
- **Phase 3 (Linear Programming)**:
  1. Implement `solveLinearProgram` using `linear` LU/triangular updates.

## 5. Verification & Benchmarks

- Test `rfft`/`irfft` against full `fft` across even/odd/prime lengths on VM and Chrome.
- Test `OdeEvent` and `OdeSolution.at` against analytical projectile bounce, pendulum period, and Lotka-Volterra benchmarks.
- Test `integrate2D` on non-rectangular domains (`∫_0^1 ∫_0^{sqrt(1-x^2)} ...`) and `solveLinearProgram` on standard Netlib-style LP fixtures.

## 6. Open Decisions / Risks

- **Package scope for signal processing**: Keep `numeric.dart` focused on fundamental numerical transforms/filters (`rfft`, `dct`, `window`, `stft`, `filterSignal`) rather than domain-specific audio/image pipelines, keeping `package:data` cohesive.
- **Dense output memory footprint**: Make dense-output stage coefficient storage opt-in (`bool denseOutput = false` on `solveOde`) so long ODE integrations that only need endpoint or sampled grids do not retain unnecessary per-step stage vectors.
