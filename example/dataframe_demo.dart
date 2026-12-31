import 'dart:io';

import 'package:data/dataframe.dart';

void main() {
  stdout.writeln('=== Package:Data Columnar DataFrame & Arrow Demo ===\n');

  // 1. Load CSV datasets into columnar DataFrames
  final iris = DataFrame.fromCsv(
    File('example/data/iris.csv').readAsStringSync(),
  );
  final tips = DataFrame.fromCsv(
    File('example/data/tips.csv').readAsStringSync(),
  );
  stdout.writeln(
    '1. Loaded iris (${iris.rowCount}x${iris.columnCount}) and tips (${tips.rowCount}x${tips.columnCount})',
  );

  // 2. Vectorized Series arithmetic and boolean filtering
  final bill = tips.typedColumn<num>('total_bill');
  final tip = tips.typedColumn<num>('tip');
  final tipPct = (tip / bill * 100.0).rename('tip_pct');
  final enrichedTips = tips.withColumns([tipPct]);
  final generous = enrichedTips.filter(tipPct > 20.0);
  stdout.writeln(
    '2. Bills with >20% tip: ${generous.rowCount}/${tips.rowCount} '
    '(mean tip=${tip.mean?.toStringAsFixed(2)})',
  );

  // 3. GroupBy aggregations across categories
  final irisSummary = iris.groupBy(['species']).aggregate({
    'sepal_length': [Aggregation.mean, Aggregation.standardDeviation],
    'petal_length': [Aggregation.mean, Aggregation.max],
  });
  stdout.writeln('\n3. Iris species summary:\n$irisSummary');

  // 4. Relational hash join between grouped summaries and lookup metadata
  final metadata = DataFrame.fromColumns({
    'species': ['setosa', 'versicolor', 'virginica'],
    'native_region': [
      'Arctic / North America',
      'Eastern North America',
      'Eastern US',
    ],
  });
  final joined = irisSummary.join(metadata, on: ['species']);
  stdout.writeln('\n4. Joined species summary with metadata:\n$joined');

  // 5. Apache Arrow IPC stream round-trip with pure-Dart Zstandard compression
  final ipcBytes = joined.toArrowIpc(
    format: ArrowFormat.stream,
    compression: ArrowCompression.zstd,
  );
  final restored = DataFrame.fromArrowIpc(ipcBytes);
  stdout.writeln(
    '\n5. Arrow IPC Zstd round-trip: ${ipcBytes.length} bytes -> '
    '${restored.rowCount}x${restored.columnCount} table (equal=${joined == restored})',
  );

  // 6. Pure-Dart Apache Parquet round-trip with Zstd page compression
  final parquetBytes = joined.toParquet(compression: ParquetCompression.zstd);
  final fromParquet = DataFrame.fromParquet(parquetBytes);
  stdout.writeln(
    '6. Parquet Zstd round-trip: ${parquetBytes.length} bytes -> '
    '${fromParquet.rowCount}x${fromParquet.columnCount} table',
  );

  // 7. Time-series as-of join and nested StructSeries
  final trades = DataFrame.fromColumns({
    'ts': [10, 25, 40],
    'qty': [100, 250, 75],
  });
  final quotes = DataFrame.fromColumns({
    'ts': [9, 20, 35],
    'price': [101.2, 101.5, 101.9],
  });
  final matched = trades.asofJoin(quotes, on: 'ts');
  final structured = StructSeries.fromDataFrame('trade_quote', matched);
  stdout.writeln('7. As-of join + StructSeries[0]: ${structured[0]}');
}
