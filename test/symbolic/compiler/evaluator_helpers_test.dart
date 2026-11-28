import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/src/symbolic/compiler/bytecode.dart';
import 'package:data/src/symbolic/compiler/evaluator_helpers.dart';
import 'package:data/symbolic.dart';
import 'package:more/number.dart' show Complex;
import 'package:test/scaffolding.dart';

BytecodeEvaluator _compileInner(Expr expr) =>
    compileToBytecode(expr, const [], optimize: true, allowDynamicVars: true);

void main() {
  group('evalNodeReal', () {
    const x = Variable('x');
    const y = Variable('y');
    const k = Variable('k');

    test(
      'handles Integral warnings and Derivative with context and order <= 0',
      () {
        final singularIntegral = Integral(
          IntegerNumber.one / (x - const RealNumber(0.3)),
          'x',
          lower: IntegerNumber.zero,
          upper: IntegerNumber.one,
        );
        final intVal = evalNodeReal(singularIntegral, const {}, _compileInner);
        check(intVal.isFinite || intVal.isNaN).isTrue;

        final ctxDeriv = Derivative(x * y, 'x', point: IntegerNumber.two);
        check(evalNodeReal(ctxDeriv, const {'y': 3.0}, _compileInner))
            .isCloseTo(3.0, 1e-12);
      },
    );

    test(
      'handles Limit with extra context and Sum/Product symbolic bounds',
      () {
        final ctxLimit = Limit(Fn.sin(y * x) / x, 'x', IntegerNumber.zero);
        check(evalNodeReal(ctxLimit, const {'y': 3.0}, _compileInner))
            .isCloseTo(3.0, 1e-12);

        final nonIntSum = Sum(k, 'k', FractionNumber.half, IntegerNumber.of(3));
        check(evalNodeReal(nonIntSum, const {}, _compileInner)).isNaN;

        final infSum = Sum(
          y * Pow.of(FractionNumber.half, k),
          'k',
          IntegerNumber.one,
          Constant.infinity,
        );
        check(evalNodeReal(infSum, const {'y': 3.0}, _compileInner))
            .isCloseTo(3.0, 1e-12);

        final largeProd = Product(
          (k + IntegerNumber.one) / k,
          'k',
          IntegerNumber.one,
          IntegerNumber.of(200000),
        );
        check(evalNodeReal(largeProd, const {}, _compileInner))
            .isCloseTo(200001.0, 1e-9);

        // RootSum via evalNodeReal (real sum vs complex sum -> NaN) and realPow odd roots
        final realRootSum = RootSum(
          Pow.of(x, IntegerNumber.two) - IntegerNumber.two,
          'x',
          x * x,
        );
        check(evalNodeReal(realRootSum, const {}, _compileInner))
            .isCloseTo(4.0, 1e-12);
        final complexRootSum = RootSum(
          Pow.of(x, IntegerNumber.two) + IntegerNumber.one,
          'x',
          x * x + x,
        );
        // Sum of (r^2 + r) over ±i is -2 (real); use r + 2*i? Use non-symmetric body:
        final nonRealRootSum = RootSum(
          Pow.of(x, IntegerNumber.two) + IntegerNumber.one,
          'x',
          x + ComplexNumber.i,
        );
        check(evalNodeReal(nonRealRootSum, const {}, _compileInner)).isNaN;
        check(evalNodeReal(complexRootSum, const {}, _compileInner))
            .isCloseTo(-2.0, 1e-12);

        check(realPow(-8.0, 1 / 3, 1)).isCloseTo(-2.0, 1e-12);
        check(realPow(-8.0, 2 / 3, 2)).isCloseTo(4.0, 1e-12);
      },
    );
  });

  group('evalRootSumComplex', () {
    const x = Variable('x');
    const a = Variable('a');

    test(
      'handles degenerate leading terms and degree <= 2 complex polynomials',
      () {
        final degDrop = RootSum(a * x * x + x - IntegerNumber.one, 'x', x);
        check(
          evalRootSumComplex(degDrop, const {
            'a': Complex.zero,
          }, _compileInner).a,
        ).isCloseTo(1.0, 1e-12);

        final complexQuad = RootSum(
          x * x + ComplexNumber.i * x + IntegerNumber.one,
          'x',
          x,
        );
        final quadSum = evalRootSumComplex(
          complexQuad,
          const {},
          _compileInner,
        );
        check(quadSum.a).isCloseTo(0.0, 1e-12);
        check(quadSum.b).isCloseTo(-1.0, 1e-12);
      },
    );

    test(
      'finds roots of higher-degree complex polynomials and handles zero roots',
      () {
        // Zero roots reduce effective degree <= 2 inside _findComplexPolyRoots
        final deg3WithZeroRoots = RootSum(
          Pow.of(x, IntegerNumber.of(3)) +
              ComplexNumber.i * Pow.of(x, IntegerNumber.two),
          'x',
          x + IntegerNumber.one,
        );
        // Roots are 0, 0, -i -> sum(root + 1) = 3 - i
        final resZeroRoots = evalRootSumComplex(
          deg3WithZeroRoots,
          const {},
          _compileInner,
        );
        check(resZeroRoots.a).isCloseTo(3.0, 1e-12);
        check(resZeroRoots.b).isCloseTo(-1.0, 1e-12);

        // Degree 3 complex polynomial crafted so dp(zk) == 0.0 at initial iterate k = 0
        final zk = Complex(math.cos(0.137), math.sin(0.137));
        final a2 = zk * const Complex(-3.0);
        final a1 = -((zk * const Complex(2.0) + a2) * zk + (zk + a2) * zk);
        const a0 = Complex(0.0, 1.0);
        final critPoly =
            Pow.of(x, IntegerNumber.of(3)) +
            ComplexNumber(
                  RealNumber(a2.a.toDouble()),
                  RealNumber(a2.b.toDouble()),
                ) *
                Pow.of(x, IntegerNumber.two) +
            ComplexNumber(
                  RealNumber(a1.a.toDouble()),
                  RealNumber(a1.b.toDouble()),
                ) *
                x +
            ComplexNumber(
              RealNumber(a0.a.toDouble()),
              RealNumber(a0.b.toDouble()),
            );
        final critRootSum = RootSum(critPoly, 'x', x);
        final critSum = evalRootSumComplex(
          critRootSum,
          const {},
          _compileInner,
        );
        // Vieta sum of roots = -a2
        check(critSum.a).isCloseTo(-a2.a.toDouble(), 1e-10);
        check(critSum.b).isCloseTo(-a2.b.toDouble(), 1e-10);
      },
    );
  });
}
