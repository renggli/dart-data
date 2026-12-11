import '../../linear/vector.dart';

/// Root-finding event specification for ODE integration via `solveOde`.
///
/// Tracks zero crossings `condition(t, y) == 0` along the solution trajectory,
/// optionally terminating integration at the first matching root when
/// [terminal] is `true`.
final class OdeEvent {
  /// Constructs an [OdeEvent] tracking zero crossings of [condition].
  ///
  /// When [direction] is `0` (default), triggers on crossings in either
  /// direction; positive [direction] triggers only on increasing crossings
  /// (`negative -> non-negative`); negative [direction] triggers only on
  /// decreasing crossings (`positive -> non-positive`).
  const new({
    required this.condition,
    this.terminal = false,
    this.direction = 0,
  });

  /// Event scalar function `g(t, y)` whose roots are located.
  final double Function(double t, Vector<double> y) condition;

  /// Whether integration halts immediately when this event occurs.
  final bool terminal;

  /// Crossing direction filter (`0` = any, `> 0` = rising, `< 0` = falling).
  final int direction;
}

/// Recorded occurrence of an [OdeEvent] located along an ODE trajectory.
final class OdeEventOccurrence {
  /// Constructs an [OdeEventOccurrence] at time [t], state [y], and matching
  /// [eventIndex] into the `events` list passed to `solveOde`.
  const new({required this.t, required this.y, required this.eventIndex});

  /// The interpolated time `t` where `condition(t, y) == 0`.
  final double t;

  /// The interpolated state vector `y(t)` at the event time.
  final Vector<double> y;

  /// Zero-based index of the triggered [OdeEvent].
  final int eventIndex;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OdeEventOccurrence &&
          other.t == t &&
          other.y == y &&
          other.eventIndex == eventIndex;

  @override
  int get hashCode => Object.hash(t, y, eventIndex);

  @override
  String toString() =>
      'OdeEventOccurrence(eventIndex: $eventIndex, t: $t, y: $y)';
}
