import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:data/type.dart';

import '../../language/signature.dart';
import '../../model/value.dart';
import '../commands.dart';

/// Symbolic and numerical linear algebra commands.
final List<Command> linearCommands = [
  Command(
    name: 'determinant',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the symbolic determinant of a square matrix.',
    examples: [
      'determinant([[1, 2], [3, 4]])',
      'determinant([[a, b], [c, d]])',
    ],
    chipLabel: 'det',
    appliesTo: (v) => v is MatrixValue && v.matrix.isSquare,
    buildChipCall: (input, _) => 'determinant($input)',
    run: (args, ctx) => ExprValue(
      args.matrix('matrix').determinant(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'inverse',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the symbolic inverse of an invertible square matrix.',
    examples: ['inverse([[1, 2], [3, 4]])'],
    chipLabel: 'Inverse',
    appliesTo: (v) => v is MatrixValue && v.matrix.isSquare,
    buildChipCall: (input, _) => 'inverse($input)',
    run: (args, _) {
      final inv = args.matrix('matrix').inverse();
      if (inv == null) {
        return const ErrorValue('Matrix is singular and cannot be inverted');
      }
      return MatrixValue(inv.simplify());
    },
  ),
  Command(
    name: 'transpose',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the transpose of a matrix.',
    examples: ['transpose([[1, 2, 3], [4, 5, 6]])'],
    chipLabel: 'Transpose',
    appliesTo: (v) => v is MatrixValue,
    buildChipCall: (input, _) => 'transpose($input)',
    run: (args, _) {
      final m = args.matrix('matrix');
      return MatrixValue(
        Matrix<Expr>.generate(
          m.columnCount,
          m.rowCount,
          (r, c) => m.getUnchecked(c, r),
          type: ExprDataType.instance,
        ),
      );
    },
  ),
  Command(
    name: 'trace',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the trace (sum of diagonal entries) of a square matrix.',
    examples: ['trace([[1, 2], [3, 4]])'],
    run: (args, ctx) => ExprValue(
      args.matrix('matrix').trace.simplify(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'characteristicPolynomial',
    category: CommandCategory.linear,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('matrix', type: ParamType.matrix),
        ParamSpec.optional('variable', type: ParamType.symbol),
      ],
    ),
    doc: 'Computes the characteristic polynomial det(lambda*I - A).',
    examples: ['characteristicPolynomial([[1, 2], [3, 4]], lambda)'],
    run: (args, ctx) {
      final v = args.symbolOrNull('variable') ?? 'lambda';
      return ExprValue(
        args
            .matrix('matrix')
            .characteristicPolynomial(lambda: v, assumptions: ctx.assumptions),
      );
    },
  ),
  Command(
    name: 'rank',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the symbolic rank of a matrix.',
    examples: ['rank([[1, 2], [2, 4]])'],
    run: (args, _) => ExprValue(IntegerNumber.of(args.matrix('matrix').rank())),
  ),
  Command(
    name: 'rowEchelon',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the reduced row echelon form (RREF) of a matrix.',
    examples: ['rowEchelon([[1, 2, 3], [4, 5, 6]])'],
    chipLabel: 'Row Echelon',
    appliesTo: (v) => v is MatrixValue,
    buildChipCall: (input, _) => 'rowEchelon($input)',
    run: (args, _) =>
        MatrixValue(args.matrix('matrix').rowEchelon().simplify()),
  ),
  Command(
    name: 'nullSpace',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes a basis for the null space (kernel) of a matrix.',
    examples: ['nullSpace([[1, 2], [2, 4]])'],
    run: (args, _) {
      final basis = args.matrix('matrix').nullSpace();
      return ListValue([for (final v in basis) VectorValue(v.simplify())]);
    },
  ),
  Command(
    name: 'eigenvalues',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the symbolic eigenvalues of a square matrix.',
    examples: ['eigenvalues([[2, 1], [1, 2]])'],
    chipLabel: 'Eigenvalues',
    appliesTo: (v) => v is MatrixValue && v.matrix.isSquare,
    buildChipCall: (input, _) => 'eigenvalues($input)',
    run: (args, _) {
      final vals = args.matrix('matrix').eigenvalues();
      return ListValue([for (final e in vals) ExprValue(e)]);
    },
  ),
  Command(
    name: 'eigenvectors',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the symbolic eigenvectors of a square matrix.',
    examples: ['eigenvectors([[2, 1], [1, 2]])'],
    run: (args, _) {
      final pairs = args.matrix('matrix').eigenvectors();
      return ListValue([
        for (final pair in pairs)
          for (final vec in pair.eigenvectors) VectorValue(vec.simplify()),
      ]);
    },
  ),
  Command(
    name: 'identity',
    category: CommandCategory.linear,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('size', type: ParamType.integer)],
    ),
    doc: 'Constructs an n×n symbolic identity matrix.',
    examples: ['identity(3)'],
    run: (args, _) {
      final n = args.integer('size');
      return MatrixValue(Matrix<Expr>.identity(n, type: ExprDataType.instance));
    },
  ),
  Command(
    name: 'zeros',
    category: CommandCategory.linear,
    signature: const FunctionSignature(
      positional: [
        ParamSpec.positional('rows', type: ParamType.integer),
        ParamSpec.optional('columns', type: ParamType.integer),
      ],
    ),
    doc: 'Constructs a zero vector or zero matrix.',
    examples: ['zeros(3)', 'zeros(2, 3)'],
    run: (args, _) {
      final rows = args.integer('rows');
      final cols = args.integerOrNull('columns');
      if (cols == null) {
        return VectorValue(
          Vector<Expr>.filled(
            rows,
            IntegerNumber.zero,
            type: ExprDataType.instance,
          ),
        );
      }
      return MatrixValue(
        Matrix<Expr>.filled(
          rows,
          cols,
          IntegerNumber.zero,
          type: ExprDataType.instance,
        ),
      );
    },
  ),
  Command(
    name: 'dot',
    category: CommandCategory.linear,
    signature: _twoVectorSignature,
    doc: 'Computes the dot product of two symbolic vectors.',
    examples: ['dot([1, 2, 3], [4, 5, 6])'],
    run: (args, ctx) => ExprValue(
      args
          .vector('u')
          .dot(args.vector('v'))
          .simplify(assumptions: ctx.assumptions),
    ),
  ),
  Command(
    name: 'cross',
    category: CommandCategory.linear,
    signature: _twoVectorSignature,
    doc: 'Computes the 3D cross product of two 3-element vectors.',
    examples: ['cross([1, 0, 0], [0, 1, 0])'],
    run: (args, _) =>
        VectorValue(args.vector('u').cross(args.vector('v')).simplify()),
  ),
  Command(
    name: 'norm',
    category: CommandCategory.linear,
    signature: const FunctionSignature(
      positional: [ParamSpec.positional('vector', type: ParamType.vector)],
      named: [ParamSpec.named('p', type: ParamType.number, defaultValue: 2.0)],
    ),
    doc: 'Computes the p-norm (default Euclidean 2-norm) of a vector.',
    examples: ['norm([3, 4])', 'norm([1, -2, 3], p: 1)'],
    run: (args, ctx) {
      final v = args.vector('vector');
      final p = args.number('p');
      if (p.isNaN || p <= 0.0) {
        throw ArgumentBindingException('norm() p must be > 0 (got $p)');
      }
      if (p == double.infinity) {
        if (v.length == 0) return ExprValue(IntegerNumber.zero);
        final absVals = [
          for (var i = 0; i < v.length; i++) Fn.abs(v.getUnchecked(i)),
        ];
        return ExprValue(
          (absVals.length == 1 ? absVals.first : Fn.max(absVals)).simplify(
            assumptions: ctx.assumptions,
          ),
        );
      }
      if (p == 2.0) {
        Expr sumSq = IntegerNumber.zero;
        for (var i = 0; i < v.length; i++) {
          final e = v.getUnchecked(i);
          sumSq = sumSq + Pow.of(Fn.abs(e), IntegerNumber.two);
        }
        return ExprValue(
          Pow.of(
            sumSq,
            FractionNumber.half,
          ).simplify(assumptions: ctx.assumptions),
        );
      }
      if (p == 1.0) {
        Expr sumAbs = IntegerNumber.zero;
        for (var i = 0; i < v.length; i++) {
          sumAbs = sumAbs + Fn.abs(v.getUnchecked(i));
        }
        return ExprValue(sumAbs.simplify(assumptions: ctx.assumptions));
      }
      Expr sumP = IntegerNumber.zero;
      final pNum = RealNumber.fromDouble(p);
      for (var i = 0; i < v.length; i++) {
        sumP = sumP + Pow.of(Fn.abs(v.getUnchecked(i)), pNum);
      }
      return ExprValue(
        Pow.of(sumP, RealNumber.fromDouble(1.0 / p)).approximate(),
      );
    },
  ),
  Command(
    name: 'svd',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the numeric singular value decomposition [U, s, Vt].',
    examples: ['svd([[1, 2], [3, 4]])'],
    run: (args, _) {
      final s = exprMatrixToDouble(args.matrix('matrix')).svd();
      return ListValue([
        MatrixValue(doubleMatrixToExpr(s.u)),
        VectorValue(doubleVectorToExpr(s.s)),
        MatrixValue(doubleMatrixToExpr(s.vt)),
      ]);
    },
  ),
  Command(
    name: 'qr',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the numeric QR factorization [Q, R].',
    examples: ['qr([[1, 2], [3, 4]])'],
    run: (args, _) {
      final q = exprMatrixToDouble(args.matrix('matrix')).qr;
      return ListValue([
        MatrixValue(doubleMatrixToExpr(q.q)),
        MatrixValue(doubleMatrixToExpr(q.r)),
      ]);
    },
  ),
  Command(
    name: 'lu',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the numeric LU factorization [L, U, P] with P * A = L * U.',
    examples: ['lu([[2, 1], [4, 3]])'],
    run: (args, _) {
      final lu = exprMatrixToDouble(args.matrix('matrix')).lu;
      final n = lu.pivot.length;
      final p = Matrix<double>.filled(n, n, 0.0, type: DataType.float64);
      for (var i = 0; i < n; i++) {
        p.setUnchecked(i, lu.pivot[i], 1.0);
      }
      return ListValue([
        MatrixValue(doubleMatrixToExpr(lu.l)),
        MatrixValue(doubleMatrixToExpr(lu.u)),
        MatrixValue(doubleMatrixToExpr(p)),
      ]);
    },
  ),
  Command(
    name: 'cholesky',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the Cholesky factor L of a symmetric positive-definite matrix.',
    examples: ['cholesky([[4, 2], [2, 3]])'],
    run: (args, _) => MatrixValue(
      doubleMatrixToExpr(exprMatrixToDouble(args.matrix('matrix')).cholesky.l),
    ),
  ),
  Command(
    name: 'pseudoinverse',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the Moore-Penrose pseudoinverse of a numeric matrix.',
    examples: ['pseudoinverse([[1, 2], [3, 4], [5, 6]])'],
    run: (args, _) => MatrixValue(
      doubleMatrixToExpr(
        exprMatrixToDouble(args.matrix('matrix')).pseudoinverse(),
      ),
    ),
  ),
  Command(
    name: 'conditionNumber',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the 2-norm condition number of a numeric matrix.',
    examples: ['conditionNumber([[1, 2], [3, 4]])'],
    run: (args, _) => ExprValue(
      RealNumber.fromDouble(
        exprMatrixToDouble(args.matrix('matrix')).conditionNumber,
      ),
    ),
  ),
  Command(
    name: 'expm',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the matrix exponential exp(A).',
    examples: ['expm([[0, 1], [-1, 0]])'],
    run: (args, _) => MatrixValue(
      doubleMatrixToExpr(exprMatrixToDouble(args.matrix('matrix')).expm()),
    ),
  ),
  Command(
    name: 'sqrtm',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the principal matrix square root.',
    examples: ['sqrtm([[4, 0], [0, 9]])'],
    run: (args, _) => MatrixValue(
      doubleMatrixToExpr(exprMatrixToDouble(args.matrix('matrix')).sqrtm()),
    ),
  ),
  Command(
    name: 'logm',
    category: CommandCategory.linear,
    signature: _matrixSignature,
    doc: 'Computes the principal matrix logarithm.',
    examples: ['logm([[1, 0], [0, e]])'],
    run: (args, _) => MatrixValue(
      doubleMatrixToExpr(exprMatrixToDouble(args.matrix('matrix')).logm()),
    ),
  ),
];

const _matrixSignature = FunctionSignature(
  positional: [ParamSpec.positional('matrix', type: ParamType.matrix)],
);

const _twoVectorSignature = FunctionSignature(
  positional: [
    ParamSpec.positional('u', type: ParamType.vector),
    ParamSpec.positional('v', type: ParamType.vector),
  ],
);
