import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/symbolic.dart';
import 'package:more/feature.dart' show isJavaScript;
import 'package:test/scaffolding.dart';

void main() {
  group('SymbolicMatrixExtension', () {
    test(
      'computes determinant, characteristicPolynomial, inverse, and derivative',
      () {
        const x = Variable('x');
        final m = Matrix<Expr>.fromRows([
          [x * x, Fn.sin(x)],
          [IntegerNumber.of(3) * x, Pow.of(Constant.e, x)],
        ], type: ExprDataType.instance);
        final dm = m.derivative('x');
        check(dm.get(0, 0).toString()).equals('2 * x');
        check(dm.get(0, 1)).equals(Fn.cos(x));
        check(dm.get(1, 0)).equals(IntegerNumber.of(3));
        check(dm.get(1, 1)).equals(Pow.of(Constant.e, x));

        final a = Matrix<Expr>.fromRows([
          [IntegerNumber.two, IntegerNumber.zero],
          [IntegerNumber.zero, IntegerNumber.of(4)],
        ], type: ExprDataType.instance);
        check(a.determinant()).equals(IntegerNumber.of(8));
        check(a.characteristicPolynomial(lambda: 't').toString())
            .equals('8 - 6 * t + t ^ 2');
        check(a.inverse()!.get(0, 0)).equals(FractionNumber.half);
      },
    );

    test('supports element-wise algebra, calculus, textualization, and parsing round-trip', () {
      final syntax = ExprSyntax.standard;
      final parsed = syntax.parseMatrix(
        '[[(x + 1) * (x - 1), x + x], [x^2 - 4, pi]]',
      );
      check(parsed.rowCount).equals(2);
      check(parsed.columnCount).equals(2);
      check(syntax.parseMatrix(parsed.format()).toNestedList())
          .deepEquals(parsed.toNestedList());

      final expanded = parsed.expand();
      check(expanded.get(0, 0).toString()).equals('-1 + x ^ 2');

      final simplified = parsed.simplify();
      check(simplified.get(0, 1).toString()).equals('2 * x');
      final absMat = syntax.parseMatrix('[[abs(x)]]');
      check(absMat.simplify(assumptions: Assumptions.positive).get(0, 0))
          .equals(const Variable('x'));

      final factored = expanded.factor();
      check(factored.get(1, 0).expand().simplify())
          .equals(expanded.get(1, 0).simplify());

      final subbed = simplified.substitute('x', IntegerNumber.of(3)).simplify();
      check(subbed.get(0, 1)).equals(IntegerNumber.of(6));

      final approx = subbed.approximate();
      check(approx.get(1, 1)).isA<RealNumber>();

      final rat = Matrix<Expr>.fromRows([
        const [RealNumber(0.5), RealNumber(0.25)],
      ], type: ExprDataType.instance).rationalize();
      check(rat.get(0, 0)).equals(FractionNumber.half);
      check(rat.get(0, 1)).equals(FractionNumber.quarter);

      final integrated = Matrix<Expr>.fromRows([
        [const Variable('x'), Fn.sin(const Variable('x'))],
      ], type: ExprDataType.instance).integrate('x', from: 0, to: Constant.pi);
      check(integrated.get(0, 0)).equals(
        (Pow.of(Constant.pi, IntegerNumber.two) / IntegerNumber.two).simplify(),
      );
      check(integrated.get(0, 1)).equals(IntegerNumber.two);

      check(rat.format()).equals('[[1/2, 1/4]]');
      check(rat.toLatex())
          .equals(r'\begin{bmatrix} \frac{1}{2} & \frac{1}{4} \end{bmatrix}');
      check(rat.toMathMl()).equals(
        '<math><mrow><mo>[</mo><mtable><mtr><mtd><mfrac><mn>1</mn><mn>2</mn></mfrac></mtd><mtd><mfrac><mn>1</mn><mn>4</mn></mfrac></mtd></mtr></mtable><mo>]</mo></mrow></math>',
      );
      check(rat.toMathMl(root: false)).equals(
        '<mrow><mo>[</mo><mtable><mtr><mtd><mfrac><mn>1</mn><mn>2</mn></mfrac></mtd><mtd><mfrac><mn>1</mn><mn>4</mn></mfrac></mtd></mtr></mtable><mo>]</mo></mrow>',
      );

      check(syntax.tryParseMatrix('[[1, 2], [3]]')).isNull;
      check(() => syntax.parseMatrix('[[1, 2], [3]]'))
          .throws<FormatException>();
      check(syntax.tryParseMatrix('[[1, 2], [3, 4]]')).isNotNull();
      check(syntax.tryParseMatrix('not a matrix')).isNull;
      check(() => syntax.parseMatrix('not a matrix')).throws<FormatException>();
    });

    test(
      'computes rank, rowEchelon, nullSpace, and solve on symbolic matrices',
      () {
        final syntax = ExprSyntax.standard;
        final a = syntax.parseMatrix('[[1, 2, 3], [2, 4, 6], [1, 1, 1]]');
        check(a.rank()).equals(2);
        final rref = a.rowEchelon();
        check(rref.format()).equals('[[1, 0, -1], [0, 1, 2], [0, 0, 0]]');

        final kernel = a.nullSpace();
        check(kernel.length).equals(1);
        check(kernel.first.format()).equals('[1, -2, 1]');
        check(a.apply(kernel.first).simplify().format()).equals('[0, 0, 0]');

        // Square symbolic linear system solve:
        // [[x, 1], [1, x]] * [u, v] = [x + 1, x + 1] -> [1, 1]
        final symMat = syntax.parseMatrix('[[x, 1], [1, x]]');
        final rhs = syntax.parseVector('[x + 1, x + 1]');
        final sol = symMat.solveVector(rhs);
        check(sol.format()).equals('[1, 1]');

        // Rectangular overdetermined consistent symbolic solve:
        final overA = syntax.parseMatrix('[[1, 1], [1, -1], [2, 0]]');
        final overB = syntax.parseVector('[x + y, x - y, 2 * x]');
        check(overA.solveVector(overB).format()).equals('[x, y]');
      },
    );

    test('computes eigenvalues, eigenvectors, and integer matrix powers', () {
      final syntax = ExprSyntax.standard;
      final diagWithShear = syntax.parseMatrix(
        '[[2, 1, 0], [0, 2, 0], [0, 0, 3]]',
      );
      final evals = diagWithShear.eigenvalues();
      check(evals).unorderedEquals([
        IntegerNumber.two,
        IntegerNumber.two,
        IntegerNumber.of(3),
      ]);

      final epairs = diagWithShear.eigenvectors();
      check(epairs.length).equals(2);
      final pair2 = epairs.firstWhere((p) => p.eigenvalue == IntegerNumber.two);
      check(pair2.algebraicMultiplicity).equals(2);
      check(pair2.eigenvectors.length).equals(1);
      check(pair2.eigenvectors.first.format()).equals('[1, 0, 0]');

      final pair3 = epairs.firstWhere(
        (p) => p.eigenvalue == IntegerNumber.of(3),
      );
      check(pair3.algebraicMultiplicity).equals(1);
      check(pair3.eigenvectors.length).equals(1);
      check(pair3.eigenvectors.first.format()).equals('[0, 0, 1]');

      // Matrix powers: 0, positive, negative
      final pMat = syntax.parseMatrix('[[2, 0], [0, x]]');
      check(pMat.power(0).format()).equals('[[1, 0], [0, 1]]');
      check(pMat.power(1).format()).equals('[[2, 0], [0, x]]');
      check(pMat.power(3).format()).equals('[[8, 0], [0, x ^ 3]]');
      check(pMat.power(-2).format()).equals('[[1/4, 0], [0, x ^ (-2)]]');

      final singular = syntax.parseMatrix('[[1, 2], [2, 4]]');
      check(() => singular.power(-1)).throws<StateError>();
      final nonSquare = syntax.parseMatrix('[[1, 2, 3], [4, 5, 6]]');
      check(() => nonSquare.power(2)).throws<ArgumentError>();
      check(nonSquare.eigenvalues).throws<ArgumentError>();
      check(nonSquare.eigenvectors).throws<ArgumentError>();
    });
  });

  group('SymbolicVectorExtension', () {
    test(
      'computes element-wise derivative, dot product, and cross product',
      () {
        const x = Variable('x');
        final v = Vector<Expr>.fromList([
          x * x,
          Fn.sin(x),
        ], type: ExprDataType.instance);
        final dv = v.derivative('x');
        check(dv[0].toString()).equals('2 * x');
        check(dv[1]).equals(Fn.cos(x));

        final syntax = ExprSyntax.standard;
        final u = syntax.parseVector('[1, x, x^2]');
        final w = syntax.parseVector('[x^2, -2 * x, 1]');
        check(u.dot(w).simplify(assumptions: Assumptions.real))
            .equals(IntegerNumber.zero);

        final c = u.cross(w).simplify();
        check(c.dot(u).expand().simplify(assumptions: Assumptions.real))
            .equals(IntegerNumber.zero);
        check(c.dot(w).expand().simplify(assumptions: Assumptions.real))
            .equals(IntegerNumber.zero);
        check(() => v.cross(dv)).throws<ArgumentError>();
      },
    );

    test('supports element-wise algebra, calculus, textualization, and parsing round-trip', () {
      final syntax = ExprSyntax.standard;
      final v = syntax.parseVector('[(x + 1)^2, x^2 - 1, 0.5 * pi]');
      check(v.length).equals(3);
      check(syntax.parseVector(v.format()).toList()).deepEquals(v.toList());

      check(v.expand()[0].toString()).equals('1 + 2 * x + x ^ 2');
      check(
        syntax
            .parseVector('[abs(x)]')
            .simplify(assumptions: Assumptions.positive)[0],
      ).equals(const Variable('x'));
      check(v.factor()[1].expand().simplify()).equals(v[1].simplify());
      check(v.substitute('x', IntegerNumber.two).simplify()[1])
          .equals(IntegerNumber.of(3));
      check(v.approximate()[2]).isA<RealNumber>();

      final rat = Vector<Expr>.fromList(const [
        RealNumber(0.5),
        RealNumber(0.75),
      ], type: ExprDataType.instance).rationalize();
      check(rat[0]).equals(FractionNumber.half);
      check(rat.format()).equals('[1/2, 3/4]');
      check(rat.toLatex())
          .equals(r'\begin{bmatrix} \frac{1}{2} \\ \frac{3}{4} \end{bmatrix}');
      check(rat.toMathMl()).equals(
        '<math><mrow><mo>[</mo><mtable><mtr><mtd><mfrac><mn>1</mn><mn>2</mn></mfrac></mtd></mtr><mtr><mtd><mfrac><mn>3</mn><mn>4</mn></mfrac></mtd></mtr></mtable><mo>]</mo></mrow></math>',
      );
      check(rat.toMathMl(root: false)).equals(
        '<mrow><mo>[</mo><mtable><mtr><mtd><mfrac><mn>1</mn><mn>2</mn></mfrac></mtd></mtr><mtr><mtd><mfrac><mn>3</mn><mn>4</mn></mfrac></mtd></mtr></mtable><mo>]</mo></mrow>',
      );

      final intVec = Vector<Expr>.fromList([
        const Variable('x'),
        IntegerNumber.one,
      ], type: ExprDataType.instance).integrate('x', from: 0, to: 2);
      check(intVec[0]).equals(IntegerNumber.two);
      check(intVec[1]).equals(IntegerNumber.two);

      check(syntax.tryParseVector('[1, 2')).isNull;
      check(() => syntax.parseVector('[1, 2')).throws<FormatException>();
    });

    test('forwards assumptions in determinant, characteristicPolynomial, eigenvalues, eigenvectors, inverse, and power', () {
      const x = Variable('x');
      const posAssumptions = Assumptions(
        domains: {'x': VariableDomain.positive},
      );

      final m = Matrix<Expr>.fromRows([
        [Expr.parse('sqrt(x^2)'), IntegerNumber.zero],
        [IntegerNumber.zero, IntegerNumber.zero],
      ], type: ExprDataType.instance);

      check(m.determinant().toString()).equals('0');

      check(m.characteristicPolynomial(assumptions: posAssumptions).toString())
          .equals('lambda ^ 2 - lambda * x');

      final eigs = m.eigenvalues(assumptions: posAssumptions);
      check(eigs).deepEquals([x, IntegerNumber.zero]);

      final pairs = m.eigenvectors(assumptions: posAssumptions);
      check(pairs.map((p) => p.eigenvalue)).deepEquals([x, IntegerNumber.zero]);

      final p2 = m.power(2, assumptions: posAssumptions);
      check(p2.get(0, 0).toString()).equals('x ^ 2');

      final invMat = Matrix<Expr>.fromRows([
        [Expr.parse('sqrt(x^2)'), IntegerNumber.zero],
        [IntegerNumber.zero, IntegerNumber.one],
      ], type: ExprDataType.instance);
      check(invMat.determinant().toString()).equals('sqrt(x ^ 2)');
      check(invMat.determinant(assumptions: posAssumptions)).equals(x);
      check(invMat.inverse(assumptions: posAssumptions)!.get(0, 0).toString())
          .equals('1 / x');
    });

    test(
      'validates derivative order and characteristic variable collisions',
      () {
        const x = Variable('x');
        final m = Matrix<Expr>.fromRows([
          [const Variable('t'), x],
          [IntegerNumber.zero, IntegerNumber.one],
        ], type: ExprDataType.instance);
        check(() => m.characteristicPolynomial(lambda: 't'))
            .throws<ArgumentError>();

        final emptyMat = Matrix<Expr>.filled(
          0,
          0,
          IntegerNumber.zero,
          type: ExprDataType.instance,
        );
        check(() => emptyMat.derivative('x', order: -1)).throws<RangeError>();
        final emptyVec = Vector<Expr>.filled(
          0,
          IntegerNumber.zero,
          type: ExprDataType.instance,
        );
        check(() => emptyVec.derivative('x', order: -1)).throws<RangeError>();

        final lambdaCollide = Matrix<Expr>.fromRows([
          [const Variable('_lambda'), IntegerNumber.zero],
          [IntegerNumber.zero, IntegerNumber.one],
        ], type: ExprDataType.instance);
        final collideEigs = lambdaCollide.eigenvalues();
        check(collideEigs.length).equals(2);
        check([
          for (final ev in collideEigs)
            ev.substitute('_lambda', IntegerNumber.of(3)).simplify(),
        ]).unorderedEquals([IntegerNumber.of(3), IntegerNumber.one]);

        if (!isJavaScript) {
          const minInt64 = -1 << 63;
          final id2 = Matrix<Expr>.identity(2, type: ExprDataType.instance);
          check(id2.power(minInt64).format()).equals('[[1, 0], [0, 1]]');
        }
      },
    );
  });
}
