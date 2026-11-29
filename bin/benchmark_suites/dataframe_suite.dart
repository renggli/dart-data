/// Performance benchmarks for the DataFrame and Arrow IPC subsystem.
///
/// Measures throughput of vectorized [BoolSeries] filtering versus legacy
/// row-map predicates, sliding [RollingSeries.mean] windowing, and Arrow IPC
/// serialization.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:data/dataframe.dart';

import 'benchmark_suite.dart';

/// DataFrame and Arrow IPC benchmark suite.
final BenchmarkSuite dataframeSuite = BenchmarkSuite(
  name: 'dataframe',
  title: 'DataFrame & Arrow Performance Benchmark',
  description:
      'Evaluates vectorized BoolSeries filtering vs row-map filterBy, '
      'rolling window mean, and Arrow IPC serialization.',
  buildSpecs: _buildSpecs,
);

List<BenchmarkSpec> _buildSpecs() {
  final rng = math.Random(42);
  const filterRows = 100000;
  final filterDf = DataFrame([
    Series<int>.fromList('id', [for (var i = 0; i < filterRows; i++) i]),
    Series<double>.fromList('value', [
      for (var i = 0; i < filterRows; i++) rng.nextDouble() * 100.0,
    ]),
    ArrowStringSeries.fromList('dept', [
      for (var i = 0; i < filterRows; i++)
        if (i.isEven) 'Engineering' else 'Research',
    ]),
  ]);

  const rollingRows = 1000000;
  final rollingSeries = Series<double>.fromList('x', [
    for (var i = 0; i < rollingRows; i++) (i % 1000).toDouble(),
  ]);

  const ipcRows = 50000;
  final ipcDf = DataFrame([
    Series<int>.fromList('id', [for (var i = 0; i < ipcRows; i++) i]),
    Series<double>.fromList('score', [
      for (var i = 0; i < ipcRows; i++) (i % 50) * 0.5,
    ]),
    CategoricalSeries.fromList('dept', [
      for (var i = 0; i < ipcRows; i++) 'dept_${i % 4}',
    ]),
  ]);
  final compressedFileBytes = ipcDf.toArrowIpc(
    format: ArrowFormat.file,
    compression: ArrowCompression.lz4Frame,
  );

  return [
    BenchmarkSpec(
      name: 'DataFrame.filter (BoolSeries, 100k)',
      category: 'Filtering',
      runs: 10,
      action: () => filterDf.filter((filterDf['value'] as Series<num>) > 50.0),
    ),
    BenchmarkSpec(
      name: 'DataFrame.filterBy (row map, 100k)',
      category: 'Filtering',
      runs: 10,
      action: () => filterDf.filterBy((row) => (row['value'] as double) > 50.0),
    ),
    BenchmarkSpec(
      name: 'RollingSeries.mean (w=20, 1M)',
      category: 'Windowing',
      runs: 10,
      action: () => rollingSeries.rolling(20).mean(),
    ),
    BenchmarkSpec(
      name: 'ArrowIpc.encode (file + LZ4, 50k)',
      category: 'Arrow IPC',
      runs: 10,
      action: () => ipcDf.toArrowIpc(
        format: ArrowFormat.file,
        compression: ArrowCompression.lz4Frame,
      ),
    ),
    BenchmarkSpec(
      name: 'ArrowIpc.decode (file + LZ4, 50k)',
      category: 'Arrow IPC',
      runs: 10,
      action: () => ArrowIpc.decode(Uint8List.sublistView(compressedFileBytes)),
    ),
  ];
}
