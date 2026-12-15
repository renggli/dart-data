import 'package:checks/checks.dart';
import 'package:data/src/symbolic/calculus/series_functions.dart';
import 'package:data/symbolic.dart';
import 'package:test/scaffolding.dart';

void main() {
  const x = Variable('x');

  group('Trigonometric and hyperbolic power series', () {
    test('expands sin and cos around 0 and non-zero point', () {
      final sc0 = expandSinCos(x, 'x', IntegerNumber.zero, 6);
      check(sc0.sin.coefficients[1]).equals(IntegerNumber.one);
      check(sc0.sin.coefficients[3]).equals(RationalNumber(-1, 6));
      check(sc0.sin.coefficients[5]).equals(RationalNumber(1, 120));
      check(sc0.cos.coefficients[0]).equals(IntegerNumber.one);
      check(sc0.cos.coefficients[2]).equals(RationalNumber(-1, 2));
      check(sc0.cos.coefficients[4]).equals(RationalNumber(1, 24));

      final sinAtPiHalf = expandSin(x, 'x', Constant.pi / IntegerNumber.two, 3);
      check(sinAtPiHalf.coefficients[0]).equals(IntegerNumber.one);
      check(sinAtPiHalf.coefficients[2]).equals(RationalNumber(-1, 2));
    });

    test('expands sinh and cosh around 0', () {
      final sh = expandSinh(x, 'x', IntegerNumber.zero, 4);
      final ch = expandCosh(x, 'x', IntegerNumber.zero, 4);
      check(sh.coefficients[1]).equals(IntegerNumber.one);
      check(sh.coefficients[3]).equals(RationalNumber(1, 6));
      check(ch.coefficients[0]).equals(IntegerNumber.one);
      check(ch.coefficients[2]).equals(FractionNumber.half);
    });
  });

  group('Inverse trig and special function power series', () {
    test('expands atan and asin around 0', () {
      final at = expandAtan(x, 'x', IntegerNumber.zero, 6);
      check(at.coefficients[1]).equals(IntegerNumber.one);
      check(at.coefficients[3]).equals(RationalNumber(-1, 3));
      check(at.coefficients[5]).equals(RationalNumber(1, 5));

      final as = expandAsin(x, 'x', IntegerNumber.zero, 6);
      check(as.coefficients[1]).equals(IntegerNumber.one);
      check(as.coefficients[3]).equals(RationalNumber(1, 6));
      check(as.coefficients[5]).equals(RationalNumber(3, 40));
    });

    test('throws UnsupportedError on pole in inner argument', () {
      check(() => expandSin(IntegerNumber.one / x, 'x', IntegerNumber.zero, 4))
          .throws<UnsupportedError>();
      check(() => expandAtan(IntegerNumber.one / x, 'x', IntegerNumber.zero, 4))
          .throws<UnsupportedError>();
    });
  });
}
