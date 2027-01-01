import 'package:data/symbolic.dart';

/// All 11 per-variable symbolic domain and property assumptions supported by
/// [Assumptions].
enum VariableAssumption {
  unknown('unknown', 'Unknown'),
  complex('complex', 'ℂ (Complex)'),
  real('real', 'ℝ (Real)'),
  positive('positive', 'ℝ⁺ (Positive)'),
  nonNegative('nonNegative', 'ℝ≥0 (Non-negative)'),
  negative('negative', 'ℝ⁻ (Negative)'),
  nonPositive('nonPositive', 'ℝ≤0 (Non-positive)'),
  nonZero('nonZero', '≠ 0 (Non-zero)'),
  integer('integer', 'ℤ (Integer)'),
  even('even', '2ℤ (Even)'),
  odd('odd', '2ℤ+1 (Odd)');

  new(this.key, this.label);

  /// URL/DOM/JSON serialization key for this assumption.
  final String key;

  /// Human-readable display label for UI dropdown menus.
  final String label;

  /// Canonical list of all 11 assumption keys for help and validation.
  static const List<String> allNames = [
    'unknown',
    'complex',
    'real',
    'positive',
    'nonNegative',
    'negative',
    'nonPositive',
    'nonZero',
    'integer',
    'even',
    'odd',
  ];

  /// Parses [value] case-insensitively (ignoring `-`, `_`, and whitespace),
  /// returning `null` if [value] is not a recognized assumption name.
  static VariableAssumption? tryParse(String value) =>
      switch (value.trim().toLowerCase().replaceAll(_separatorPattern, '')) {
        'unknown' => VariableAssumption.unknown,
        'complex' => VariableAssumption.complex,
        'real' => VariableAssumption.real,
        'positive' => VariableAssumption.positive,
        'nonnegative' => VariableAssumption.nonNegative,
        'negative' => VariableAssumption.negative,
        'nonpositive' => VariableAssumption.nonPositive,
        'nonzero' => VariableAssumption.nonZero,
        'integer' => VariableAssumption.integer,
        'even' => VariableAssumption.even,
        'odd' => VariableAssumption.odd,
        _ => null,
      };

  /// Parses a serialized [value], defaulting to [VariableAssumption.unknown].
  static VariableAssumption parse(String value) =>
      tryParse(value) ?? VariableAssumption.unknown;

  /// Applies this assumption for [variable] onto [base].
  ///
  /// When [resetUnknown] is `true`, [VariableAssumption.unknown] explicitly
  /// resets [variable]'s domain to [VariableDomain.unknown]; otherwise [base]
  /// is returned unchanged.
  Assumptions applyTo(
    Assumptions base,
    String variable, {
    bool resetUnknown = false,
  }) => switch (this) {
    VariableAssumption.unknown =>
      resetUnknown ? base.withDomain(variable, VariableDomain.unknown) : base,
    VariableAssumption.complex => base.withComplex(variable),
    VariableAssumption.real => base.withReal(variable),
    VariableAssumption.positive => base.withPositive(variable),
    VariableAssumption.nonNegative => base.withNonNegative(variable),
    VariableAssumption.negative => base.withNegative(variable),
    VariableAssumption.nonPositive => base.withNonPositive(variable),
    VariableAssumption.nonZero => base.withNonZero(variable),
    VariableAssumption.integer => base.withInteger(variable),
    VariableAssumption.even => base.withEven(variable),
    VariableAssumption.odd => base.withOdd(variable),
  };

  static final RegExp _separatorPattern = RegExp(r'[-_\s]');
}
