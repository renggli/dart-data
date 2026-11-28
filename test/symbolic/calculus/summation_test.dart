import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('Faulhaber and polynomial sums', () {
    test('evaluates finite concrete and symbolic polynomial sums', () {
      const k = Variable('k');
      const n = Variable('n');

      // Concrete sums
      check(k.sum('k', 1, 10)).equals(IntegerNumber.of(55));
      check((k * k).sum('k', 1, 5)).equals(IntegerNumber.of(55));
      check(k.sum('k', 5, 2)).equals(IntegerNumber.zero);

      // Symbolic constant sum: sum_{k=1..n} c = c * n
      check(IntegerNumber.of(3).sum('k', 1, n).toString()).equals('3 * n');

      // sum_{k=1..n} k = n * (n + 1) / 2
      check(k.sum('k', 1, n).toString()).equals('1/2 * n + 1/2 * n ^ 2');

      // sum_{k=1..n} k^2 = n * (n + 1) * (2*n + 1) / 6
      check((k * k).sum('k', 1, n).toString())
          .equals('1/6 * n + 1/2 * n ^ 2 + 1/3 * n ^ 3');

      // sum_{k=1..n} k^3 = n^2 * (n + 1)^2 / 4
      check(k.pow(3).sum('k', 1, n).toString())
          .equals('1/4 * n ^ 2 + 1/2 * n ^ 3 + 1/4 * n ^ 4');

      // Linear combination: sum_{k=1..n} (2*k - 1) = n^2
      check(
        (IntegerNumber.two * k - IntegerNumber.one).sum('k', 1, n).toString(),
      ).equals('n ^ 2');
    });
  });

  group('Geometric, Gosper, and telescoping sums', () {
    test('evaluates geometric, polynomial-geometric, factorial, and telescoping sums', () {
      const k = Variable('k');
      const n = Variable('n');

      // Geometric: sum_{k=0..n} 2^k = 2^(n + 1) - 1
      final geom = IntegerNumber.two.pow(k).sum('k', 0, n);
      check(geom.substitute('n', IntegerNumber.of(4)).simplify())
          .equals(IntegerNumber.of(31));

      // Infinite geometric: sum_{k=0..inf} (1/2)^k = 2
      final infGeom = FractionNumber.half.pow(k).sum('k', 0, Constant.infinity);
      check(infGeom).equals(IntegerNumber.two);

      // Caller assumptions preservation across infinite sum
      const posAssumptions = Assumptions(
        domains: {'x': VariableDomain.positive},
      );
      final infGeomWithAssumption =
          (Expr.parse('sqrt(x^2)') * FractionNumber.half.pow(k)).sum(
            'k',
            0,
            Constant.infinity,
            assumptions: posAssumptions,
          );
      check(infGeomWithAssumption)
          .equals(IntegerNumber.two * const Variable('x'));

      // Gosper polynomial-geometric: sum_{k=1..n} k * 2^k = (n - 1) * 2^(n + 1) + 2
      final polyGeom = (k * IntegerNumber.two.pow(k)).sum('k', 1, n);
      check(polyGeom.substitute('n', IntegerNumber.of(3)).simplify())
          .equals(IntegerNumber.of(34)); // 1*2 + 2*4 + 3*8 = 34

      // Gosper factorial: sum_{k=1..n} k * k! = (n + 1)! - 1
      final factSum = (k * Fn.factorial(k)).sum('k', 1, n);
      check(factSum.substitute('n', IntegerNumber.of(4)).simplify())
          .equals(IntegerNumber.of(119)); // 5! - 1 = 119

      // Telescoping rational: sum_{k=1..n} 1 / (k * (k + 1)) = 1 - 1 / (n + 1) = n / (n + 1)
      final tele = (IntegerNumber.one / (k * (k + 1))).sum('k', 1, n);
      check(tele.together().toString()).equals('n / (1 + n)');

      // Infinite telescoping rational: sum_{k=1..inf} 1 / (k * (k + 1)) = 1
      final infTele = (IntegerNumber.one / (k * (k + 1))).sum(
        'k',
        1,
        Constant.infinity,
      );
      check(infTele).equals(IntegerNumber.one);

      // General shift-difference telescoping: sum_{k=1..n} (ln(k + 1) - ln(k)) = ln(n + 1)
      final logTele = (Fn.ln(k + 1) - Fn.ln(k)).sum('k', 1, n);
      check(logTele.toString()).equals('ln(1 + n)');

      // Unevaluated fallback when no closed form exists
      final uneval = Fn.sin(k * k).sum('k', 1, n);
      check(uneval.toString()).equals('sum(sin(k ^ 2), k, 1, n)');

      // Integer-index assumptions and symbolic geometric convergence guard
      check(Sum(Expr.parse('sin(pi*k)'), 'k', IntegerNumber.one, n).simplify())
          .equals(IntegerNumber.zero);
      check(Sum(Expr.parse('(-1)^(2*k)'), 'k', IntegerNumber.one, n).simplify())
          .equals(n);
      final symGeom = Sum(
        Expr.parse('x^k'),
        'k',
        IntegerNumber.zero,
        Constant.infinity,
      ).simplify();
      check(symGeom).isA<Piecewise>();
      final pw = symGeom as Piecewise;
      check(pw.branches.single.relation).equals(
        Relational.lessThan(Fn.abs(const Variable('x')), IntegerNumber.one),
      );
      check(
        (pw.branches.single.expr - Expr.parse('1/(1 - x)'))
            .together()
            .simplify(),
      ).equals(IntegerNumber.zero);
      check(
        Sum(
          Expr.parse('(1/2)^k'),
          'k',
          IntegerNumber.zero,
          Constant.infinity,
        ).simplify(),
      ).equals(IntegerNumber.two);
    });
  });

  group('Closed-form products', () {
    test('evaluates finite, factorial, exponential, and telescoping products', () {
      const k = Variable('k');
      const n = Variable('n');

      // Concrete products
      check(k.product('k', 1, 5)).equals(IntegerNumber.of(120));
      check(k.product('k', 5, 2)).equals(IntegerNumber.one);
      check(k.product('k', -2, 2)).equals(IntegerNumber.zero);
      check(k.product('k', -4, -2)).equals(IntegerNumber.of(-24));
      check((k + 2).product('k', -2, 2)).equals(IntegerNumber.zero);
      check((k + 2).product('k', -5, -3)).equals(IntegerNumber.of(-6));

      // Constant product: prod_{k=1..n} 2 = 2^n
      check(IntegerNumber.two.product('k', 1, n).toString()).equals('2 ^ n');

      // Factorial product: prod_{k=1..n} k = n!
      check(k.product('k', 1, n)).equals(Fn.factorial(n));

      // Shifted linear product: prod_{k=1..n} (k + 1) = (n + 1)!
      check((k + 1).product('k', 1, n).toString()).equals('(1 + n)!');

      // Exponential product: prod_{k=1..n} 2^k = 2^(n * (n + 1) / 2)
      final expProd = IntegerNumber.two.pow(k).product('k', 1, n);
      check(expProd.substitute('n', IntegerNumber.of(3)).simplify())
          .equals(IntegerNumber.of(64)); // 2^(1+2+3) = 64

      // Telescoping product: prod_{k=1..n} (k + 1) / k = n + 1
      check(((k + 1) / k).product('k', 1, n).toString()).equals('1 + n');

      // Telescoping product: prod_{k=2..n} (1 - 1 / k^2) = 1/2 * (1 + n) / n
      final sqTele = (IntegerNumber.one - IntegerNumber.one / (k * k)).product(
        'k',
        2,
        n,
      );
      check(sqTele.together().toString()).equals('1/2 * (1 + n) / n');

      // Higher-degree Gosper factorial: ((k^2 + 2*k + 1) * k!).sum('k', 1, n) = (n + 2) * (n + 1)! - 2
      final deg2Fact =
          ((k * k + IntegerNumber.two * k + IntegerNumber.one) *
                  Fn.factorial(k))
              .sum('k', 1, n);
      check(deg2Fact.substitute('n', IntegerNumber.of(3)).simplify())
          .equals(IntegerNumber.of(118));

      // Degree-2 factorial sum without closed-form Gosper certificate falls back to sum(...)
      final noGosperFact =
          ((k * k + IntegerNumber.two * k + IntegerNumber.two) *
                  Fn.factorial(k))
              .sum('k', 1, n);
      check(noGosperFact.toString())
          .equals('sum(k! * (2 + 2 * k + k ^ 2), k, 1, n)');

      // Repeated pole rational telescoping: 1/k^2 - 1/(k+1)^2
      final repTele =
          (IntegerNumber.one / Pow.of(k, IntegerNumber.two) -
                  IntegerNumber.one /
                      Pow.of(k + IntegerNumber.one, IntegerNumber.two))
              .sum('k', 1, n);
      check(repTele.substitute('n', IntegerNumber.of(3)).simplify())
          .equals(RationalNumber(15, 16));

      // Case 2 general telescoping where shifted term appears first
      final case2Tele = (-Fn.sin(k + IntegerNumber.one) + Fn.sin(k)).sum(
        'k',
        1,
        n,
      );
      check(case2Tele.substitute('n', IntegerNumber.of(2)).simplify()).equals(
        (Fn.sin(IntegerNumber.one) - Fn.sin(IntegerNumber.of(3))).simplify(),
      );

      // Reverse order general telescoping: -ln(k + 1) + ln(k)
      final revLogTele = (Fn.ln(k) - Fn.ln(k + IntegerNumber.two)).sum(
        'k',
        1,
        n,
      );
      check(revLogTele.substitute('n', IntegerNumber.of(3)).simplify()).equals(
        (Fn.ln(IntegerNumber.two) -
                Fn.ln(IntegerNumber.of(4)) -
                Fn.ln(IntegerNumber.of(5)))
            .simplify(),
      );

      // Power of product: (k^2).product('k', 1, n) = (n!)^2
      check((k * k).product('k', 1, n).toString()).equals('n! ^ 2');

      // Product of multiple factors and non-1 lower bound: (2 * (k + 1)).product('k', 2, n)
      final shiftedProd = (IntegerNumber.two * (k + IntegerNumber.one)).product(
        'k',
        2,
        n,
      );
      check(shiftedProd.substitute('n', IntegerNumber.of(4)).simplify())
          .equals(IntegerNumber.of(480)); // (2*3)*(2*4)*(2*5) = 6*8*10 = 480

      // Symbolic lower bound linear product via Gamma
      const a = Variable('a');
      check(k.product('k', a, n).toString()).equals('gamma(1 + n) / gamma(a)');

      // Scaled telescoping product: (2 * (k + 1) / (3 * k)).product('k', 1, n)
      final scaledTeleProd =
          (IntegerNumber.two *
                  (k + IntegerNumber.one) /
                  (IntegerNumber.of(3) * k))
              .product('k', 1, n);
      check(scaledTeleProd.substitute('n', IntegerNumber.of(3)).simplify())
          .equals(RationalNumber(32, 27));

      // Indefinite sum and bound types
      check(k.indefiniteSum('k').toString()).equals('-1/2 * k + 1/2 * k ^ 2');
      check(Fn.sin(k * k).indefiniteSum('k')).isNull;
      check(k.sum('k', BigInt.one, 'n').toString())
          .equals('1/2 * n + 1/2 * n ^ 2');
      check(k.sum('k', 1.5, 3.5)).equals(const RealNumber(7.5));
      check(() => k.sum('k', Object(), 5)).throws<ArgumentError>();

      // Infinite unevaluated sum fallback
      final infUneval = Fn.sin(k * k).sum('k', 1, Constant.infinity);
      check(infUneval.toString()).equals('sum(sin(k ^ 2), k, 1, infinity)');

      // Simplifying parsed Sum and Product
      check(Expr.parse('sum(k, k, 1, n)').simplify().toString())
          .equals('1/2 * n + 1/2 * n ^ 2');
      check(Expr.parse('product(k, k, 1, n)').simplify())
          .equals(Fn.factorial(n));
      check(Pow.of(Constant.e, Fn.sin(k * k)).product('k', 1, n))
          .isA<Product>();
    });

    test(
      'Sum and Product AST node scoping, substitution, traversal, and equality',
      () {
        const k = Variable('k');
        const n = Variable('n');
        const a = Variable('a');

        final s = Sum(a * k, 'k', IntegerNumber.one, n);
        check(s.freeVariables).unorderedEquals(['a', 'n']);
        check(s.dependsOn('k')).isFalse;
        check(s.dependsOn('a')).isTrue;
        check(s.dependsOn('n')).isTrue;
        check(s.substitute('k', IntegerNumber.two)).equals(s);
        check(s.substitute('a', IntegerNumber.two))
            .equals(Sum(IntegerNumber.two * k, 'k', IntegerNumber.one, n));
        check(s.mapChildren((c) => c)).equals(s);
        check(s.anyNode((c) => c == a)).isTrue;
        check(s.hashCode)
            .equals(Sum(a * k, 'k', IntegerNumber.one, n).hashCode);

        final p = Product(a + k, 'k', IntegerNumber.one, n);
        check(p.freeVariables).unorderedEquals(['a', 'n']);
        check(p.dependsOn('k')).isFalse;
        check(p.dependsOn('a')).isTrue;
        check(p.dependsOn('n')).isTrue;
        check(p.substitute('k', IntegerNumber.two)).equals(p);
        check(p.substitute('a', IntegerNumber.two))
            .equals(Product(IntegerNumber.two + k, 'k', IntegerNumber.one, n));
        check(p.mapChildren((c) => c)).equals(p);
        check(p.anyNode((c) => c == a)).isTrue;
        check(p.hashCode)
            .equals(Product(a + k, 'k', IntegerNumber.one, n).hashCode);
      },
    );
  });

  group('Famous infinite series and binomial sums', () {
    test(
      'evaluates Riemann zeta, odd zeta, Dirichlet eta, and beta series',
      () {
        // Basel problem and even zeta values:
        check(Expr.parse('sum(1 / n^2, n, 1, infinity)').simplify())
            .equals(Expr.parse('pi^2 / 6').simplify());
        check(Expr.parse('sum(1 / n^4, n, 1, infinity)').simplify())
            .equals(Expr.parse('pi^4 / 90').simplify());
        check(Expr.parse('sum(1 / n^6, n, 1, infinity)').simplify())
            .equals(Expr.parse('pi^6 / 945').simplify());

        // Shifted start index: sum_{n=2..inf} 1/n^2 = pi^2/6 - 1
        check(Expr.parse('sum(1 / n^2, n, 2, infinity)').simplify())
            .equals(Expr.parse('pi^2 / 6 - 1').simplify());
        check(Expr.parse('sum(1 / (n + 1)^2, n, 0, infinity)').simplify())
            .equals(Expr.parse('pi^2 / 6').simplify());

        // Odd zeta values: sum_{n=0..inf} 1/(2n+1)^2 = pi^2/8
        check(Expr.parse('sum(1 / (2*n + 1)^2, n, 0, infinity)').simplify())
            .equals(Expr.parse('pi^2 / 8').simplify());
        check(Expr.parse('sum(1 / (2*n - 1)^2, n, 1, infinity)').simplify())
            .equals(Expr.parse('pi^2 / 8').simplify());
        check(Expr.parse('sum(1 / (2*n + 1)^4, n, 0, infinity)').simplify())
            .equals(Expr.parse('pi^4 / 96').simplify());

        // Alternating zeta (Dirichlet eta): sum_{n=1..inf} (-1)^(n-1) / n^2 = pi^2 / 12
        check(Expr.parse('sum((-1)^(n - 1) / n^2, n, 1, infinity)').simplify())
            .equals(Expr.parse('pi^2 / 12').simplify());
        check(Expr.parse('sum((-1)^n / n^2, n, 1, infinity)').simplify())
            .equals(Expr.parse('-pi^2 / 12').simplify());
        check(Expr.parse('sum((-1)^(n - 1) / n^4, n, 1, infinity)').simplify())
            .equals(Expr.parse('7 * pi^4 / 720').simplify());

        // Madhava-Leibniz / Dirichlet beta series:
        check(Expr.parse('sum((-1)^n / (2*n + 1), n, 0, infinity)').simplify())
            .equals(Expr.parse('pi / 4').simplify());
        check(
          Expr.parse('sum((-1)^(n - 1) / (2*n - 1), n, 1, infinity)')
              .simplify(),
        ).equals(Expr.parse('pi / 4').simplify());
        check(Expr.parse('sum((-1)^n / (2*n - 1), n, 1, infinity)').simplify())
            .equals(Expr.parse('-pi / 4').simplify());
        check(Expr.parse('sum((-1)^n / (2*n - 1), n, 0, infinity)').simplify())
            .equals(Expr.parse('-1 - pi / 4').simplify());
        check(
          Expr.parse('sum((-1)^n / (2*n + 1)^3, n, 0, infinity)').simplify(),
        ).equals(Expr.parse('pi^3 / 32').simplify());

        // Harmonic series divergence:
        check(Expr.parse('sum(1 / n, n, 1, infinity)').simplify())
            .equals(Constant.infinity);
      },
    );

    test('evaluates alternating harmonic, Mercator, dilogarithm, and Gregory series', () {
      // Alternating harmonic series:
      check(Expr.parse('sum((-1)^(n - 1) / n, n, 1, infinity)').simplify())
          .equals(Fn.ln(IntegerNumber.two));
      check(Expr.parse('sum((-1)^n / n, n, 1, infinity)').simplify())
          .equals(-Fn.ln(IntegerNumber.two));
      check(Expr.parse('sum((-1)^n / (n + 1), n, 0, infinity)').simplify())
          .equals(Fn.ln(IntegerNumber.two));

      // Mercator / polylogarithm Li_1(r) = -ln(1 - r):
      check(Expr.parse('sum(1 / (2^n * n), n, 1, infinity)').simplify())
          .equals(Fn.ln(IntegerNumber.two));
      check(Expr.parse('sum(1 / (3^n * n), n, 1, infinity)').simplify())
          .equals(Expr.parse('ln(3 / 2)').simplify());
      check(
        Expr.parse('sum((-1)^(n - 1) / (2^n * n), n, 1, infinity)').simplify(),
      ).equals(Expr.parse('ln(3 / 2)').simplify());

      // Euler's dilogarithm Li_2(1/2) = pi^2/12 - ln(2)^2/2:
      check(Expr.parse('sum(1 / (2^n * n^2), n, 1, infinity)').simplify())
          .equals(Expr.parse('pi^2 / 12 - 1/2 * ln(2)^2').simplify());

      // Alternating geometric and polynomial-geometric series:
      check(Expr.parse('sum(1 / 2^n, n, 0, infinity)').simplify())
          .equals(IntegerNumber.two);
      check(Expr.parse('sum((-1)^n / 2^n, n, 0, infinity)').simplify())
          .equals(RationalNumber(2, 3));
      check(Expr.parse('sum(n / 2^n, n, 1, infinity)').simplify())
          .equals(IntegerNumber.two);
      check(Expr.parse('sum(n^2 / 2^n, n, 1, infinity)').simplify())
          .equals(IntegerNumber.of(6));

      // Gregory arctan / atanh series:
      check(
        Expr.parse('sum((-1)^n / ((2*n + 1) * 3^n), n, 0, infinity)')
            .simplify(),
      ).equals(Expr.parse('sqrt(3) * pi / 6').simplify());
    });

    test(
      'evaluates exponential, Bell-number, and trigonometric factorial series',
      () {
        // Exponential series sum_{n=0..inf} x^n / n! = e^x:
        check(Expr.parse('sum(1 / n!, n, 0, infinity)').simplify())
            .equals(Constant.e);
        check(Expr.parse('sum(1 / n!, n, 1, infinity)').simplify())
            .equals((Constant.e - IntegerNumber.one).simplify());
        check(Expr.parse('sum((-1)^n / n!, n, 0, infinity)').simplify())
            .equals(Pow.of(Constant.e, IntegerNumber.negativeOne));
        check(Expr.parse('sum(2^n / n!, n, 0, infinity)').simplify())
            .equals(Pow.of(Constant.e, IntegerNumber.two));
        check(Expr.parse('sum(x^n / n!, n, 0, infinity)').simplify())
            .equals(Pow.of(Constant.e, const Variable('x')));

        // Dobiński / polynomial-factorial series sum P(n) / n!:
        check(Expr.parse('sum(n / n!, n, 0, infinity)').simplify())
            .equals(Constant.e);
        check(Expr.parse('sum(n^2 / n!, n, 0, infinity)').simplify())
            .equals((IntegerNumber.two * Constant.e).simplify());
        check(Expr.parse('sum(n^3 / n!, n, 0, infinity)').simplify())
            .equals((IntegerNumber.of(5) * Constant.e).simplify());

        // Even/odd factorial series (cos, sin, cosh, sinh):
        check(Expr.parse('sum((-1)^n / (2*n)!, n, 0, infinity)').simplify())
            .equals(Fn.cos(IntegerNumber.one));
        check(Expr.parse('sum((-1)^n / (2*n + 1)!, n, 0, infinity)').simplify())
            .equals(Fn.sin(IntegerNumber.one));
        check(Expr.parse('sum(1 / (2*n)!, n, 0, infinity)').simplify())
            .equals(Fn.cosh(IntegerNumber.one));
        check(Expr.parse('sum(1 / (2*n + 1)!, n, 0, infinity)').simplify())
            .equals(Fn.sinh(IntegerNumber.one));

        // Parametric even/odd factorial series without spurious sqrt(x^2):
        check(
          Expr.parse('sum((-1)^n * x^(2*n + 1) / (2*n + 1)!, n, 0, infinity)')
              .simplify(),
        ).equals(Fn.sin(const Variable('x')));
        check(
          Expr.parse('sum((-1)^n * x^(2*n) / (2*n)!, n, 0, infinity)')
              .simplify(),
        ).equals(Fn.cos(const Variable('x')));
        check(
          Expr.parse('sum(x^(2*n + 1) / (2*n + 1)!, n, 0, infinity)')
              .simplify(),
        ).equals(Fn.sinh(const Variable('x')));
        check(Expr.parse('sum(x^(2*n) / (2*n)!, n, 0, infinity)').simplify())
            .equals(Fn.cosh(const Variable('x')));
      },
    );

    test('evaluates finite binomial sums', () {
      check(Expr.parse('sum(binomial(n, k), k, 0, n)').simplify())
          .equals(Expr.parse('2^n').simplify());
      check(Expr.parse('sum(binomial(n, k) * x^k, k, 0, n)').simplify())
          .equals(Expr.parse('(1 + x)^n').simplify());
      check(
        Expr.parse('sum(binomial(n, k) * x^k * y^(n - k), k, 0, n)').simplify(),
      ).equals(Expr.parse('(x + y)^n').simplify());
      check(Expr.parse('k * binomial(n, k)').sum('k', 0, const Variable('n')))
          .equals(Expr.parse('n * 2^(n - 1)').simplify());
      check(Expr.parse('k^2 * binomial(n, k)').sum('k', 0, const Variable('n')))
          .equals(Expr.parse('(n + n^2) * 2^(n - 2)').simplify());
      check(Expr.parse('binomial(k, 2)').sum('k', 2, const Variable('n')))
          .equals(Expr.parse('binomial(n + 1, 3)').simplify());
      check(
        Expr.parse('(-1)^k * binomial(n, k)').sum(
          'k',
          IntegerNumber.zero,
          const Variable('n'),
          assumptions: Assumptions.positive,
        ),
      ).equals(IntegerNumber.zero);
      check(
        Expr.parse('(-1)^k * k * binomial(5, k)')
            .sum('k', IntegerNumber.zero, IntegerNumber.of(5)),
      ).equals(IntegerNumber.zero);
      check(
        Expr.parse('binomial(n, k)^2')
            .sum('k', IntegerNumber.zero, const Variable('n')),
      ).equals(Expr.parse('binomial(2 * n, n)').simplify());
      check(
        Expr.parse('binomial(m, k) * binomial(n, r - k)')
            .sum('k', IntegerNumber.zero, const Variable('r')),
      ).equals(Expr.parse('binomial(m + n, r)').simplify());
    });
  });

  group('Famous infinite and sloped products', () {
    test('evaluates Wallis, Euler sine/cosine, Viète, and sloped products', () {
      // Infinite telescoping product: prod_{n=2..inf} (1 - 1/n^2) = 1/2
      check(Expr.parse('product(1 - 1 / n^2, n, 2, infinity)').simplify())
          .equals(FractionNumber.half);

      // Wallis product: prod_{n=1..inf} (4*n^2) / (4*n^2 - 1) = pi / 2
      check(
        Expr.parse('product((4 * n^2) / (4 * n^2 - 1), n, 1, infinity)')
            .simplify(),
      ).equals(Expr.parse('pi / 2').simplify());
      check(Expr.parse('product(1 - 1 / (4 * n^2), n, 1, infinity)').simplify())
          .equals(Expr.parse('2 / pi').simplify());

      // Euler's sine & hyperbolic sine infinite products:
      check(
        Expr.parse('product(1 - x^2 / (n^2 * pi^2), n, 1, infinity)')
            .simplify(),
      ).equals(Expr.parse('sin(x) / x').simplify());
      check(
        Expr.parse('product(1 + x^2 / (n^2 * pi^2), n, 1, infinity)')
            .simplify(),
      ).equals(Expr.parse('sinh(x) / x').simplify());
      check(Expr.parse('product(1 - x^2 / n^2, n, 1, infinity)').simplify())
          .equals(Expr.parse('sin(pi * x) / (pi * x)').simplify());

      // Euler's cosine infinite product:
      check(
        Expr.parse(
          'product(1 - 4 * x^2 / ((2*n - 1)^2 * pi^2), n, 1, infinity)',
        ).simplify(),
      ).equals(Expr.parse('cos(x)').simplify());

      // Viète / dyadic cosine infinite product:
      check(Expr.parse('product(cos(x / 2^n), n, 1, infinity)').simplify())
          .equals(Expr.parse('sin(x) / x').simplify());

      // Infinite exponential product: prod_{n=1..inf} 2^(1 / 2^n) = 2
      check(Expr.parse('product(2^(1 / 2^n), n, 1, infinity)').simplify())
          .equals(IntegerNumber.two);

      // Sloped linear finite product: prod_{k=1..n} (2*k) = 2^n * n!
      check(Expr.parse('product(2 * k, k, 1, n)').simplify())
          .equals(Expr.parse('2^n * n!').simplify());

      // Euler cosh infinite product and shifted start indices
      check(
        Expr.parse(
          'product(1 + 4 * x^2 / ((2*n - 1)^2 * pi^2), n, 1, infinity)',
        ).simplify(),
      ).equals(Expr.parse('cosh(x)').simplify());
      check(Expr.parse('sum((1/2)^n, n, 2, infinity)').simplify())
          .equals(FractionNumber.half);
      check(Expr.parse('sum(1 / (n * (n + 2)), n, 1, infinity)').simplify())
          .equals(RationalNumber.of(BigInt.from(3), BigInt.from(4)));

      // Binomial sums with shifts, cancellations, and constants
      check(Expr.parse('sum(2 * binomial(n, k), k, 0, n)').simplify())
          .equals(Expr.parse('2 * 2^n').simplify());
      check(
        Expr.parse(
          'sum(binomial(n, k) * x^(k + 1) * y^(n - k + 1) * z^(2 * k + 1), k, 0, n)',
        ).simplify(),
      ).isNotNull();
      check(
        Expr.parse('sum(binomial(3, k) * x^k * (-x)^(3 - k), k, 0, 3)')
            .simplify(),
      ).equals(IntegerNumber.zero);

      // Infinite series with constant factors, apart, additive terms, and shifted starts
      check(Expr.parse('sum(a / (n * (n + 2)), n, 1, infinity)').simplify())
          .equals(Expr.parse('3 * a / 4').simplify());
      check(Expr.parse('sum((1/2)^n + (1/3)^n, n, 0, infinity)').simplify())
          .equals(RationalNumber.of(BigInt.from(7), BigInt.from(2)));
      check(Expr.parse('sum(1 / n, n, 2, infinity)').simplify())
          .equals(Constant.infinity);
      check(Expr.parse('sum((1/4)^n / (2 * n + 1), n, 0, infinity)').simplify())
          .equals(Fn.ln(IntegerNumber.of(3)).simplify());
      check(Expr.parse('sum((2/9)^n / (2 * n + 1), n, 0, infinity)').simplify())
          .isNotNull();
      check(
        Expr.parse('sum((-2/9)^n / (2 * n + 1), n, 0, infinity)').simplify(),
      ).isNotNull();
      check(Expr.parse('sum(1 / (2 * n + 2)^2, n, 0, infinity)').simplify())
          .equals(Expr.parse('pi^2 / 24').simplify());
      check(Expr.parse('sum((0.5)^n, n, 0, infinity)').simplify())
          .equals(const RealNumber(2.0));
      check(Expr.parse('sum((1 / e)^n, n, 0, infinity)').simplify())
          .isNotNull();

      // Infinite products with powers, reciprocals, and shifted starts
      check(Expr.parse('product((1 - 1 / n^2)^2, n, 2, infinity)').simplify())
          .equals(FractionNumber.quarter);
      check(
        Expr.parse(
          'product(((2 * n - 1)^2 * pi^2) / ((2 * n - 1)^2 * pi^2 - 4 * x^2), n, 1, infinity)',
        ).simplify(),
      ).equals(Expr.parse('1 / cos(x)').simplify());
      check(Expr.parse('product(1 - x^2 / n^2, n, 2, infinity)').simplify())
          .equals(Expr.parse('sin(pi * x) / (pi * x * (1 - x^2))').simplify());
      check(
        Expr.parse(
          'product(1 - 4 * x^2 / ((2 * n + 1)^2 * pi^2), n, -1, infinity)',
        ).simplify(),
      ).isNotNull();

      // Infinite series with no finite partial sum (hitting _infiniteSeriesClosedForm & _infiniteProductClosedForm)
      check(Expr.parse('sum(a / n^2, n, 1, infinity)').simplify())
          .equals(Expr.parse('a * pi^2 / 6').simplify());
      check(Expr.parse('sum(1 / n^2 + 1 / n^4, n, 1, infinity)').simplify())
          .equals(Expr.parse('pi^2 / 6 + pi^4 / 90').simplify());
      check(
        Expr.parse(
          'sum((2 * n^2 + 2 * n + 1) / (n^2 * (n + 1)^2), n, 1, infinity)',
        ).simplify(),
      ).equals(Expr.parse('pi^2 / 3 - 1').simplify());
      check(Expr.parse('sum(1 / (-2 * n - 1)^2, n, 0, infinity)').simplify())
          .equals(Expr.parse('pi^2 / 8').simplify());
      check(Expr.parse('sum(1 / (1/2 * n + 1)^2, n, 0, infinity)').simplify())
          .isNotNull();
      check(Expr.parse('sum(1 / (2 * n + 1), n, 0, infinity)').simplify())
          .equals(Constant.infinity);
      check(Expr.parse('sum(1 / n^2 - 1 / (n + 1)^2, n, 1, m)').simplify())
          .isNotNull();
      check(Expr.parse('sum(sin(k) - sin(k + 1), k, 1, n)').simplify())
          .equals(Expr.parse('sin(1) - sin(n + 1)').simplify());
      check(Expr.parse('product((1 - x^2 / n^2)^2, n, 1, infinity)').simplify())
          .equals(Expr.parse('(sin(pi * x) / (pi * x))^2').simplify());
      check(Expr.parse('product(2^(1 / n^2), n, 1, infinity)').simplify())
          .equals(Expr.parse('2^(pi^2 / 6)').simplify());
    });

    test('evaluates two-pole Digamma and alternating infinite sums', () {
      check(
        Expr.parse('sum(1 / ((k + 1) * (k + 1/2)), k, 0, infinity)').simplify(),
      ).equals(Expr.parse('2 * (digamma(1) - digamma(1/2))').simplify());
      check(
        Expr.parse('sum(1 / (k + 1) - 1 / (k + 3/2), k, 0, infinity)')
            .simplify(),
      ).equals(Expr.parse('digamma(3/2) - digamma(1)').simplify());
      check(Expr.parse('sum((-1)^(k - 1) / k^2, k, 1, infinity)').simplify())
          .equals(Expr.parse('pi^2 / 12').simplify());
      check(Expr.parse('sum((-1)^k / (2*k + 1), k, 0, infinity)').simplify())
          .equals(Expr.parse('pi / 4').simplify());

      check(Expr.parse('product(2 * k, k, 1, n)').simplify())
          .equals(Expr.parse('2^n * n!').simplify());
      check(Expr.parse('product(0, k, 1, n)').simplify())
          .equals(IntegerNumber.zero);

      final rBound = Assumptions.none.withBounds(
        'r',
        lower: IntegerNumber.zero,
        upper: IntegerNumber.one,
        lowerInclusive: false,
        upperInclusive: false,
      );
      check(
        Expr.parse('sum(r^n / n, n, 1, infinity)')
            .simplify(assumptions: rBound),
      ).equals(Expr.parse('-ln(1 - r)').simplify(assumptions: rBound));
    });

    test('covers negative-exponent infinite sums, log sums, telescoping, and binomial edge cases', () {
      const k = Variable('k');
      const n = Variable('n');
      const r = Variable('r');

      final negExpPow = Sum(
        Pow.of(r, -k),
        'k',
        IntegerNumber.one,
        Constant.infinity,
      ).simplify();
      check(negExpPow).isA<Piecewise>();

      final oscPlusPow = Sum(
        (Pow.of(r, k + IntegerNumber.one) + IntegerNumber.one) *
                Fn.sin(k + IntegerNumber.one) -
            (Pow.of(r, k) + IntegerNumber.one) * Fn.sin(k),
        'k',
        IntegerNumber.zero,
        Constant.infinity,
      ).simplify();
      check(oscPlusPow).isA<Sum>();

      final oscInf = Sum(
        Fn.cos(k + IntegerNumber.one) - Fn.cos(k),
        'k',
        IntegerNumber.zero,
        Constant.infinity,
      ).simplify();
      check(oscInf).isA<Sum>();

      check(
        Sum(
          Fn.ln((k + IntegerNumber.one) / k),
          'k',
          IntegerNumber.one,
          n,
        ).simplify(),
      ).equals(Fn.ln(n + IntegerNumber.one).simplify());

      final shiftedRat = Expr.parse(
        'sum((2 * k + 1) / (k^2 * (k + 1)^2), k, 1, n)',
      ).simplify();
      check(shiftedRat.substitute('n', IntegerNumber.of(3)).simplify())
          .equals(RationalNumber(15, 16));

      check((Fn.sin(k + IntegerNumber.one) - Fn.sin(k)).sum('k', 1, n)).equals(
        (Fn.sin(n + IntegerNumber.one) - Fn.sin(IntegerNumber.one)).simplify(),
      );
      check((Fn.cos(k + IntegerNumber.two) - Fn.cos(k)).sum('k', 1, n)).equals(
        (Fn.cos(n + IntegerNumber.one) +
                Fn.cos(n + IntegerNumber.two) -
                Fn.cos(IntegerNumber.one) -
                Fn.cos(IntegerNumber.two))
            .simplify(),
      );
      check(
        (Pow.of(k + IntegerNumber.one, FractionNumber.half) -
                Pow.of(k, FractionNumber.half))
            .sum('k', 1, n),
      ).equals(
        (Pow.of(n + IntegerNumber.one, FractionNumber.half) - IntegerNumber.one)
            .simplify(),
      );
      check(
        (Fn.sin(IntegerNumber.of(5) - k) - Fn.sin(IntegerNumber.of(6) - k)).sum(
          'k',
          1,
          n,
        ),
      ).equals(
        (Fn.sin(IntegerNumber.of(5) - n) - Fn.sin(IntegerNumber.of(5)))
            .simplify(),
      );

      check(
        Fn.binomial(n, k).sum('k', IntegerNumber.one, n),
      ).equals((Pow.of(IntegerNumber.two, n) - IntegerNumber.one).simplify());

      check(
        (Fn.binomial(const Variable('a'), const Variable('r') - k) *
                Fn.binomial(const Variable('z'), k))
            .sum('k', IntegerNumber.zero, const Variable('r')),
      ).equals(
        Fn.binomial(
          const Variable('a') + const Variable('z'),
          const Variable('r'),
        ).simplify(),
      );

      final multiPolyBinom =
          ((k + IntegerNumber.one) *
                  (k + IntegerNumber.two) *
                  Fn.binomial(n, k))
              .sum('k', IntegerNumber.zero, n);
      check(multiPolyBinom.substitute('n', IntegerNumber.two).simplify())
          .equals(IntegerNumber.of(26));

      check(
        Expr.parse('(-1)^k * k * binomial(n, k)').sum(
          'k',
          IntegerNumber.zero,
          n,
          assumptions: Assumptions.none.withBounds(
            'n',
            lower: IntegerNumber.two,
          ),
        ),
      ).equals(IntegerNumber.zero);
    });

    test('covers Digamma constants, shifted factorials, even-root and unit-disk infinite series', () {
      const x = Variable('x');

      check(
        Expr.parse('sum(1 / ((k + 1.0) * (k + 0.5)), k, 0, infinity)')
            .simplify(),
      ).isNotNull();
      check(
        Expr.parse('sum(1 / (2 * (k + 1) * (k + 1/2)), k, 0, infinity)')
            .simplify(),
      ).equals(Expr.parse('digamma(1) - digamma(1/2)').simplify());
      check(
        Expr.parse('sum(1 / (a * (k + 1) * (k + 1/2)), k, 0, infinity)')
            .simplify(),
      ).equals(Expr.parse('2 / a * (digamma(1) - digamma(1/2))').simplify());
      check(
        Expr.parse(
          'sum(1 / (2 * (k + 1)) - 1 / (2 * (k + 3/2)), k, 0, infinity)',
        ).simplify(),
      ).equals(Expr.parse('1/2 * (digamma(3/2) - digamma(1))').simplify());

      check(Expr.parse('sum(1 / (k + 2)!, k, 0, infinity)').simplify())
          .equals((Constant.e - IntegerNumber.two).simplify());

      check(Expr.parse('sum(0^k / (2*k + 1)!, k, 0, infinity)').simplify())
          .equals(IntegerNumber.one);

      check(Expr.parse('sum(x^(4*k) / (2*k)!, k, 0, infinity)').simplify())
          .equals(Fn.cosh(x * x).simplify());
      check(
        Expr.parse('sum(4^k * x^(2*k) / (2*k)!, k, 0, infinity)').simplify(),
      ).equals(Fn.cosh(IntegerNumber.two * x).simplify());
      check(
        Expr.parse('sum(2^k * x^(4*k) / (2*k)!, k, 0, infinity)').simplify(),
      ).equals(
        Fn.cosh(Pow.of(IntegerNumber.two, FractionNumber.half) * x * x)
            .simplify(),
      );
      check(
        Expr.parse('sum(a^k * x^(2*k) / (2*k)!, k, 0, infinity)').simplify(),
      ).equals(
        Fn.cosh(Pow.of(const Variable('a'), FractionNumber.half) * x)
            .simplify(),
      );
      check(Expr.parse('sum(2^k / (2*k)!, k, 0, infinity)').simplify()).equals(
        Fn.cosh(Pow.of(IntegerNumber.two, FractionNumber.half)).simplify(),
      );

      check(Expr.parse('sum((-1)^k / (-2*k - 1), k, 0, infinity)').simplify())
          .equals((-Constant.pi / IntegerNumber.of(4)).simplify());

      check(Expr.parse('sum((0.5)^n / n, n, 1, infinity)').simplify())
          .equals((-Fn.ln(const RealNumber(0.5))).simplify());
      check(Expr.parse('sum(sin(1)^n / n, n, 1, infinity)').simplify()).equals(
        (-Fn.ln(IntegerNumber.one - Fn.sin(IntegerNumber.one))).simplify(),
      );
      check(
        Expr.parse('sum(lambertW(1)^n / n, n, 1, infinity)').simplify(),
      ).equals(
        (-Fn.ln(IntegerNumber.one - Fn.lambertW(IntegerNumber.one))).simplify(),
      );
      final tinyW = Fn.lambertW(RationalNumber(1, 1000000000000000));
      check(
        (Pow.of(tinyW, const Variable('n')) / const Variable('n')).sum(
          'n',
          IntegerNumber.one,
          Constant.infinity,
        ),
      ).equals((-Fn.ln(IntegerNumber.one - tinyW)).simplify());
    });
  });
}
