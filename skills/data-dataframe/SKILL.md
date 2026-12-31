---
name: data-dataframe
description: Apache Arrow-aligned columnar DataFrame, typed Series, Kleene boolean filtering, rolling/expanding windows, relational joins, GroupBy, CSV/JSON streaming, and Arrow IPC / C Data interoperability.
---

# Columnar DataFrames & Apache Arrow (`package:data/dataframe.dart`)

Import `package:data/dataframe.dart` for typed columnar tabular workflows.

## Construction & Series Hierarchy

- **Tabular Constructors**: `DataFrame(columns)`, `DataFrame.fromColumns(map)`, `DataFrame.fromRecords(rows)`, `DataFrame.fromCsv(csv)`, `DataFrame.fromTsv(tsv)`, `DataFrame.fromJson(json)`, `DataFrame.fromArrowIpc(bytes)`, and `DataFrame.fromParquet(bytes)`.
- **Typed Columns**: `TypedSeries<T>` (primitive numeric `TypedData` + `ValidityMask`), `StringSeries` (UTF-8 byte/offset buffers), `BoolSeries`, `DateTimeSeries` / `DurationSeries` (64-bit microsecond storage + UTC accessors), `CategoricalSeries` (dictionary-encoded `Uint32List` codes), `StructSeries` (nested composite fields + `unnest()`), and `ObjectSeries`.
- **Column Access**: Use `df.typedColumn<double>('col')` or `df.typedColumn<num>('col')` to retain compile-time typing; query shape with `df.rowCount` and `df.columnCount`.

## Vectorized Operations, Grouping & Joins

- **Vectorized Series Ops**: Arithmetic (`+`, `-`, `*`, `/`) and comparisons (`<`, `<=`, `>`, `>=`, `equalTo`, `notEqualTo`) on `NumericSeriesExtension`; Kleene 3-valued logic (`&`, `|`, `~`) on `BoolSeriesExtension`; string transforms (`toLowerCase`, `toUpperCase`, `trim`, `contains`, `startsWith`, `endsWith`) on `StringSeriesExtension`.
- **Filtering & Windows**: `df.filter(boolSeries)` (null treats as `false`), `df.withColumns([...])`, `df.select([...])`, `df.explode('list_col')`, `.rolling(window).mean()`, and `.expanding().sum()`.
- **Grouping & Joining**:
  - `df.groupBy(['key']).aggregate({'val': [Aggregation.mean, Aggregation.standardDeviation, Aggregation.median, Aggregation.count]})`.
  - `left.join(right, on: ['id'], type: JoinType.left, method: JoinMethod.hash)` (or `JoinMethod.sortMerge` for pre-sorted columns; null/`NaN` keys never match), ordered nearest-key `left.asofJoin(right, on: 'time', by: [...], direction: AsofDirection.backward)`, and `df.pivot(...)` / `df.melt(...)`.

## Arrow IPC, Parquet & C Data Interface

- **IPC & Parquet Serialization**: `df.toArrowIpc(format: ArrowFormat.stream, compression: ArrowCompression.zstd)` (`none`, `lz4Frame`, `zstd`) / `DataFrame.fromArrowIpc(bytes)` and pure-Dart `df.toParquet(compression: ParquetCompression.zstd)` / `DataFrame.fromParquet(bytes)` work identically across VM and Web.
- **Zero-Copy C Data (`dart:ffi`)**: Named parameters `df.exportTo(outSchema: ..., outArray: ...)` / `DataFrame.importFrom(schema: ..., array: ...)` and `series.exportTo(outSchema: ..., outArray: ...)` / `Series.importFrom(schema: ..., array: ...)`.

```dart
import 'package:data/dataframe.dart';

void main() {
  final df = DataFrame.fromColumns({
    'group': ['A', 'A', 'B'],
    'value': [10.0, 20.0, 30.0],
  });
  final values = df.typedColumn<num>('value');
  final high = df.filter(values > 15.0);
  final summary = df.groupBy(['group']).aggregate({'value': [Aggregation.mean]});
  final roundTrip = DataFrame.fromArrowIpc(summary.toArrowIpc());
  assert(high.rowCount == 2 && roundTrip == summary);
}
```
