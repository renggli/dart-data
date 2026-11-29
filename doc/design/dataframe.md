# Design: DataFrame, Series & Temporal/Categorical Types

## 1. Context & Current State

The tabular data subsystem (`package:data/dataframe.dart`) implements immutable columnar tables backed by typed storage buffers and Apache Arrow-compatible null bitmasks (`ValidityMask` in `lib/src/dataframe/bitmask.dart`):

- `DataFrame` (`lib/src/dataframe/dataframe.dart`): column indexing, `select`, `drop`, `withColumn`, `rename`, `concat`, `dropNulls`, `fillNull`, `dropDuplicates`, `melt`, `pivot`, `describe`, `quantile`, `filter(List<bool>)`, `filterBy`, `slice`, `head`, `tail`, `sample`, `sortBy`, `groupBy`, `toMatrix`, `toTensor`, and CSV/TSV/JSON/Arrow IPC I/O.
- `Series<T>` (`lib/src/dataframe/series.dart`, `lib/src/dataframe/arrow_string_series.dart`): `TypedSeries<T extends num>`, `BoolSeries`, `ArrowStringSeries`, and `ObjectSeries<T>`.
- Relational engine: `GroupBy` (`lib/src/dataframe/groupby.dart`) with `Agg` reductions and `join` (`lib/src/dataframe/join.dart`) supporting hash and sort-merge joins.
- Arrow interoperability: `ArrowIpc` (`lib/src/dataframe/arrow/arrow_ipc.dart`) for uncompressed IPC streams of flat primitive/UTF-8/boolean columns, and `exportDataFrameToArrowC` / `importDataFrameFromArrowC` (`lib/src/dataframe/arrow/arrow_c_data_ffi.dart` + `arrow_c_data_stub.dart`) for FFI C Data exchange.
- Dependency invariants (`test/deps_test.dart`): `dataframe` depends only on `type`, `linear`, and `tensor`; no other subsystem may depend on `dataframe`.

## 2. Problem & Gaps

1. **Missing temporal and categorical `DataType`s**: `lib/src/type/data_type.dart` has no `DateTime`, `Duration`, `Decimal`, or dictionary/categorical type. Timestamps and categorical columns fall back to boxed `ObjectSeries<Object?>`, losing compact memory layout, Arrow mapping, and fast comparisons.
2. **Row-allocation bottleneck in filtering and expressions**: `Series<T>` defines no arithmetic (`+`, `-`, `*`, `/`), comparison (`<`, `<=`, `>`, `>=`, `equalTo`, `notEqualTo`), or boolean (`&`, `|`, `~`) operators. `DataFrame.filter` takes `List<bool>`, forcing callers toward `df.filterBy((row) => ...)` which allocates a `Map<String, Object?>` per row via `getRow`.
3. **Missing tabular primitives**: No `rolling` or `expanding` window aggregations, `shift`/`diff`, cumulative scans (`cumsum`, `cumprod`), `rank`, `explode`, or multi-column `withColumns`.
4. **Incomplete Arrow IPC & C Data coverage**:
   - `ArrowIpc` only writes/reads IPC **streams** (not the `.arrow`/`.feather` File Format with `ARROW1` magic and footer), rejects compressed `RecordBatch`es (LZ4/ZSTD), and throws `UnsupportedError` on dictionary-encoded, nested (`List`, `Struct`), `Date`, `Timestamp`, `Duration`, `Decimal`, and `float16` fields.
   - `ArrowIpc.encodeForTesting` is annotated `@visibleForTesting` in `lib/src/dataframe/arrow/arrow_ipc.dart` and leaks through `lib/dataframe.dart`.
   - `README.md` currently claims Arrow IPC file format support despite stream-only implementation, and `lib/dataframe.dart` omits Arrow IPC/C Data documentation.

## 3. Proposed API & Architecture

### 3.1 Temporal & Categorical Types (`type` + `dataframe`)

Add `DateTimeDataType` (`DataType.dateTime`, stored as `Int64List` microseconds since UTC epoch in `TypedSeries` or a dedicated `DateTimeSeries`) and `DurationDataType` (`DataType.duration`, stored as `Int64List` microseconds) in `lib/src/type/`, plus `CategoricalSeries` backed by `Uint32List` / `Int32List` dictionary indices + `ValidityMask`:

```dart
final dates = Series<DateTime>.fromList('timestamp', [...], type: DataType.dateTime);
final category = CategoricalSeries.fromList('dept', ['Eng', 'Sales', 'Eng']);
```

### 3.2 Vectorized `Series` Expressions & Extensions

Provide unboxed vectorized operations on `Series` without introducing deferred/lazy expression graphs (preserving eager semantics per `AGENTS.md`):

```dart
extension NumericSeriesExtension<T extends num> on Series<T> {
  Series<double> operator +(Object other); // scalar num or Series<num>
  Series<double> operator -(Object other);
  Series<double> operator *(Object other);
  Series<double> operator /(Object other);
  BoolSeries operator <(Object other);
  BoolSeries operator <=(Object other);
  BoolSeries operator >(Object other);
  BoolSeries operator >=(Object other);
  BoolSeries equalTo(Object? other);
  BoolSeries notEqualTo(Object? other);
  Series<T> shift(int periods, {T? fillValue});
  Series<double> diff([int periods = 1]);
  Series<T> cumsum();
  RollingSeries<T> rolling(int window, {int minPeriods = 1});
}

extension BoolSeriesExtension on BoolSeries {
  BoolSeries operator &(BoolSeries other);
  BoolSeries operator |(BoolSeries other);
  BoolSeries operator ~();
}

extension StringSeriesExtension on ArrowStringSeries {
  ArrowStringSeries toLowerCase();
  ArrowStringSeries toUpperCase();
  ArrowStringSeries trim();
  BoolSeries contains(Pattern pattern);
  BoolSeries startsWith(String prefix);
}

extension DateTimeSeriesExtension on Series<DateTime> {
  Series<int> get year;
  Series<int> get month;
  Series<int> get day;
  Series<int> get weekday;
}
```

Update `DataFrame.filter(BoolSeries condition)` as the canonical zero-map-allocation filter (accepting `BoolSeries` directly, or migrating `List<bool>` callers via `BoolSeries.fromList` / `filterRows`), and add `DataFrame.withColumns(Iterable<Series<Object?>>)` and `DataFrame.explode(String column)`.

### 3.3 Arrow IPC File Format, Compression & Type Mapping

- Extend `ArrowIpc` with `ArrowFormat` (`ArrowFormat.stream` vs `ArrowFormat.file` writing/verifying the `ARROW1` magic header and FlatBuffer `Footer`).
- Support `Date32`/`Date64`, `Timestamp` (UTC), `Duration`, `Dictionary`, and `List` columns across both `ArrowIpc` and `arrow_c_data_ffi.dart`.
- Add pluggable or pure-Dart LZ4 frame/block codec support for `CompressionType.LZ4_FRAME` (`recordBatchCompression`).
- Remove `@visibleForTesting` `ArrowIpc.encodeForTesting` from the public `lib/dataframe.dart` surface (move test helper into `test/dataframe/arrow/`).

## 4. Implementation Plan / Phases

- **Phase 1 (1.0 Must-Have — Hygiene & Core Filtering)**:
  1. Remove `ArrowIpc.encodeForTesting` from public `lib/dataframe.dart` export; align `README.md` and `lib/dataframe.dart` documentation with actual IPC capabilities.
  2. Add `BoolSeries` logical operators (`&`, `|`, `~`), numeric `Series` comparison/arithmetic operators, and `DataFrame.filter(BoolSeries)` so users never need `filterBy` row maps for column predicates.
  3. Add `DataFrame.withColumns` and `Series.shift` / `Series.diff` / `Series.cumsum`.
- **Phase 2 (Temporal, Categorical & Windowing)**:
  1. Add `DataType.dateTime`, `DataType.duration`, `CategoricalSeries`, and `.dt` / `.str` accessors.
  2. Implement `RollingSeries` (`mean`, `sum`, `min`, `max`, `std`, `variance`) and `DataFrame.explode`.
- **Phase 3 (Full Arrow Ecosystem Parity)**:
  1. Add Arrow File Format (`ARROW1` header/footer) and `Date`/`Timestamp`/`Dictionary`/`List` support in `ArrowIpc` and `arrow_c_data_ffi.dart`.
  2. Support LZ4 `RecordBatch` decompression/compression.

## 5. Verification & Benchmarks

- Unit tests mirroring `lib/src/dataframe/` under `test/dataframe/` on both VM and Chrome (`BoolSeries` null propagation follows Kleene 3-valued logic or explicit mask rules, verified in `series_test.dart`).
- Round-trip Arrow IPC and Arrow C Data tests against external Arrow payloads (`int8..64`, `uint8..64`, `float32/64`, `utf8`, `bool`, `date`, `timestamp`, `dictionary`).
- Benchmark `DataFrame.filter` (vectorized `BoolSeries` vs `filterBy`) and `RollingSeries.mean` over 1M rows in `bin/benchmark_runner.dart`.

## 6. Open Decisions / Risks

- **Null semantics in `Series` comparisons**: Decide whether `Series<double> < 5.0` propagates `null` into the resulting `BoolSeries.mask` (SQL/Arrow 3-valued logic) and treats `null` as `false` inside `DataFrame.filter(BoolSeries)`, matching Polars/Pandas.
- **Arrow compression dependencies**: `pubspec.yaml` avoids external dependencies; pure-Dart LZ4 decompression (~150 LOC) is straightforward, whereas ZSTD would require either substantial pure-Dart code or an optional FFI codec.
