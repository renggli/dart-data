/// Numerical integration method for ordinary differential equations.
enum OdeMethod {
  /// Classical 4th-order Runge-Kutta with fixed step size.
  rk4,

  /// Adaptive 5(4) Dormand-Prince Runge-Kutta with dynamic step-size control.
  dormandPrince45,

  /// Implicit 2nd-order Backward Differentiation Formula for stiff problems.
  bdf2,

  /// Implicit 3-stage 5th-order Radau IIA solver for stiff differential
  /// equations.
  radau5,
}
