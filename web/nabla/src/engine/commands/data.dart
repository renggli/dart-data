import 'package:data/dataframe.dart';
import 'package:data/symbolic.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

/// Tabular DataFrame ingestion, inspection, sorting, and grouping commands.
final List<Command> dataCommands = [
  Command(
    name: 'fromCsv',
    category: CommandCategory.data,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('text', type: ParamType.string)],
      named: [
        ParamSpec.named('separator', type: ParamType.string, defaultValue: ','),
      ],
    ),
    doc: 'Parses CSV/TSV text into a DataFrame table.',
    examples: ["fromCsv('name,age\\nAlice,30\\nBob,25')"],
    run: (args, _) => TableValue(
      DataFrame.fromCsv(
        args.string('text'),
        separator: args.string('separator'),
      ),
    ),
  ),
  Command(
    name: 'table',
    category: CommandCategory.data,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('headers', type: ParamType.any),
        ParamSpec.positional('rows', type: ParamType.any),
      ],
    ),
    doc: 'Constructs a DataFrame table from column headers and row arrays.',
    examples: ["table(['x', 'y'], [[1, 2], [3, 4]])"],
    run: (args, _) {
      final rawHeaders = args.raw('headers');
      final headers = switch (rawHeaders) {
        ListValue(:final elements) => [
          for (final e in elements)
            if (e case StringValue(:final value))
              value
            else
              e.toCanonicalText(),
        ],
        VectorValue(:final vector) => [
          for (var i = 0; i < vector.length; i++)
            vector.getUnchecked(i).toString(),
        ],
        _ => throw const ArgumentBindingException(
          'table() headers must be a list of column names',
        ),
      };
      if (headers.isEmpty) {
        throw const ArgumentBindingException(
          'table() requires at least one column header',
        );
      }

      final rawRows = args.raw('rows');
      final columns = <String, List<Object?>>{
        for (final h in headers) h: <Object?>[],
      };

      void pushRow(List<Object?> rowValues) {
        if (rowValues.length != headers.length) {
          throw ArgumentBindingException(
            'Row has ${rowValues.length} values, expected ${headers.length}',
          );
        }
        for (var c = 0; c < headers.length; c++) {
          columns[headers[c]]!.add(rowValues[c]);
        }
      }

      switch (rawRows) {
        case MatrixValue(:final matrix):
          for (var r = 0; r < matrix.rowCount; r++) {
            pushRow([
              for (var c = 0; c < matrix.columnCount; c++)
                _exprToCellValue(matrix.getUnchecked(r, c)),
            ]);
          }
        case ListValue(:final elements):
          for (final row in elements) {
            switch (row) {
              case ListValue(elements: final cells):
                pushRow([for (final cell in cells) _calcToCellValue(cell)]);
              case VectorValue(:final vector):
                pushRow([
                  for (var c = 0; c < vector.length; c++)
                    _exprToCellValue(vector.getUnchecked(c)),
                ]);
              default:
                throw const ArgumentBindingException(
                  'table() rows must be a list of row lists or a matrix',
                );
            }
          }
        default:
          throw const ArgumentBindingException(
            'table() rows must be a list of rows or a matrix',
          );
      }

      return TableValue(DataFrame.fromColumns(columns));
    },
  ),
  Command(
    name: 'describe',
    category: CommandCategory.data,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('table', type: ParamType.any)],
    ),
    doc: 'Computes summary statistics for numeric columns of a table.',
    examples: ["describe(table(['x', 'y'], [[1, 2], [3, 6], [5, 10]]))"],
    run: (args, _) => TableValue(_requireTable(args.raw('table')).describe()),
  ),
  Command(
    name: 'head',
    category: CommandCategory.data,
    signature: _tableSliceSignature,
    doc: 'Returns the first rows of a table.',
    examples: ["head(table(['x'], [[1], [2], [3], [4]]), 2)"],
    run: (args, _) => TableValue(
      _requireTable(args.raw('table')).head(count: args.integer('count')),
    ),
  ),
  Command(
    name: 'tail',
    category: CommandCategory.data,
    signature: _tableSliceSignature,
    doc: 'Returns the last rows of a table.',
    examples: ["tail(table(['x'], [[1], [2], [3], [4]]), 2)"],
    run: (args, _) => TableValue(
      _requireTable(args.raw('table')).tail(count: args.integer('count')),
    ),
  ),
  Command(
    name: 'sortBy',
    category: CommandCategory.data,
    signature: const FunctionSignature(
      positional: _tableColumnPositional,
      named: [
        ParamSpec.named(
          'descending',
          type: ParamType.boolean,
          defaultValue: false,
        ),
      ],
    ),
    doc: 'Sorts a table by a column name.',
    examples: [
      "sortBy(fromCsv('name,age\\nAlice,30\\nBob,25'), 'age', descending: true)",
    ],
    run: (args, _) => TableValue(
      _requireTable(args.raw('table')).sortBy(
        [args.string('column')],
        ascending: [!args.boolean('descending')],
      ),
    ),
  ),
  Command(
    name: 'groupBy',
    category: CommandCategory.data,
    signature: const FunctionSignature(
      positional: _tableColumnPositional,
      named: [
        ParamSpec.named(
          'aggregation',
          type: ParamType.string,
          defaultValue: 'mean',
          enumValues: ['mean', 'sum', 'count', 'min', 'max', 'median'],
        ),
      ],
    ),
    doc: 'Groups rows by a column and aggregates remaining columns.',
    examples: [
      "groupBy(fromCsv('dept,sal\\nEng,100\\nEng,120\\nSales,80'), 'dept', aggregation: 'mean')",
    ],
    run: (args, _) {
      final grouped = _requireTable(args.raw('table'))
          .groupBy([args.string('column')]);
      final result = switch (args.string('aggregation')) {
        'sum' => grouped.sum(),
        'count' => grouped.count(),
        'min' => grouped.min(),
        'max' => grouped.max(),
        'median' => grouped.median(),
        _ => grouped.mean(),
      };
      return TableValue(result);
    },
  ),
];

DataFrame _requireTable(Object? raw) {
  if (raw is TableValue) return raw.dataFrame;
  throw ArgumentBindingException(
    "Expected a table (DataFrame), got '${raw is NablaValue ? raw.kind : raw.runtimeType}'",
  );
}

Object? _exprToCellValue(Expr expr) => switch (expr) {
  IntegerNumber(asInt: final i?) => i,
  IntegerNumber(:final value) => value.toDouble(),
  FractionNumber() => exprToDouble(expr),
  RealNumber(:final value) => value,
  _ => expr.toString(),
};

Object? _calcToCellValue(NablaValue val) => switch (val) {
  ExprValue(:final expr) => _exprToCellValue(expr),
  StringValue(:final value) => value,
  BoolValue(:final value) => value,
  _ => val.toCanonicalText(),
};

const _tableSliceSignature = FunctionSignature(
  positional: [
    ParamSpec.positional('table', type: ParamType.any),
    ParamSpec.optional('count', type: ParamType.integer, defaultValue: 5),
  ],
);

const _tableColumnPositional = [
  ParamSpec.positional('table', type: ParamType.any),
  ParamSpec.positional('column', type: ParamType.string),
];
