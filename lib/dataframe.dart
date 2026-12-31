/// Columnar DataFrame and Series tabular data engine with Apache
/// Arrow-compatible memory layouts.
///
/// A [DataFrame] represents a two-dimensional table of data organized into
/// named columns, similar to a spreadsheet or SQL table. Each column is
/// represented as a [Series], backed by contiguous typed memory buffers and a
/// separate [ValidityMask] bitmask for tracking null or missing values without
/// boxing primitive types.
///
/// ## Key Capabilities
///
/// - **Columnar Series Hierarchy**: Specialized unboxed typed series
///   ([TypedSeries]), Arrow UTF-8 strings ([StringSeries]), packed booleans
///   ([BoolSeries]), temporal series ([TemporalSeries], [DateTimeSeries],
///   [DurationSeries]), dictionary-encoded categoricals ([CategoricalSeries]),
///   composite nested records ([StructSeries]), and general objects
///   ([ObjectSeries]).
/// - **Vectorized Operations, Filtering & Windowing**: Eager arithmetic,
///   comparisons, shifts, ranks, Kleene 3-valued boolean logic, zero-allocation
///   [DataFrame.filter], multi-column [DataFrame.withColumns],
///   [DataFrame.explode], and [RollingSeries]/[ExpandingSeries] aggregations.
/// - **Relational Joins**: Inner, left, right, and full outer joins
///   ([JoinType]) using hash or sort-merge execution ([JoinMethod]), plus
///   ordered nearest-key `asofJoin` ([AsofDirection]), powered by collision-free
///   composite keys.
/// - **Group-by & Aggregations**: Grouping rows by one or more keys and
///   aggregating with numerically stable Welford variance ([Aggregation.variance]), median
///   ([Aggregation.median]), mean ([Aggregation.mean]), sum ([Aggregation.sum]), min ([Aggregation.min]), and
///   max ([Aggregation.max]).
/// - **Data Ingestion & Export**: Robust RFC 4180 CSV/TSV parsing
///   ([DataFrame.fromCsv], [DataFrame.fromTsv]), CSV formatting
///   ([DataFrame.toCsv]), direct record construction ([DataFrame.fromRecords]),
///   JSON serialization ([DataFrame.fromJson], [DataFrame.toJson]) supporting
///   [JsonOrient.records], [JsonOrient.split], [JsonOrient.columns], and
///   [JsonOrient.array] orientations, Apache Arrow IPC stream and file format
///   serialization with optional LZ4 Frame or Zstandard compression ([ArrowIpc],
///   [ArrowFormat], [ArrowCompression], [DataFrame.toArrowIpc],
///   [DataFrame.fromArrowIpc]), Apache Parquet I/O ([ParquetCodec],
///   [ParquetCompression], [DataFrame.toParquet], [DataFrame.fromParquet]),
///   and zero-copy Apache Arrow C Data interoperability
///   ([DataFrame.exportTo], [DataFrame.importFrom], [Series.exportTo],
///   [Series.importFrom]).
///
/// ## Example
///
/// ```dart
/// import 'package:data/dataframe.dart';
///
/// void main() {
///   final df = DataFrame.fromColumns({
///     'department': ['Engineering', 'Engineering', 'Sales', 'Sales'],
///     'salary': [120000.0, 135000.0, 95000.0, 105000.0],
///   });
///
///   // Group by department and compute average salary
///   final summary = df.groupBy(['department']).aggregate({
///     'salary': [Aggregation.mean, Aggregation.count],
///   });
///   print(summary);
/// }
/// ```
///
/// @docImport 'src/dataframe/arrow/arrow_ipc.dart';
/// @docImport 'src/dataframe/bitmask.dart';
/// @docImport 'src/dataframe/categorical_series.dart';
/// @docImport 'src/dataframe/dataframe.dart';
/// @docImport 'src/dataframe/groupby.dart';
/// @docImport 'src/dataframe/join.dart';
/// @docImport 'src/dataframe/json/json_orient.dart';
/// @docImport 'src/dataframe/parquet/parquet_codec.dart';
/// @docImport 'src/dataframe/series.dart';
/// @docImport 'src/dataframe/string_series.dart';
/// @docImport 'src/dataframe/struct_series.dart';
/// @docImport 'src/dataframe/temporal_series.dart';
/// @docImport 'src/dataframe/window.dart';
library;

export 'src/dataframe/arrow/arrow_c_data.dart'
    show
        ArrowArray,
        ArrowSchema,
        arrowFlagDictionaryOrdered,
        arrowFlagMapKeysSorted,
        arrowFlagNullable;
export 'src/dataframe/arrow/arrow_ipc.dart'
    show ArrowCompression, ArrowFormat, ArrowIpc;
export 'src/dataframe/bitmask.dart';
export 'src/dataframe/categorical_series.dart';
export 'src/dataframe/csv/csv_stream.dart';
export 'src/dataframe/dataframe.dart';
export 'src/dataframe/groupby.dart';
export 'src/dataframe/join.dart';
export 'src/dataframe/json/json_orient.dart';
export 'src/dataframe/json/json_stream.dart';
export 'src/dataframe/parquet/parquet_codec.dart'
    show ParquetCodec, ParquetCompression;
export 'src/dataframe/series.dart'
    show BoolSeries, ObjectSeries, Series, TypedSeries;
export 'src/dataframe/series_operations.dart';
export 'src/dataframe/string_series.dart';
export 'src/dataframe/struct_series.dart';
export 'src/dataframe/temporal_series.dart';
export 'src/dataframe/window.dart';
