import '../linear/vector.dart';

/// Validates common numeric optimizer and nonlinear solver parameters.
///
/// Throws an [ArgumentError] if [initialPoint] is empty, if [tolerance] or
/// [step] is non-positive or non-finite, if [maxIterations] or [memorySize] is
/// non-positive, or if a non-empty [boundsLength] does not match
/// [initialPoint]'s length.
void validateSolverParams({
  Vector<double>? initialPoint,
  double? tolerance,
  int? maxIterations,
  double? step,
  int? memorySize,
  int? boundsLength,
}) {
  if (initialPoint != null && initialPoint.length == 0) {
    throw ArgumentError('Initial point cannot be empty.');
  }
  if (tolerance != null && (tolerance <= 0.0 || !tolerance.isFinite)) {
    throw ArgumentError.value(
      tolerance,
      'tolerance',
      'Tolerance must be positive and finite.',
    );
  }
  if (maxIterations != null && maxIterations <= 0) {
    throw ArgumentError.value(
      maxIterations,
      'maxIterations',
      'Max iterations must be positive.',
    );
  }
  if (step != null && (step <= 0.0 || !step.isFinite)) {
    throw ArgumentError.value(
      step,
      'step',
      'Step must be positive and finite.',
    );
  }
  if (memorySize != null && memorySize <= 0) {
    throw ArgumentError.value(
      memorySize,
      'memorySize',
      'Memory size must be positive.',
    );
  }
  if (initialPoint != null &&
      boundsLength != null &&
      boundsLength > 0 &&
      boundsLength != initialPoint.length) {
    throw ArgumentError(
      'Bounds length ($boundsLength) must match initial point dimension (${initialPoint.length}).',
    );
  }
}
