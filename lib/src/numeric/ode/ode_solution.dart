import '../../linear/vector.dart';
import 'ode_event.dart';

/// Trajectory of an ODE simulation containing time points [t], state vectors
/// [y], detected [events], and optional continuous dense output ([at]).
final class OdeSolution {
  /// Constructs an ODE solution.
  const new({
    required this.t,
    required this.y,
    this.events = const [],
    this.converged = true,
  }) : _denseEvaluator = null;

  /// Creates an ODE solution carrying continuous dense interpolation.
  const new dense(
    this.t,
    this.y,
    this._denseEvaluator, {
    this.events = const [],
    this.converged = true,
  });

  /// The recorded time points.
  final List<double> t;

  /// The state vectors at each corresponding time point.
  final List<Vector<double>> y;

  /// All detected [OdeEventOccurrence] roots recorded in chronological order.
  final List<OdeEventOccurrence> events;

  /// Whether the solver reached the final time target (or a terminal event)
  /// within maximum steps.
  final bool converged;

  final Vector<double> Function(double t)? _denseEvaluator;

  /// The final state vector of the simulation.
  Vector<double> get last => y.last;

  /// Number of recorded steps.
  int get stepCount => t.length;

  /// Whether continuous dense interpolation via [at] is available.
  bool get hasDenseOutput => _denseEvaluator != null;

  /// Evaluates the continuous dense solution at time [t].
  ///
  /// Requires solving with `denseOutput: true`; throws [StateError] otherwise.
  /// Throws [ArgumentError] if [t] is non-finite and [RangeError] if [t] lies
  /// outside the integrated time interval.
  Vector<double> at(double t) {
    final evaluator = _denseEvaluator;
    if (evaluator == null) {
      throw StateError(
        'Dense output is not available; pass denseOutput: true to solveOde.',
      );
    }
    return evaluator(t);
  }
}
