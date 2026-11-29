import '../data_type.dart';

/// Data type descriptor for time spans ([Duration]).
final class DurationDataType extends DataType<Duration> {
  /// Creates a new [DurationDataType] instance.
  const new();

  @override
  String get name => 'duration';

  @override
  int get bits => 64;

  @override
  Duration get defaultValue => Duration.zero;

  @override
  int comparator(Duration a, Duration b) => a.compareTo(b);

  @override
  Duration cast(Object? value) {
    if (value is Duration) {
      return value;
    } else if (value is int) {
      return Duration(microseconds: value);
    } else if (value is String) {
      final parsed = int.tryParse(value);
      if (parsed != null) return Duration(microseconds: parsed);
    }
    return super.cast(value);
  }
}
