/// Numerical analysis library for integration, differentiation, root-finding,
/// optimization, ODEs, and signal processing.
///
/// Provides robust, efficient algorithms for problems in calculus, engineering,
/// and scientific computation where closed-form analytical solutions are
/// unavailable.
///
/// ## Key Capabilities
///
/// - **Numerical Calculus**: [derivative] for univariate differentiation, and
///   [gradient], [hessian], and [jacobian] for multivariate calculus.
/// - **Root Finding**: [solve] with [RootMethod] ([RootMethod.brent],
///   [RootMethod.newtonRaphson], [RootMethod.bisection]), and [solveSystem] for
///   multivariable systems.
/// - **Numerical Integration & Cubature**: [integrate] with [IntegrationMethod]
///   ([IntegrationMethod.gaussKronrod], [IntegrationMethod.simpson]),
///   2-dimensional [integrate2D], and adaptive N-dimensional [integrateN].
/// - **Optimization & Linear/Quadratic Programming**: [minimize] with
///   [OptimizationMethod] ([OptimizationMethod.nelderMead],
///   [OptimizationMethod.bfgs], [OptimizationMethod.lbfgs] with native active-set
///   L-BFGS-B for [BoxBound]s, [OptimizationMethod.brent],
///   [OptimizationMethod.differentialEvolution] global optimization), general
///   inequality/equality constraints, [solveLinearProgram] (revised simplex
///   returning [LinearProgramResult] and [LinearProgramStatus]), and
///   [solveQuadraticProgram] (active-set convex QP returning
///   [QuadraticProgramResult] and [QuadraticProgramStatus]).
/// - **Curve Fitting & Regression**: [curveFit] and [CurveModels] for
///   non-linear models, [leastSquares], [linearRegression],
///   [polynomialRegression], [multipleLinearRegression], and [fitNonlinear].
/// - **Sampling Grids & Adaptive Curve Sampling**: [linearSpaced],
///   [logarithmicSpaced], [geometricSpaced], and [sampleCurve] for generating
///   coordinate grids and discontinuity-aware adaptive curve samples.
/// - **Differential Equations**: [solveOde] with [OdeMethod]
///   ([OdeMethod.dormandPrince45], [OdeMethod.rk4], [OdeMethod.bdf2],
///   [OdeMethod.radau5]), mass-matrix / index-1 DAE support (`M * y' = f(t, y)`),
///   root-finding [OdeEvent]s ([OdeEventOccurrence]), continuous dense
///   evaluation (`OdeSolution.at`), and two-point boundary-value solver
///   [solveBvp] ([BvpSolution]).
/// - **Interpolation**: 1D linear ([LinearInterpolation]), cubic spline
///   ([CubicSplineInterpolation]), monotonic cubic ([PchipInterpolation]), and 2D bilinear
///   ([BilinearInterpolation]) / bicubic ([BicubicInterpolation]).
/// - **FFT & Signal Processing**: Complex 1D/2D transforms ([fft], [fft2]),
///   real-to-complex half-spectrum ([rfft], [irfft]), spectral windows ([window],
///   [WindowType]), discrete cosine transforms ([dct], [idct]), short-time
///   Fourier transforms ([stft], [istft]), Welch PSD estimation ([welchPsd],
///   [PowerSpectrum]), convolution/correlation ([convolve], [correlate],
///   [ConvolutionMode]), digital filter design ([designButterworth],
///   [designFir], [FilterCoefficients], [FilterType]), and FIR/IIR filtering
///   ([filterSignal], [filterZeroPhase]).
///
/// ## Example
///
/// ```dart
/// import 'dart:math';
/// import 'package:data/numeric.dart';
///
/// void main() {
///   // Approximate the integral of sin(x) from 0 to pi (exact value: 2.0)
///   final result = integrate((double x) => sin(x), 0.0, pi);
///   print('Integral of sin(x) on [0, pi]: $result');
///
///   // Find the root of cos(x) - x = 0 near x = 0.5
///   final root = solve((double x) => cos(x) - x, 0.0, b: 1.0);
///   print('Root: $root');
/// }
/// ```
///
/// @docImport 'src/numeric/calculus/derivative.dart';
/// @docImport 'src/numeric/calculus/gradient.dart';
/// @docImport 'src/numeric/calculus/hessian.dart';
/// @docImport 'src/numeric/calculus/jacobian.dart';
/// @docImport 'src/numeric/curve_fit/curve_fit.dart';
/// @docImport 'src/numeric/fft/fft.dart';
/// @docImport 'src/numeric/integration/integration.dart';
/// @docImport 'src/numeric/integration/multi_integration.dart';
/// @docImport 'src/numeric/interpolation/bicubic.dart';
/// @docImport 'src/numeric/interpolation/bilinear.dart';
/// @docImport 'src/numeric/interpolation/cubic_spline.dart';
/// @docImport 'src/numeric/interpolation/linear.dart';
/// @docImport 'src/numeric/interpolation/pchip.dart';
/// @docImport 'src/numeric/ode/ode_event.dart';
/// @docImport 'src/numeric/ode/ode_method.dart';
/// @docImport 'src/numeric/ode/solve_bvp.dart';
/// @docImport 'src/numeric/ode/solve_ode.dart';
/// @docImport 'src/numeric/optimization/linear_program.dart';
/// @docImport 'src/numeric/optimization/minimize.dart';
/// @docImport 'src/numeric/optimization/optimization_types.dart';
/// @docImport 'src/numeric/optimization/quadratic_program.dart';
/// @docImport 'src/numeric/root_finding/root_method.dart';
/// @docImport 'src/numeric/root_finding/solve.dart';
/// @docImport 'src/numeric/root_finding/solve_system.dart';
/// @docImport 'src/numeric/sampling/sampling.dart';
/// @docImport 'src/numeric/signal/filter.dart';
/// @docImport 'src/numeric/signal/spectral.dart';
library;

export 'src/numeric/calculus/derivative.dart';
export 'src/numeric/calculus/gradient.dart';
export 'src/numeric/calculus/hessian.dart';
export 'src/numeric/calculus/jacobian.dart';
export 'src/numeric/curve_fit/curve_fit.dart';
export 'src/numeric/fft/fft.dart';
export 'src/numeric/integration/integration.dart';
export 'src/numeric/integration/multi_integration.dart';
export 'src/numeric/interpolation/bicubic.dart';
export 'src/numeric/interpolation/bilinear.dart';
export 'src/numeric/interpolation/cubic_spline.dart';
export 'src/numeric/interpolation/interpolator.dart';
export 'src/numeric/interpolation/lagrange.dart';
export 'src/numeric/interpolation/linear.dart';
export 'src/numeric/interpolation/pchip.dart';
export 'src/numeric/interpolation/step.dart';
export 'src/numeric/ode/ode_event.dart';
export 'src/numeric/ode/ode_method.dart';
export 'src/numeric/ode/ode_solution.dart';
export 'src/numeric/ode/solve_bvp.dart';
export 'src/numeric/ode/solve_ode.dart';
export 'src/numeric/optimization/linear_program.dart';
export 'src/numeric/optimization/minimize.dart';
export 'src/numeric/optimization/optimization_types.dart';
export 'src/numeric/optimization/quadratic_program.dart';
export 'src/numeric/root_finding/root_method.dart';
export 'src/numeric/root_finding/solve.dart';
export 'src/numeric/root_finding/solve_system.dart';
export 'src/numeric/sampling/sampling.dart';
export 'src/numeric/signal/filter.dart';
export 'src/numeric/signal/spectral.dart';
