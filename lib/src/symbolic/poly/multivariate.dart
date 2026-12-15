import 'dart:math' as math;

import 'package:collection/collection.dart' show ListEquality, MapEquality;

import '../algebra/simplify.dart';
import '../ast.dart';

/// Represents a monomial exponent vector over an ordered list of variables.
class Monomial {
  /// Creates a monomial from an ordered list of non-negative integer [exponents].
  new(List<int> exponents)
    : exponents = List.unmodifiable([
        for (final e in exponents)
          if (e >= 0)
            e
          else
            throw ArgumentError.value(
              exponents,
              'exponents',
              'Exponents must be non-negative integers.',
            ),
      ]),
      totalDegree = exponents.fold(0, (sum, e) => sum + e);

  /// Creates a zero monomial of degree 0 for [numVariables] variables.
  factory zero(int numVariables) => Monomial(List<int>.filled(numVariables, 0));

  /// The non-negative exponent vector for each variable.
  final List<int> exponents;

  /// The sum of exponents across all variables.
  final int totalDegree;

  /// The number of variables in this monomial.
  int get length => exponents.length;

  /// Returns the exponent of the variable at [index].
  int operator [](int index) => exponents[index];

  /// Whether all exponents are zero (degree 0).
  bool get isZero => totalDegree == 0;

  /// Multiplies this monomial with [other] by adding exponent vectors.
  Monomial operator *(Monomial other) {
    if (length != other.length) {
      throw ArgumentError(
        'Variable counts must match: $length != ${other.length}.',
      );
    }
    final result = List<int>.generate(
      length,
      (i) => exponents[i] + other.exponents[i],
    );
    return Monomial(result);
  }

  /// Returns `true` if this monomial divides [other] (all exponents `<=` other exponents).
  bool divides(Monomial other) {
    assert(length == other.length, 'Variable counts must match');
    for (var i = 0; i < length; i++) {
      if (exponents[i] > other.exponents[i]) return false;
    }
    return true;
  }

  /// Divides this monomial by [other], throwing [ArgumentError] if [other] does not divide this.
  Monomial divide(Monomial other) {
    assert(length == other.length, 'Variable counts must match');
    final result = List<int>.generate(length, (i) {
      final diff = exponents[i] - other.exponents[i];
      if (diff < 0) {
        throw ArgumentError('Monomial division yields negative exponent');
      }
      return diff;
    });
    return Monomial(result);
  }

  /// Computes the least common multiple of this monomial and [other] (element-wise maximum).
  Monomial lcm(Monomial other) {
    assert(length == other.length, 'Variable counts must match');
    final result = List<int>.generate(
      length,
      (i) => math.max(exponents[i], other.exponents[i]),
    );
    return Monomial(result);
  }

  /// Computes the greatest common divisor of this monomial and [other] (element-wise minimum).
  Monomial gcd(Monomial other) {
    assert(length == other.length, 'Variable counts must match');
    final result = List<int>.generate(
      length,
      (i) => math.min(exponents[i], other.exponents[i]),
    );
    return Monomial(result);
  }

  /// Returns `true` if this monomial shares no common variable factors with [other].
  bool isCoprime(Monomial other) {
    assert(length == other.length, 'Variable counts must match');
    for (var i = 0; i < length; i++) {
      if (exponents[i] > 0 && other.exponents[i] > 0) return false;
    }
    return true;
  }

  /// Returns `true` if only the variable at [varIndex] has a positive exponent.
  bool isPurePower(int varIndex) {
    if (exponents[varIndex] == 0) return false;
    for (var i = 0; i < length; i++) {
      if (i != varIndex && exponents[i] > 0) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Monomial &&
          totalDegree == other.totalDegree &&
          const ListEquality<int>().equals(exponents, other.exponents));

  @override
  late final int hashCode = Object.hash(totalDegree, Object.hashAll(exponents));

  @override
  String toString() => 'Monomial$exponents';
}

/// Monomial term ordering strategies.
enum MonomialOrder {
  /// Graded reverse lexicographical order (degree first, then reverse lex on ties).
  grevlex,

  /// Pure lexicographical order.
  lex;

  /// Compares monomials [a] and [b] according to this ordering.
  int compare(Monomial a, Monomial b) {
    assert(a.length == b.length, 'Variable counts must match');
    switch (this) {
      case MonomialOrder.grevlex:
        if (a.totalDegree != b.totalDegree) {
          return a.totalDegree.compareTo(b.totalDegree);
        }
        for (var i = a.length - 1; i >= 0; i--) {
          if (a.exponents[i] != b.exponents[i]) {
            return b.exponents[i].compareTo(a.exponents[i]);
          }
        }
        return 0;
      case MonomialOrder.lex:
        for (var i = 0; i < a.length; i++) {
          if (a.exponents[i] != b.exponents[i]) {
            return a.exponents[i].compareTo(b.exponents[i]);
          }
        }
        return 0;
    }
  }
}

/// Represents a polynomial in multiple variables with exact rational coefficients.
class MultivariatePolynomial {
  /// Creates a multivariate polynomial over [variables] with rational coefficient [terms] and optional [sugar] degree bound.
  new(List<String> variables, Map<Monomial, RationalNumber> terms, {int? sugar})
    : variables = List.unmodifiable(variables),
      terms = _cleanTerms(terms),
      sugar = sugar ?? _calcInitialSugar(terms) {
    if (this.variables.toSet().length != this.variables.length) {
      throw ArgumentError.value(
        variables,
        'variables',
        'Variable list must not contain duplicates.',
      );
    }
    if (this.terms.isNotEmpty) {
      final varCount = this.variables.length;
      if (!this.terms.keys.every((m) => m.length == varCount)) {
        throw ArgumentError(
          'Monomial variable length must match variables count ($varCount).',
        );
      }
    }
  }

  /// Creates the zero polynomial over [variables].
  factory zero(List<String> variables) =>
      MultivariatePolynomial(variables, const {});

  /// The ordered variable names defining the polynomial ring.
  final List<String> variables;

  /// The non-zero terms mapping each [Monomial] to its [RationalNumber] coefficient.
  final Map<Monomial, RationalNumber> terms;

  /// The sugar degree bound used by the Sugar selection strategy in Buchberger's algorithm.
  final int sugar;

  /// Whether this polynomial is identically zero.
  bool get isZero => terms.isEmpty;

  /// The number of variables in the polynomial ring.
  int get length => variables.length;

  /// The maximum total degree among all non-zero monomials, or 0 if zero.
  int get totalDegree => terms.isEmpty
      ? 0
      : terms.keys.fold(0, (max, m) => math.max(max, m.totalDegree));

  /// Returns the leading monomial under the specified monomial [order].
  Monomial leadingMonomial([MonomialOrder order = MonomialOrder.grevlex]) {
    if (terms.isEmpty) return Monomial.zero(variables.length);
    var lead = terms.keys.first;
    for (final m in terms.keys.skip(1)) {
      if (order.compare(m, lead) > 0) {
        lead = m;
      }
    }
    return lead;
  }

  /// Returns the leading coefficient under the specified monomial [order].
  RationalNumber leadingCoefficient([
    MonomialOrder order = MonomialOrder.grevlex,
  ]) {
    if (terms.isEmpty) return IntegerNumber.zero;
    final lm = leadingMonomial(order);
    return terms[lm] ?? IntegerNumber.zero;
  }

  /// Returns the leading term pair (monomial, coefficient) under [order].
  (Monomial, RationalNumber) leadingTerm([
    MonomialOrder order = MonomialOrder.grevlex,
  ]) {
    final lm = leadingMonomial(order);
    return (lm, terms[lm] ?? IntegerNumber.zero);
  }

  /// Adds [other] polynomial to this polynomial.
  MultivariatePolynomial operator +(MultivariatePolynomial other) {
    _checkSameVariables(other);
    final newTerms = Map<Monomial, RationalNumber>.of(terms);
    for (final MapEntry(:key, :value) in other.terms.entries) {
      final cur = newTerms[key] ?? IntegerNumber.zero;
      final sum = cur.addRational(value);
      if (sum.isZero) {
        newTerms.remove(key);
      } else {
        newTerms[key] = sum;
      }
    }
    return MultivariatePolynomial(
      variables,
      newTerms,
      sugar: math.max(sugar, other.sugar),
    );
  }

  /// Subtracts [other] polynomial from this polynomial.
  MultivariatePolynomial operator -(MultivariatePolynomial other) {
    _checkSameVariables(other);
    final newTerms = Map<Monomial, RationalNumber>.of(terms);
    for (final MapEntry(:key, :value) in other.terms.entries) {
      final cur = newTerms[key] ?? IntegerNumber.zero;
      final diff = cur.subRational(value);
      if (diff.isZero) {
        newTerms.remove(key);
      } else {
        newTerms[key] = diff;
      }
    }
    return MultivariatePolynomial(
      variables,
      newTerms,
      sugar: math.max(sugar, other.sugar),
    );
  }

  /// Scales all coefficients of this polynomial by [scalar].
  MultivariatePolynomial scale(RationalNumber scalar, {int? newSugar}) {
    if (scalar.isZero || terms.isEmpty) {
      return MultivariatePolynomial.zero(variables);
    }
    final newTerms = <Monomial, RationalNumber>{
      for (final MapEntry(:key, :value) in terms.entries)
        key: value.mulRational(scalar),
    };
    return MultivariatePolynomial(
      variables,
      newTerms,
      sugar: newSugar ?? sugar,
    );
  }

  /// Multiplies this polynomial by a single monomial term [monomial] * [coeff].
  MultivariatePolynomial multiplyMonomial(
    Monomial monomial,
    RationalNumber coeff, {
    int? newSugar,
  }) {
    if (coeff.isZero || terms.isEmpty) {
      return MultivariatePolynomial.zero(variables);
    }
    final newTerms = <Monomial, RationalNumber>{
      for (final MapEntry(:key, :value) in terms.entries)
        key * monomial: value.mulRational(coeff),
    };
    return MultivariatePolynomial(
      variables,
      newTerms,
      sugar: newSugar ?? (sugar + monomial.totalDegree),
    );
  }

  /// Multiplies this polynomial by [other] polynomial.
  MultivariatePolynomial operator *(MultivariatePolynomial other) {
    _checkSameVariables(other);
    if (isZero || other.isZero) {
      return MultivariatePolynomial.zero(variables);
    }
    final newTerms = <Monomial, RationalNumber>{};
    for (final MapEntry(key: m1, value: c1) in terms.entries) {
      for (final MapEntry(key: m2, value: c2) in other.terms.entries) {
        final m = m1 * m2;
        final c = (newTerms[m] ?? IntegerNumber.zero).addRational(
          c1.mulRational(c2),
        );
        if (c.isZero) {
          newTerms.remove(m);
        } else {
          newTerms[m] = c;
        }
      }
    }
    return MultivariatePolynomial(
      variables,
      newTerms,
      sugar: sugar + other.sugar,
    );
  }

  /// Returns a monic scalar multiple of this polynomial (leading coefficient 1) under [order].
  MultivariatePolynomial monic([MonomialOrder order = MonomialOrder.grevlex]) {
    if (isZero) return this;
    final lc = leadingCoefficient(order);
    if (lc.isOne) return this;
    return scale(lc.reciprocal(), newSugar: sugar);
  }

  /// Reduces this polynomial against a collection of [divisors].
  MultivariatePolynomial reduce(
    List<MultivariatePolynomial> divisors, {
    MonomialOrder order = MonomialOrder.grevlex,
  }) {
    for (final d in divisors) {
      _checkSameVariables(d);
    }
    if (isZero) return this;
    final divisorInfo =
        <({MultivariatePolynomial poly, Monomial lm, RationalNumber lc})>[];
    for (final d in divisors) {
      if (d.isZero) continue;
      final (lm, lc) = d.leadingTerm(order);
      divisorInfo.add((poly: d, lm: lm, lc: lc));
    }
    if (divisorInfo.isEmpty) return this;

    final working = Map<Monomial, RationalNumber>.of(terms);
    final remainderTerms = <Monomial, RationalNumber>{};
    var currentSugar = sugar;

    while (working.isNotEmpty) {
      var lmP = working.keys.first;
      for (final m in working.keys.skip(1)) {
        if (order.compare(m, lmP) > 0) {
          lmP = m;
        }
      }
      final lcP = working[lmP];
      if (lcP == null || lcP.isZero) {
        working.remove(lmP); // coverage:ignore-line
        continue;
      }

      var reduced = false;
      for (final (:poly, lm: lmG, lc: lcG) in divisorInfo) {
        if (lmG.divides(lmP)) {
          final quotM = lmP.divide(lmG);
          final quotC = lcP.divRational(lcG);
          for (final MapEntry(key: gm, value: gc) in poly.terms.entries) {
            final targetM = gm * quotM;
            final delta = gc.mulRational(quotC);
            final cur = working[targetM] ?? IntegerNumber.zero;
            final diff = cur.subRational(delta);
            if (diff.isZero) {
              working.remove(targetM);
            } else {
              working[targetM] = diff;
            }
          }
          currentSugar = math.max(currentSugar, poly.sugar + quotM.totalDegree);
          reduced = true;
          break;
        }
      }
      if (!reduced) {
        remainderTerms[lmP] = lcP;
        working.remove(lmP);
      }
    }

    return MultivariatePolynomial(
      variables,
      remainderTerms,
      sugar: currentSugar,
    );
  }

  /// Divides this polynomial exactly by [divisor], returning the quotient if
  /// [divisor] divides this polynomial with zero remainder, or `null`
  /// otherwise.
  MultivariatePolynomial? tryDivideExact(
    MultivariatePolynomial divisor, {
    MonomialOrder order = MonomialOrder.grevlex,
  }) {
    _checkSameVariables(divisor);
    if (divisor.isZero) return null;
    if (isZero) return this;
    if (divisor.terms.length == 1) {
      final entry = divisor.terms.entries.first;
      final dMon = entry.key;
      final dCoeff = entry.value;
      final quot = <Monomial, RationalNumber>{};
      for (final MapEntry(key: m, value: c) in terms.entries) {
        if (!dMon.divides(m)) return null;
        quot[m.divide(dMon)] = c.divRational(dCoeff);
      }
      return MultivariatePolynomial(variables, quot);
    }

    final (lmG, lcG) = divisor.leadingTerm(order);
    final working = Map<Monomial, RationalNumber>.of(terms);
    final quot = <Monomial, RationalNumber>{};

    while (working.isNotEmpty) {
      var lmP = working.keys.first;
      for (final m in working.keys.skip(1)) {
        if (order.compare(m, lmP) > 0) {
          lmP = m;
        }
      }
      final lcP = working[lmP]!;
      if (!lmG.divides(lmP)) return null;
      final quotM = lmP.divide(lmG);
      final quotC = lcP.divRational(lcG);
      quot[quotM] = quotC;

      for (final MapEntry(key: gm, value: gc) in divisor.terms.entries) {
        final targetM = gm * quotM;
        final delta = gc.mulRational(quotC);
        final cur = working[targetM] ?? IntegerNumber.zero;
        final diff = cur.subRational(delta);
        if (diff.isZero) {
          working.remove(targetM);
        } else {
          working[targetM] = diff;
        }
      }
    }

    return MultivariatePolynomial(variables, quot);
  }

  /// Computes the S-polynomial `S(f, g)` between two polynomials.
  static MultivariatePolynomial sPolynomial(
    MultivariatePolynomial f,
    MultivariatePolynomial g, {
    MonomialOrder order = MonomialOrder.grevlex,
  }) {
    f._checkSameVariables(g);
    if (f.isZero || g.isZero) {
      return MultivariatePolynomial.zero(f.variables);
    }
    final (lmF, lcF) = f.leadingTerm(order);
    final (lmG, lcG) = g.leadingTerm(order);
    final m = lmF.lcm(lmG);
    final u = m.divide(lmF);
    final v = m.divide(lmG);

    final termF = f.multiplyMonomial(u, lcF.reciprocal());
    final termG = g.multiplyMonomial(v, lcG.reciprocal());
    final sSugar = math.max(f.sugar + u.totalDegree, g.sugar + v.totalDegree);

    final sPoly = termF - termG;
    return MultivariatePolynomial(f.variables, sPoly.terms, sugar: sSugar);
  }

  /// Attempts to parse a symbolic [Expr] into a [MultivariatePolynomial] in
  /// [variables], returning `null` if [expr] is not a rational-coefficient
  /// polynomial in [variables].
  static MultivariatePolynomial? tryFromExpr(
    Expr expr,
    List<String> variables,
  ) => _parseFromExpr(expr, variables, throwOnError: false);

  /// Parses a symbolic [Expr] into a [MultivariatePolynomial] in [variables].
  static MultivariatePolynomial fromExpr(Expr expr, List<String> variables) =>
      _parseFromExpr(expr, variables, throwOnError: true)!;

  static MultivariatePolynomial? _parseFromExpr(
    Expr expr,
    List<String> variables, {
    required bool throwOnError,
  }) {
    final varIndex = <String, int>{
      for (var i = 0; i < variables.length; i++) variables[i]: i,
    };

    Never fail(String message) => throw ArgumentError(message);

    // Validate the AST structurally before multiplying or expanding powers,
    // avoiding exponential blowup on non-polynomial expressions.
    bool validate(Expr node) => switch (node) {
      RationalNumber() => true,
      Variable(:final name) =>
        varIndex.containsKey(name)
            ? true
            : (throwOnError
                  ? fail(
                      'Unknown variable "$name" in polynomial expression "$expr"',
                    )
                  : false),
      Add(:final terms) => terms.every(validate),
      Mul(:final factors) => factors.every(validate),
      Pow(:final base, exponent: IntegerNumber(asInt: final exp?))
          when exp >= 0 =>
        validate(base),
      Pow(:final base, exponent: IntegerNumber(asInt: final exp?))
          when exp < 0 && base.freeVariables.isEmpty =>
        validate(base),
      _ =>
        throwOnError
            ? fail(
                'Expression "$expr" is not a polynomial with rational '
                'coefficients in $variables (unsupported subexpression: $node)',
              )
            : false,
    };

    if (!validate(expr)) return null;

    final zeroMon = Monomial.zero(variables.length);
    final onePoly = MultivariatePolynomial(variables, {
      zeroMon: IntegerNumber.one,
    });

    MultivariatePolynomial? build(Expr node) {
      switch (node) {
        case RationalNumber():
          return node.isZero
              ? MultivariatePolynomial.zero(variables)
              : MultivariatePolynomial(variables, {zeroMon: node});
        case Variable(:final name):
          final exps = List<int>.filled(variables.length, 0);
          exps[varIndex[name]!] = 1;
          return MultivariatePolynomial(variables, {
            Monomial(exps): IntegerNumber.one,
          });
        case Add(:final terms):
          var acc = MultivariatePolynomial.zero(variables);
          for (final term in terms) {
            final built = build(term);
            if (built == null) return null;
            acc = acc + built;
          }
          return acc;
        case Mul(:final factors):
          var acc = onePoly;
          for (final factor in factors) {
            final built = build(factor);
            if (built == null) return null;
            acc = acc * built;
            if (acc.isZero) return acc;
          }
          return acc;
        case Pow(:final base, exponent: IntegerNumber(asInt: final exp?)):
          final basePoly = build(base);
          if (basePoly == null) return null;
          if (exp == 0) return onePoly;
          if (exp < 0) {
            final c = basePoly.terms[zeroMon];
            if (c == null || c.isZero || basePoly.terms.length != 1) {
              if (throwOnError) {
                fail(
                  'Expression "$expr" is not a polynomial with rational '
                  'coefficients in $variables (division by zero or non-constant '
                  'denominator: $node)',
                );
              }
              return null;
            }
            var factor = c.reciprocal();
            var result = IntegerNumber.one as RationalNumber;
            var e = -exp;
            while (e > 0) {
              if (e.isOdd) result = result.mulRational(factor);
              e >>= 1;
              if (e > 0) factor = factor.mulRational(factor);
            }
            return MultivariatePolynomial(variables, {zeroMon: result});
          }
          var result = onePoly;
          var factor = basePoly;
          var e = exp;
          while (e > 0) {
            if (e.isOdd) result = result * factor;
            e >>= 1;
            if (e > 0) factor = factor * factor;
          }
          return result;
        default:
          return null;
      }
    }

    return build(expr);
  }

  /// Converts this multivariate polynomial back into a symbolic [Expr].
  Expr toExpr() {
    if (isZero) return IntegerNumber.zero;
    final sortedMonomials = terms.keys.toList()
      ..sort((a, b) => MonomialOrder.grevlex.compare(a, b));

    final termExprs = <Expr>[];
    for (final m in sortedMonomials) {
      final coeff = terms[m];
      if (coeff == null) continue;
      final factors = <Expr>[
        if (!coeff.isOne || m.isZero) coeff,
        for (var i = 0; i < variables.length; i++)
          if (m.exponents[i] == 1)
            Variable(variables[i])
          else if (m.exponents[i] > 1)
            Pow.of(Variable(variables[i]), IntegerNumber.of(m.exponents[i])),
      ];
      final termExpr = switch (factors) {
        [final single] => single,
        _ => Mul.of(factors).simplify(),
      };
      termExprs.add(termExpr);
    }
    return switch (termExprs) {
      [] => IntegerNumber.zero,
      [final single] => single,
      _ => Add.of(termExprs).simplify(),
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MultivariatePolynomial &&
          const ListEquality<String>().equals(variables, other.variables) &&
          const MapEquality<Monomial, RationalNumber>().equals(
            terms,
            other.terms,
          ));

  @override
  int get hashCode => Object.hash(
    Object.hashAll(variables),
    Object.hashAllUnordered(
      terms.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );

  @override
  String toString() => toExpr().toString();

  void _checkSameVariables(MultivariatePolynomial other) {
    if (!const ListEquality<String>().equals(variables, other.variables)) {
      throw ArgumentError('Polynomials must share the same variable ordering.');
    }
  }

  static Map<Monomial, RationalNumber> _cleanTerms(
    Map<Monomial, RationalNumber> map,
  ) {
    final res = <Monomial, RationalNumber>{};
    for (final MapEntry(:key, :value) in map.entries) {
      if (!value.isZero) {
        res[key] = value;
      }
    }
    return Map.unmodifiable(res);
  }

  static int _calcInitialSugar(Map<Monomial, RationalNumber> terms) {
    var maxDeg = 0;
    for (final MapEntry(key: m, value: c) in terms.entries) {
      if (!c.isZero && m.totalDegree > maxDeg) {
        maxDeg = m.totalDegree;
      }
    }
    return maxDeg;
  }
}
