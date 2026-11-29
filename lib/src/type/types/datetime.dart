import '../data_type.dart';
import '../models/equality.dart';

/// Data type descriptor for UTC timestamps ([DateTime]).
final class DateTimeDataType extends DataType<DateTime> {
  /// Creates a new [DateTimeDataType] instance.
  const new();

  @override
  String get name => 'dateTime';

  @override
  int get bits => 64;

  @override
  DateTime get defaultValue =>
      DateTime.fromMicrosecondsSinceEpoch(0, isUtc: true);

  @override
  Equality<DateTime> get equality => const DateTimeEquality();

  @override
  int comparator(DateTime a, DateTime b) =>
      a.microsecondsSinceEpoch.compareTo(b.microsecondsSinceEpoch);

  @override
  DateTime cast(Object? value) {
    if (value is DateTime) {
      return value.toUtc();
    } else if (value is int) {
      return DateTime.fromMicrosecondsSinceEpoch(value, isUtc: true);
    } else if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed.toUtc();
    }
    return super.cast(value);
  }
}

/// Equality relation for [DateTime] comparing epoch microseconds with
/// microsecond-tolerance proximity checking.
final class DateTimeEquality extends NaturalEquality<DateTime> {
  /// Creates a new [DateTimeEquality] instance.
  const new();

  @override
  bool isEqual(DateTime a, DateTime b) =>
      a.microsecondsSinceEpoch == b.microsecondsSinceEpoch;

  @override
  bool isClose(DateTime a, DateTime b, double epsilon) =>
      !epsilon.isNaN &&
      epsilon >= 0 &&
      (a.microsecondsSinceEpoch - b.microsecondsSinceEpoch).abs() <= epsilon;

  @override
  int hash(DateTime a) => a.microsecondsSinceEpoch.hashCode;
}
