import 'package:data/symbolic.dart';

/// All 11 per-variable symbolic domain and property assumptions supported by
/// [Assumptions].
enum VariableAssumption {
  unknown('unknown'),
  complex('complex'),
  real('real'),
  positive('positive'),
  nonNegative('nonNegative'),
  negative('negative'),
  nonPositive('nonPositive'),
  nonZero('nonZero'),
  integer('integer'),
  even('even'),
  odd('odd');

  new(this.key);

  /// JSON serialization key for this assumption.
  final String key;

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

  /// Applies this assumption for [variable] onto [base].
  Assumptions applyTo(Assumptions base, String variable) => switch (this) {
    VariableAssumption.unknown => base.withDomain(
      variable,
      VariableDomain.unknown,
    ),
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
