import 'package:checks/checks.dart';
import 'package:data/symbolic.dart';
import 'package:more/feature.dart' show isJavaScript;
import 'package:more/number.dart' show Complex, Fraction;
import 'package:test/scaffolding.dart';

void main() {
  group('RationalNumber, IntegerNumber, and FractionNumber', () {
    test('canonical construction, reduction, and queries', () {
      final zero = RationalNumber(0);
      check(zero).isA<IntegerNumber>();
      check(zero.isZero).isTrue;
      check(zero.isOne).isFalse;
      check(zero.isNegativeOne).isFalse;
      check(zero.isInteger).isTrue;
      check(zero).equals(IntegerNumber.zero);
      check(zero.sign).equals(0);
      check(zero.abs()).equals(IntegerNumber.zero);

      final reduced = RationalNumber(6, 3);
      check(reduced).isA<IntegerNumber>();
      check(reduced).equals(IntegerNumber.two);
      check(reduced.asInt).equals(2);
      check(reduced.toInt()).equals(2);
      check(reduced.reciprocal()).equals(FractionNumber.half);

      final negDenom = RationalNumber(2, -4);
      check(negDenom).isA<FractionNumber>();
      check(negDenom).equals(FractionNumber.negativeHalf);
      check(negDenom.numerator).equals(BigInt.from(-1));
      check(negDenom.denominator).equals(BigInt.two);
      check(negDenom.isNegative).isTrue;
      check(negDenom.isInteger).isFalse;
      check(negDenom.asInt).isNull;
      check(negDenom.abs()).equals(FractionNumber.half);
      check(negDenom.neg()).equals(FractionNumber.half);
      check(RationalNumber(7, 2).toInt()).equals(3);
      check(FractionNumber.third.toDouble()).isCloseTo(1.0 / 3.0, 1e-15);
      check(FractionNumber.quarter.toDouble()).equals(0.25);
      check(FractionNumber.half.hashCode).equals(RationalNumber(1, 2).hashCode);

      check(zero.freeVariables).isEmpty;
      check(zero.dependsOn('x')).isFalse;
      check(zero.substitute('x', IntegerNumber.one)).equals(zero);
      check(zero.mapChildren((e) => IntegerNumber.one)).equals(zero);
      check(zero.anyNode((e) => e == zero)).isTrue;
    });

    test('BigInt transparent handling in IntegerNumber', () {
      final big = BigInt.two.pow(100) + BigInt.one;
      final expr = IntegerNumber(big);
      check(expr.value.isValidInt).isFalse;
      check(expr.asInt).isNull;
      check(expr.value).equals(big);

      final quotient = expr / expr;
      check(quotient).equals(IntegerNumber.one);
      check((quotient as IntegerNumber).value.isValidInt).isTrue;
    });

    test('RationalNumber construction with values exceeding 2^53 and 2^64', () {
      final bigNum = BigInt.one << 70;
      final bigDen = BigInt.one << 69;
      final rat = RationalNumber.of(bigNum, bigDen);
      check(rat).equals(IntegerNumber.two);

      final frac = RationalNumber.fromFraction(Fraction(3, 9));
      check(frac).equals(FractionNumber.third);

      if (!isJavaScript) {
        const int60 = 1 << 60;
        const int59 = 1 << 59;
        final ratMachine = RationalNumber(int60, int59);
        check(ratMachine).equals(IntegerNumber.two);
      }
    });
  });

  group('RealNumber and ComplexNumber', () {
    test('RealNumber properties, normalization, and non-finite mapping', () {
      const negZero = RealNumber(-0.0);
      check(negZero.isZero).isTrue;
      check(negZero.isOne).isFalse;
      check(negZero.isNegativeOne).isFalse;
      check(negZero.isNegative).isFalse;
      check(negZero.sign).equals(0);

      check(RealNumber.one.isOne).isTrue;
      check(RealNumber.one.sign).equals(1);
      check(RealNumber.negativeOne.isNegativeOne).isTrue;
      check(RealNumber.negativeOne.isNegative).isTrue;
      check(RealNumber.negativeOne.sign).equals(-1);
      check(RealNumber.negativeOne.abs()).equals(RealNumber.one);
      check(RealNumber.one.conjugate).equals(RealNumber.one);
      check(RealNumber.one.toComplex()).equals(Complex.one);
      check(RealNumber.one.evaluate()).equals(1.0);
      check(RealNumber.one.hashCode).equals(const RealNumber(1.0).hashCode);

      check(RealNumber.fromDouble(-0.0)).equals(RealNumber.zero);
      check(RealNumber.fromDouble(double.infinity)).equals(Constant.infinity);
      check(RealNumber.fromDouble(double.negativeInfinity))
          .equals(-Constant.infinity);
      check(RealNumber.fromDouble(double.nan)).equals(Constant.undefined);
    });

    test('RealNumeric compareTo across rational and real types', () {
      check(RationalNumber(1, 3).compareTo(RationalNumber(1, 2))).isLessThan(0);
      check(const RealNumber(1.5).compareTo(const RealNumber(2.5)))
          .isLessThan(0);
      check(IntegerNumber.one.compareTo(const RealNumber(2.0))).isLessThan(0);
      check(FractionNumber.half.compareTo(const RealNumber(0.5))).equals(0);
      check(const RealNumber(0.5).compareTo(FractionNumber.half)).equals(0);
    });

    test('ComplexNumber properties, demotion, and real-domain errors', () {
      final demoted = ComplexNumber.of(IntegerNumber.two, IntegerNumber.zero);
      check(demoted).isA<IntegerNumber>();
      check(demoted).equals(IntegerNumber.two);

      // ComplexNumber.of matches RealNumber precision across components
      final realIm = ComplexNumber.of(IntegerNumber.two, const RealNumber(3.0));
      check(realIm).isA<ComplexNumber>();
      check((realIm as ComplexNumber).real).equals(const RealNumber(2.0));
      check(realIm.imaginary).equals(const RealNumber(3.0));

      final realRe = ComplexNumber.of(
        const RealNumber(2.0),
        IntegerNumber.of(3),
      );
      check(realRe).isA<ComplexNumber>();
      check((realRe as ComplexNumber).real).equals(const RealNumber(2.0));
      check(realRe.imaginary).equals(const RealNumber(3.0));

      check(() => ComplexNumber(IntegerNumber.two, IntegerNumber.zero))
          .throws<AssertionError>();
      check(() => ComplexNumber(IntegerNumber.two, RealNumber.zero))
          .throws<AssertionError>();

      final gaussian = ComplexNumber.of(
        IntegerNumber.of(3),
        RationalNumber(-1, 2),
      );
      check(gaussian).isA<ComplexNumber>();
      final c = gaussian as ComplexNumber;
      check(c.isReal).isFalse;
      check(c.isZero).isFalse;
      check(c.isOne).isFalse;
      check(c.isNegativeOne).isFalse;
      check(c.isPureImaginary).isFalse;
      check(ComplexNumber.i.isPureImaginary).isTrue;
      check(c.value).equals(const Complex(3.0, -0.5));
      check(c.real).equals(IntegerNumber.of(3));
      check(c.imaginary).equals(FractionNumber.negativeHalf);
      check(c.conjugate.imaginary).equals(FractionNumber.half);
      check(c.neg())
          .equals(ComplexNumber(IntegerNumber.of(-3), FractionNumber.half));
      check(c.hashCode).equals(
        ComplexNumber(
          IntegerNumber.of(3),
          FractionNumber.negativeHalf,
        ).hashCode,
      );
      check(c.toDouble).throws<UnsupportedError>();
      check(c.evaluate).throws<UnsupportedError>();
    });
  });

  group('Number arithmetic and exponentiation', () {
    test('exact and contagious Number arithmetic and division by zero', () {
      final a = RationalNumber(1, 3);
      final b = RationalNumber(1, 6);
      check(a.add(b)).equals(FractionNumber.half);
      check(a.sub(b)).equals(RationalNumber(1, 6));
      check(a.mul(IntegerNumber.of(3))).equals(IntegerNumber.one);
      check(a.div(b)).equals(IntegerNumber.two);
      check(a.addRational(b)).equals(FractionNumber.half);
      check(a.subRational(b)).equals(RationalNumber(1, 6));
      check(a.mulRational(b)).equals(RationalNumber(1, 18));
      check(a.divRational(b)).equals(IntegerNumber.two);

      check(IntegerNumber.zero.mul(const RealNumber(2.5)))
          .equals(RealNumber.zero);
      check(const RealNumber(2.5).mul(IntegerNumber.zero))
          .equals(RealNumber.zero);
      check(IntegerNumber.zero.div(const RealNumber(2.5)))
          .equals(RealNumber.zero);
      check(const RealNumber(6.0).div(const RealNumber(2.0)))
          .equals(const RealNumber(3.0));

      final c = a.add(const RealNumber(0.5));
      check(c).isA<RealNumber>();
      check((c as RealNumber).value).isCloseTo(5.0 / 6.0, 1e-15);

      final z1 = ComplexNumber(IntegerNumber.of(1), IntegerNumber.of(2));
      final z2 = ComplexNumber(IntegerNumber.of(2), IntegerNumber.of(-4));
      check(z1.add(z2))
          .equals(ComplexNumber(IntegerNumber.of(3), IntegerNumber.of(-2)));
      check(
        z1.sub(z2),
      ).equals(ComplexNumber(IntegerNumber.negativeOne, IntegerNumber.of(6)));
      final prod = z1.mul(z2);
      check(prod).isA<IntegerNumber>();
      check(prod).equals(IntegerNumber.of(10));
      check(z1.div(z2))
          .equals(ComplexNumber(RationalNumber(-3, 10), RationalNumber(2, 5)));

      check(() => a.div(IntegerNumber.zero)).throws<UnsupportedError>();
      final tinyComplex = ComplexNumber(
        RealNumber.zero,
        const RealNumber(1e-200),
      );
      check(IntegerNumber.one.div(tinyComplex))
          .equals(ComplexNumber(RealNumber.zero, const RealNumber(-1e200)));
      check(tinyComplex.div(tinyComplex)).equals(RealNumber.one);
    });

    test(
      'powNumber across rational, fractional root, complex, and real cases',
      () {
        check(IntegerNumber.zero.powNumber(IntegerNumber.zero))
            .equals(IntegerNumber.one);
        check(IntegerNumber.zero.powNumber(IntegerNumber.two))
            .equals(IntegerNumber.zero);
        check(() => IntegerNumber.zero.powNumber(IntegerNumber.negativeOne))
            .throws<UnsupportedError>();
        check(IntegerNumber.one.powNumber(IntegerNumber.of(5000)))
            .equals(IntegerNumber.one);
        check(IntegerNumber.negativeOne.powNumber(IntegerNumber.two))
            .equals(IntegerNumber.one);
        check(IntegerNumber.negativeOne.powNumber(IntegerNumber.of(3)))
            .equals(IntegerNumber.negativeOne);
        check(RationalNumber(2, 3).powNumber(IntegerNumber.of(3)))
            .equals(RationalNumber(8, 27));
        check(IntegerNumber.two.powNumber(IntegerNumber.of(70000))).isNull;

        check(IntegerNumber.zero.powNumber(FractionNumber.half))
            .equals(IntegerNumber.zero);
        check(() => IntegerNumber.zero.powNumber(FractionNumber.negativeHalf))
            .throws<UnsupportedError>();
        check(IntegerNumber.one.powNumber(FractionNumber.third))
            .equals(IntegerNumber.one);
        check(IntegerNumber.of(-4).powNumber(FractionNumber.half)).isNull;
        check(RationalNumber(8, 27).powNumber(RationalNumber(2, 3)))
            .equals(RationalNumber(4, 9));
        check(IntegerNumber.two.powNumber(FractionNumber.half)).isNull;
        check(IntegerNumber.of(4).powNumber(RationalNumber(1, 100))).isNull;

        // Large BigInt exact integer roots exceeding 2^53 and 2^64
        final big120 = BigInt.one << 120;
        final big60 = BigInt.one << 60;
        check(IntegerNumber(big120).powNumber(FractionNumber.half))
            .equals(IntegerNumber(big60));
        check(Pow.of(IntegerNumber(big120), FractionNumber.half).simplify())
            .equals(IntegerNumber(big60));

        final cubeRoot = BigInt.one << 30;
        final big90 = (BigInt.one << 30).pow(3);
        check(IntegerNumber(big90).powNumber(FractionNumber.third))
            .equals(IntegerNumber(cubeRoot));

        // Inexact BigInt roots return null
        check(
          IntegerNumber((BigInt.one << 120) + BigInt.one)
              .powNumber(FractionNumber.half),
        ).isNull;

        check(ComplexNumber.i.powNumber(IntegerNumber.zero))
            .equals(IntegerNumber.one);
        check(ComplexNumber.i.powNumber(IntegerNumber.one))
            .equals(ComplexNumber.i);
        check(ComplexNumber.i.powNumber(IntegerNumber.two))
            .equals(IntegerNumber.negativeOne);
        check(ComplexNumber.i.powNumber(IntegerNumber.of(3)))
            .equals(ComplexNumber.negativeI);
        check(ComplexNumber.i.powNumber(IntegerNumber.of(4)))
            .equals(IntegerNumber.one);
        check(ComplexNumber.negativeI.powNumber(IntegerNumber.two))
            .equals(IntegerNumber.negativeOne);
        check(ComplexNumber.negativeI.powNumber(IntegerNumber.of(3)))
            .equals(ComplexNumber.i);

        final twoI = ComplexNumber(IntegerNumber.zero, IntegerNumber.two);
        check(twoI.powNumber(IntegerNumber.of(3)))
            .equals(ComplexNumber(IntegerNumber.zero, IntegerNumber.of(-8)));
        check(twoI.powNumber(IntegerNumber.of(70000))).isNull;

        final onePlusI = ComplexNumber(IntegerNumber.one, IntegerNumber.one);
        check(
          onePlusI.powNumber(const RealNumber(2.0)),
        ).equals(ComplexNumber(const RealNumber(0.0), const RealNumber(2.0)));
        check(onePlusI.powNumber(IntegerNumber.of(-2))).equals(
          ComplexNumber(IntegerNumber.zero, FractionNumber.negativeHalf),
        );
        check(onePlusI.powNumber(IntegerNumber.of(2000))).isNull;
        check(onePlusI.powNumber(const RealNumber(1.5))).isNull;

        check(RealNumber.zero.powNumber(RealNumber.zero))
            .equals(const RealNumber(1.0));
        check(RealNumber.zero.powNumber(const RealNumber(2.5)))
            .equals(RealNumber.zero);
        check(IntegerNumber.zero.powNumber(const RealNumber(2.5)))
            .equals(RealNumber.zero);
        check(() => RealNumber.zero.powNumber(const RealNumber(-1.5)))
            .throws<UnsupportedError>();
        check(RealNumber.one.powNumber(const RealNumber(2.5)))
            .equals(const RealNumber(1.0));
        check(const RealNumber(-2.0).powNumber(const RealNumber(1.5))).isNull;
        check(const RealNumber(4.0).powNumber(const RealNumber(0.5)))
            .equals(const RealNumber(2.0));
        check(const RealNumber(1e200).powNumber(const RealNumber(10.0))).isNull;
        check(IntegerNumber.two.powNumber(ComplexNumber.i)).isNull;
        check(ComplexNumber.of(IntegerNumber.of(3), const RealNumber(0.0)))
            .equals(const RealNumber(3.0));
      },
    );
    test('compareTo handles overflowed RationalNumber vs RealNumber', () {
      final huge = IntegerNumber(BigInt.one << 1024);
      const finite = RealNumber(1e300);
      check(huge.compareTo(finite)).isGreaterThan(0);
      check(finite.compareTo(huge)).isLessThan(0);
      check(huge.neg().compareTo(const RealNumber(-1e300))).isLessThan(0);
      check(const RealNumber(-1e300).compareTo(huge.neg())).isGreaterThan(0);
    });

    test(
      'compareTo performs exact IEEE-754 comparison for >53-bit rationals',
      () {
        final bigPlusOne = IntegerNumber(BigInt.parse('9007199254740993'));
        const exactDouble = RealNumber(9007199254740992.0);
        check(bigPlusOne.compareTo(exactDouble)).equals(1);
        check(exactDouble.compareTo(bigPlusOne)).equals(-1);
        check(IntegerNumber.one.compareTo(RealNumber.one)).equals(0);
        check(RealNumber.one.compareTo(IntegerNumber.one)).equals(0);
        check(IntegerNumber.zero.compareTo(RealNumber.zero)).equals(0);
      },
    );

    test('validates division/overflow errors, safe-int bounds, and large rationals', () {
      check(() => ComplexNumber.i.div(IntegerNumber.zero))
          .throws<UnsupportedError>();
      check(() => ComplexNumber.i.div(const RealNumber(1e-309)))
          .throws<UnsupportedError>();
      check(() => IntegerNumber.one.div(IntegerNumber.zero))
          .throws<UnsupportedError>();
      check(() => RationalNumber.of(BigInt.one, BigInt.zero))
          .throws<UnsupportedError>();
      check(() => IntegerNumber.zero.powNumber(IntegerNumber.negativeOne))
          .throws<UnsupportedError>();
      check(() => const RealNumber(1e308).add(const RealNumber(1e308)))
          .throws<UnsupportedError>();
      check(() => const RealNumber(1e308).mul(const RealNumber(10.0)))
          .throws<UnsupportedError>();
      check(() => const RealNumber(1e308).div(const RealNumber(1e-10)))
          .throws<UnsupportedError>();
      check(() => Number.bigIntPow(BigInt.two, -1)).throws<ArgumentError>();

      check(IntegerNumber.of(7).isPrime).isTrue;
      check(FractionNumber.half.isPrime).isFalse;
      final hugeFrac = RationalNumber.of(
        BigInt.two.pow(1100),
        BigInt.from(3).pow(680),
      );
      check(hugeFrac.toDouble()).isGreaterThan(0.0);
      check(hugeFrac.reciprocal().isZero).isFalse;

      check(
        ComplexNumber(
          RealNumber.zero,
          const RealNumber(2.0),
        ).powNumber(IntegerNumber.two),
      ).equals(const RealNumber(-4.0));
      check(() => RationalNumber(1, 0)).throws<UnsupportedError>();
      check(RationalNumber.of(BigInt.from(5))).equals(IntegerNumber.of(5));
      check(() => IntegerNumber(BigInt.one << 60).toInt()).throws<StateError>();
      check(() => FractionNumber(BigInt.one << 60, BigInt.from(3)).toInt())
          .throws<StateError>();
      check(IntegerNumber(-(BigInt.one << 60)).reciprocal())
          .equals(FractionNumber(-BigInt.one, BigInt.one << 60));
      check(() => IntegerNumber.zero.powInteger(-1)).throws<UnsupportedError>();
      check(IntegerNumber.zero.powInteger(2)).equals(IntegerNumber.zero);
      if (!isJavaScript) {
        const int60 = 1 << 60;
        check(IntegerNumber.of(int60).value).equals(BigInt.one << 60);
      }
      check(FractionNumber(BigInt.one << 60, BigInt.from(3)).toDouble())
          .isGreaterThan(0.0);
    });
  });
}
