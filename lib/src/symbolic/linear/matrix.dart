import '../../linear/matrix.dart';
import '../../linear/vector.dart';
import '../algebra/approximate.dart';
import '../algebra/expand.dart';
import '../algebra/factor.dart';
import '../algebra/simplify.dart';
import '../assumptions.dart';
import '../ast.dart';
import '../calculus/differentiation.dart';
import '../calculus/integration/integration.dart';
import '../oracle/zero_equivalence.dart';
import '../solver/univariate.dart';
import '../textualization/latex.dart';
import '../textualization/mathml.dart';
import '../textualization/string.dart';
import '../type/expr_data_type.dart';
import 'bareiss.dart';
import 'faddeev_leverrier.dart';

/// Record representing a distinct symbolic eigenvalue, its algebraic
/// multiplicity in the characteristic polynomial, and a basis of its
/// corresponding eigenspace `ker(A - lambda * I)`.
typedef SymbolicEigenpair = ({
  Expr eigenvalue,
  int algebraicMultiplicity,
  List<Vector<Expr>> eigenvectors,
});

/// Linear algebra, element-wise algebra, calculus, and textualization
/// extensions on symbolic [Matrix].
extension SymbolicMatrixExtension on Matrix<Expr> {
  /// Computes the exact symbolic determinant of this square matrix using the
  /// Bareiss fraction-free algorithm:
  ///
  /// `det(A) = (-1)^sigma * M_{n,n}^{(n-1)}`
  ///
  /// Throws [ArgumentError] if the matrix is not square.
  ///
  /// ```dart
  /// final x = Variable('x');
  /// final m = Matrix<Expr>.fromRows([
  ///   [x, IntegerNumber.one],
  ///   [IntegerNumber.two, x],
  /// ], type: ExprDataType.instance);
  /// print(m.determinant()); // -2 + x^2
  /// ```
  Expr determinant({Assumptions assumptions = Assumptions.none}) =>
      const BareissEngine().determinant(this, assumptions: assumptions);

  /// Computes the Reduced Row Echelon Form (RREF) of this matrix using
  /// exact symbolic Gauss-Jordan elimination.
  Matrix<Expr> rowEchelon({Assumptions assumptions = Assumptions.none}) =>
      const BareissEngine().rowEchelon(this, assumptions: assumptions);

  /// Computes the exact algebraic rank of this matrix (the number of non-zero
  /// rows in its Reduced Row Echelon Form).
  int rank({Assumptions assumptions = Assumptions.none}) =>
      const BareissEngine().rank(this, assumptions: assumptions);

  /// Computes a basis for the right nullspace (kernel) `{x | A * x = 0}`
  /// of this matrix.
  ///
  /// Returns an empty list if the matrix has full column rank.
  List<Vector<Expr>> nullSpace({Assumptions assumptions = Assumptions.none}) =>
      const BareissEngine().nullSpace(this, assumptions: assumptions);

  /// Computes the characteristic polynomial `p(lambda) = det(lambda * I - A)`
  /// of this square matrix using the Faddeev-LeVerrier algorithm:
  ///
  /// `p(lambda) = lambda^n - sum_{k=1..n} c_k * lambda^(n - k)`
  ///
  /// Throws [ArgumentError] if the matrix is not square or already contains
  /// [lambda] as a free variable.
  ///
  /// ```dart
  /// final a = Matrix<Expr>.fromRows([
  ///   [IntegerNumber.two, IntegerNumber.one],
  ///   [IntegerNumber.zero, IntegerNumber.of(3)],
  /// ], type: ExprDataType.instance);
  /// print(a.characteristicPolynomial()); // 6 - 5 * lambda + lambda^2
  /// ```
  Expr characteristicPolynomial({
    String lambda = 'lambda',
    Assumptions assumptions = Assumptions.none,
  }) {
    if (!isSquare) {
      throw ArgumentError(
        'Matrix must be square to compute characteristic polynomial, got '
        '$rowCount x $columnCount.',
      );
    }
    if (_matrixVariables(this).contains(lambda)) {
      throw ArgumentError.value(
        lambda,
        'lambda',
        'Characteristic variable collides with matrix free variable "$lambda".',
      );
    }
    return const FaddeevLeVerrierEngine().characteristicPolynomial(
      this,
      lambda: lambda,
      assumptions: assumptions,
    );
  }

  /// Computes the symbolic eigenvalues of this square matrix (repeated
  /// according to their algebraic multiplicity) by solving the characteristic
  /// polynomial `det(lambda * I - A) = 0`.
  ///
  /// Throws [ArgumentError] if the matrix is not square.
  List<Expr> eigenvalues({Assumptions assumptions = Assumptions.none}) {
    if (!isSquare) {
      throw ArgumentError(
        'Matrix must be square to compute eigenvalues, got $rowCount x $columnCount.',
      );
    }
    if (rowCount == 0) return const [];
    final lambdaVar = _freshLambdaVar(this);
    final charPoly = characteristicPolynomial(
      lambda: lambdaVar,
      assumptions: assumptions,
    );
    final distinctRoots = charPoly.solve(lambdaVar, assumptions: assumptions);
    final result = <Expr>[];
    for (final root in distinctRoots) {
      final mult = _algebraicMultiplicity(
        charPoly,
        lambdaVar,
        root,
        rowCount,
        assumptions: assumptions,
      );
      for (var i = 0; i < mult; i++) {
        result.add(root.simplify(assumptions: assumptions));
      }
    }
    return result;
  }

  /// Computes the distinct symbolic eigenvalues, their algebraic multiplicities,
  /// and a basis for each eigenspace `ker(A - lambda * I)` of this square matrix.
  ///
  /// Throws [ArgumentError] if the matrix is not square.
  List<SymbolicEigenpair> eigenvectors({
    Assumptions assumptions = Assumptions.none,
  }) {
    if (!isSquare) {
      throw ArgumentError(
        'Matrix must be square to compute eigenvectors, got $rowCount x $columnCount.',
      );
    }
    if (rowCount == 0) return const [];
    final lambdaVar = _freshLambdaVar(this);
    final charPoly = characteristicPolynomial(
      lambda: lambdaVar,
      assumptions: assumptions,
    );
    final distinctRoots = charPoly.solve(lambdaVar, assumptions: assumptions);
    final effectiveType = type is ExprDataType ? type : ExprDataType.instance;
    final pairs = <SymbolicEigenpair>[];

    for (final root in distinctRoots) {
      final mult = _algebraicMultiplicity(
        charPoly,
        lambdaVar,
        root,
        rowCount,
        assumptions: assumptions,
      );
      final shifted = Matrix<Expr>.generate(
        rowCount,
        columnCount,
        (r, c) => r == c
            ? (getUnchecked(r, c) - root).simplify(assumptions: assumptions)
            : getUnchecked(r, c),
        type: effectiveType,
      );
      pairs.add((
        eigenvalue: root.simplify(assumptions: assumptions),
        algebraicMultiplicity: mult,
        eigenvectors: [
          for (final v in shifted.nullSpace(assumptions: assumptions))
            v.simplify(assumptions: assumptions),
        ],
      ));
    }
    return pairs;
  }

  /// Computes the exact symbolic multiplicative inverse of this square matrix,
  /// or returns `null` if the matrix is singular (`det(A) = 0`):
  ///
  /// `A^-1 = (1 / c_n) * B_{n-1}`
  ///
  /// Throws [ArgumentError] if the matrix is not square.
  ///
  /// ```dart
  /// final a = Matrix<Expr>.fromRows([
  ///   [IntegerNumber.two, IntegerNumber.zero],
  ///   [IntegerNumber.zero, IntegerNumber.of(4)],
  /// ], type: ExprDataType.instance);
  /// final inv = a.inverse();
  /// // inv[0][0] == 1/2, inv[1][1] == 1/4
  /// ```
  Matrix<Expr>? inverse({Assumptions assumptions = Assumptions.none}) =>
      const FaddeevLeVerrierEngine().inverse(this, assumptions: assumptions);

  /// Computes the integer matrix power `A^n` of this square matrix using
  /// binary exponentiation.
  ///
  /// Supports `n = 0` (returning `I`), positive `n > 0`, and negative `n < 0`
  /// (via `(inverse())^(-n)`). Throws [ArgumentError] if this matrix is not
  /// square, or [StateError] if `n < 0` and this matrix is singular.
  Matrix<Expr> power(
    int exponent, {
    Assumptions assumptions = Assumptions.none,
  }) {
    if (!isSquare) {
      throw ArgumentError(
        'Matrix must be square to compute matrix power, got $rowCount x $columnCount.',
      );
    }
    final effectiveType = type is ExprDataType ? type : ExprDataType.instance;
    if (exponent == 0) {
      return Matrix<Expr>.identity(rowCount, type: effectiveType);
    }
    if (exponent < 0) {
      final inv = inverse(assumptions: assumptions);
      if (inv == null) {
        throw StateError(
          'Cannot raise singular matrix to negative power ($exponent).',
        );
      }
      // Avoid 64-bit signed negation overflow when exponent == -2^63.
      if (exponent == -1 << 63) {
        return (inv * inv.power(-(exponent + 1), assumptions: assumptions))
            .simplify(assumptions: assumptions);
      }
      return inv.power(-exponent, assumptions: assumptions);
    }
    if (exponent == 1) return simplify(assumptions: assumptions);

    var result = Matrix<Expr>.identity(rowCount, type: effectiveType);
    var base = simplify(assumptions: assumptions);
    var exp = exponent;
    while (exp > 0) {
      if (exp.isOdd) {
        result = (result * base).simplify(assumptions: assumptions);
      }
      exp ~/= 2;
      if (exp > 0) {
        base = (base * base).simplify(assumptions: assumptions);
      }
    }
    return result;
  }

  /// Canonically simplifies every entry of this matrix.
  Matrix<Expr> simplify({Assumptions assumptions = Assumptions.none}) =>
      _mapEntries((e) => e.simplify(assumptions: assumptions));

  /// Expands products and powers in every entry of this matrix.
  Matrix<Expr> expand({Assumptions assumptions = Assumptions.none}) =>
      _mapEntries((e) => e.expand(assumptions: assumptions));

  /// Factors every entry of this matrix.
  Matrix<Expr> factor({Assumptions assumptions = Assumptions.none}) =>
      _mapEntries((e) => e.factor(assumptions: assumptions));

  /// Substitutes [replacement] for [variable] in every entry of this matrix.
  Matrix<Expr> substitute(String variable, Expr replacement) =>
      _mapEntries((e) => e.substitute(variable, replacement));

  /// Evaluates closed numeric subtrees in every entry of this matrix.
  Matrix<Expr> approximate({Map<String, Expr> bindings = const {}}) =>
      _mapEntries((e) => e.approximate(bindings: bindings));

  /// Converts floating-point literals in every entry to exact rationals.
  Matrix<Expr> rationalize({
    int maxDenominator = 1000000,
    double tolerance = 1e-12,
  }) => _mapEntries(
    (e) => e.rationalize(maxDenominator: maxDenominator, tolerance: tolerance),
  );

  /// Computes the element-wise partial derivative of order [order] of this
  /// matrix with respect to [variable]:
  ///
  /// `d^n A / dx^n = [d^n A_{ij} / dx^n]`
  ///
  /// ```dart
  /// final x = Variable('x');
  /// final m = Matrix<Expr>.fromRows([
  ///   [x * x, Fn.sin(x)],
  ///   [IntegerNumber.of(3) * x, Pow.of(Constant.e, x)],
  /// ], type: ExprDataType.instance);
  /// final dm = m.derivative('x');
  /// // dm[0][0] == 2*x, dm[0][1] == Fn.cos(x)
  /// // dm[1][0] == 3,   dm[1][1] == e^x
  /// ```
  Matrix<Expr> derivative(
    String variable, {
    int order = 1,
    Assumptions assumptions = Assumptions.none,
  }) {
    RangeError.checkNotNegative(order, 'order');
    return _mapEntries(
      (e) => e
          .derivative(variable, order: order)
          .simplify(assumptions: assumptions),
    );
  }

  /// Computes the element-wise symbolic integral of this matrix with respect
  /// to [variable].
  Matrix<Expr> integrate(
    String variable, {
    Object? from,
    Object? to,
    Assumptions assumptions = Assumptions.none,
  }) => _mapEntries(
    (e) => e.integrate(variable, from: from, to: to, assumptions: assumptions),
  );

  /// Formats this matrix into a canonical literal string `[[a, b], [c, d]]`
  /// compatible with `ExprSyntax.parseMatrix`.
  String format() =>
      '[${[
        for (var r = 0; r < rowCount; r++) '[${[for (var c = 0; c < columnCount; c++) getUnchecked(r, c).format()].join(', ')}]',
      ].join(', ')}]';

  /// Formats this matrix into LaTeX `\begin{bmatrix} ... \end{bmatrix}` syntax.
  String toLatex() =>
      '\\begin{bmatrix} ${[
        for (var r = 0; r < rowCount; r++) [for (var c = 0; c < columnCount; c++) getUnchecked(r, c).toLatex()].join(' & '),
      ].join(' \\\\ ')} \\end{bmatrix}';

  /// Formats this matrix into W3C MathML `<mtable>` markup.
  ///
  /// If [display] is `true`, produces `<math display="block">` for block-level
  /// rendering; otherwise produces inline `<math>`. If [root] is `false`,
  /// returns only the inner `<mrow><mo>[</mo><mtable>...</mtable><mo>]</mo></mrow>`
  /// without the enclosing `<math>` tag.
  String toMathMl({bool display = false, bool root = true}) {
    final inner =
        '<mrow><mo>[</mo><mtable>${[
          for (var r = 0; r < rowCount; r++) '<mtr>${[for (var c = 0; c < columnCount; c++) '<mtd>${getUnchecked(r, c).toMathMl(root: false)}</mtd>'].join()}</mtr>',
        ].join()}</mtable><mo>]</mo></mrow>';
    if (!root) return inner;
    final attr = display ? ' display="block"' : '';
    return '<math$attr>$inner</math>';
  }

  Matrix<Expr> _mapEntries(Expr Function(Expr) transform) =>
      Matrix<Expr>.generate(
        rowCount,
        columnCount,
        (r, c) => transform(getUnchecked(r, c)),
        type: type is ExprDataType ? type : ExprDataType.instance,
      );
}

/// Element-wise algebra, calculus, and textualization extensions on symbolic [Vector].
extension SymbolicVectorExtension on Vector<Expr> {
  /// Canonically simplifies every entry of this vector.
  Vector<Expr> simplify({Assumptions assumptions = Assumptions.none}) =>
      _mapEntries((e) => e.simplify(assumptions: assumptions));

  /// Expands products and powers in every entry of this vector.
  Vector<Expr> expand({Assumptions assumptions = Assumptions.none}) =>
      _mapEntries((e) => e.expand(assumptions: assumptions));

  /// Factors every entry of this vector.
  Vector<Expr> factor({Assumptions assumptions = Assumptions.none}) =>
      _mapEntries((e) => e.factor(assumptions: assumptions));

  /// Substitutes [replacement] for [variable] in every entry of this vector.
  Vector<Expr> substitute(String variable, Expr replacement) =>
      _mapEntries((e) => e.substitute(variable, replacement));

  /// Evaluates closed numeric subtrees in every entry of this vector.
  Vector<Expr> approximate({Map<String, Expr> bindings = const {}}) =>
      _mapEntries((e) => e.approximate(bindings: bindings));

  /// Converts floating-point literals in every entry to exact rationals.
  Vector<Expr> rationalize({
    int maxDenominator = 1000000,
    double tolerance = 1e-12,
  }) => _mapEntries(
    (e) => e.rationalize(maxDenominator: maxDenominator, tolerance: tolerance),
  );

  /// Computes the element-wise partial derivative of order [order] of this
  /// vector with respect to [variable]:
  ///
  /// `d^n v / dx^n = [d^n v_i / dx^n]`
  ///
  /// ```dart
  /// final x = Variable('x');
  /// final v = Vector<Expr>.fromList([x * x, Fn.sin(x)], type: ExprDataType.instance);
  /// final dv = v.derivative('x');
  /// // dv[0] == 2*x, dv[1] == Fn.cos(x)
  /// ```
  Vector<Expr> derivative(
    String variable, {
    int order = 1,
    Assumptions assumptions = Assumptions.none,
  }) {
    RangeError.checkNotNegative(order, 'order');
    return _mapEntries(
      (e) => e
          .derivative(variable, order: order)
          .simplify(assumptions: assumptions),
    );
  }

  /// Computes the element-wise symbolic integral of this vector with respect
  /// to [variable].
  Vector<Expr> integrate(
    String variable, {
    Object? from,
    Object? to,
    Assumptions assumptions = Assumptions.none,
  }) => _mapEntries(
    (e) => e.integrate(variable, from: from, to: to, assumptions: assumptions),
  );

  /// Formats this vector into a canonical literal string `[a, b, c]`
  /// compatible with `ExprSyntax.parseVector`.
  String format() =>
      '[${[for (var i = 0; i < length; i++) getUnchecked(i).format()].join(', ')}]';

  /// Formats this vector into a column vector in LaTeX `\begin{bmatrix} ... \end{bmatrix}` syntax.
  String toLatex() =>
      '\\begin{bmatrix} ${[for (var i = 0; i < length; i++) getUnchecked(i).toLatex()].join(' \\\\ ')} \\end{bmatrix}';

  /// Formats this vector into a column vector in W3C MathML `<mtable>` markup.
  ///
  /// If [display] is `true`, produces `<math display="block">` for block-level
  /// rendering; otherwise produces inline `<math>`. If [root] is `false`,
  /// returns only the inner `<mrow><mo>[</mo><mtable>...</mtable><mo>]</mo></mrow>`
  /// without the enclosing `<math>` tag.
  String toMathMl({bool display = false, bool root = true}) {
    final inner =
        '<mrow><mo>[</mo><mtable>${[for (var i = 0; i < length; i++) '<mtr><mtd>${getUnchecked(i).toMathMl(root: false)}</mtd></mtr>'].join()}</mtable><mo>]</mo></mrow>';
    if (!root) return inner;
    final attr = display ? ' display="block"' : '';
    return '<math$attr>$inner</math>';
  }

  Vector<Expr> _mapEntries(Expr Function(Expr) transform) =>
      Vector<Expr>.generate(
        length,
        (i) => transform(getUnchecked(i)),
        type: type is ExprDataType ? type : ExprDataType.instance,
      );
}

Set<String> _matrixVariables(Matrix<Expr> matrix) {
  final vars = <String>{};
  for (var r = 0; r < matrix.rowCount; r++) {
    for (var c = 0; c < matrix.columnCount; c++) {
      vars.addAll(matrix.getUnchecked(r, c).freeVariables);
    }
  }
  return vars;
}

String _freshLambdaVar(Matrix<Expr> matrix) {
  final used = _matrixVariables(matrix);
  var candidate = '_lambda';
  var index = 1;
  while (used.contains(candidate)) {
    candidate = '_lambda_$index';
    index++;
  }
  return candidate;
}

int _algebraicMultiplicity(
  Expr charPoly,
  String lambdaVar,
  Expr root,
  int maxDegree, {
  required Assumptions assumptions,
}) {
  var multiplicity = 1;
  var deriv = charPoly.derivative(lambdaVar).simplify(assumptions: assumptions);
  while (multiplicity < maxDegree) {
    final val = deriv
        .substitute(lambdaVar, root)
        .expand(assumptions: assumptions)
        .simplify(assumptions: assumptions);
    if (!isZeroExpr(val) && !(val is Number && val.isZero)) break;
    multiplicity++;
    deriv = deriv.derivative(lambdaVar).simplify(assumptions: assumptions);
  }
  return multiplicity;
}
