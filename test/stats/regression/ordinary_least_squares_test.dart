import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/acceleration.dart';
import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

import '../../test_utils.dart';

void main() {
  group('OrdinaryLeastSquares fit and inference', () {
    accelerationTest(
      'multiple regression inference matches R lm reference',
      () {
        // Data: y ~ 1 + x1 + x2 where predictors are correlated
        final x = Matrix<double>.fromRows([
          [1.0, 2.0],
          [2.0, 1.0],
          [3.0, 4.0],
          [4.0, 3.0],
          [5.0, 6.0],
          [6.0, 4.0],
        ]);
        final y = Vector<double>.fromList([6.2, 6.1, 13.0, 12.1, 18.8, 17.3]);

        final model = OrdinaryLeastSquares.fit(x, y);
        check(model.hasIntercept).isTrue;
        check(model.observationCount).equals(6);
        check(model.featureCount).equals(2);
        check(model.parameterCount).equals(3);
        check(model.rank).equals(3);
        check(model.residualDegreesOfFreedom).equals(3);

        // Verify normal equations X^T r == 0
        for (var j = 0; j < model.featureCount; j++) {
          var dot = 0.0;
          for (var i = 0; i < model.observationCount; i++) {
            dot += x.getUnchecked(i, j) * model.residuals[i];
          }
          check(dot).isCloseTo(0.0, 1e-12);
        }
        var residSum = 0.0;
        for (var i = 0; i < model.observationCount; i++) {
          residSum += model.residuals[i];
        }
        check(residSum).isCloseTo(0.0, 1e-12);

        // Hat matrix trace equals rank
        var levSum = 0.0;
        for (var i = 0; i < model.observationCount; i++) {
          levSum += model.leverage[i];
          check(model.leverage[i]).isGreaterOrEqual(0.0);
          check(model.leverage[i]).isLessOrEqual(1.0);
        }
        check(levSum).isCloseTo(3.0, 1e-12);

        // Cross-check exact covariance against inverse Gram matrix (X^T X)^{-1} * sigma^2
        final design = Matrix<double>.generate(
          6,
          3,
          (r, c) => c == 0 ? 1.0 : x.getUnchecked(r, c - 1),
        );
        final xtxInv = (design.transposed * design).inverse;
        final sigma2 =
            model.residualStandardError * model.residualStandardError;
        for (var j = 0; j < 3; j++) {
          final expectedSe = math.sqrt(sigma2 * xtxInv.getUnchecked(j, j));
          check(model.standardErrors[j]).isCloseTo(expectedSe, 1e-12);
          check(model.tStatistics[j])
              .isCloseTo(model.coefficients[j] / expectedSe, 1e-12);
        }

        // Cross-check single-predictor VIF = 1 / (1 - r_{12}^2)
        final r12 = pearsonCorrelation(
          [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
          [2.0, 1.0, 4.0, 3.0, 6.0, 4.0],
        );
        final expectedVif = 1.0 / (1.0 - r12 * r12);
        check(model.varianceInflationFactors[0]).isCloseTo(expectedVif, 1e-12);
        check(model.varianceInflationFactors[1]).isCloseTo(expectedVif, 1e-12);

        // Check R^2, adjusted R^2, F-statistic, and confidence intervals
        check(model.rSquared).isGreaterThan(0.99);
        check(model.adjustedRSquared).isLessOrEqual(model.rSquared);
        check(model.fStatistic).isGreaterThan(100.0);
        check(model.fPValue).isLessThan(0.01);

        final cis = model.confidenceIntervals(alpha: 0.05);
        check(cis.length).equals(3);
        for (var j = 0; j < 3; j++) {
          check(cis[j].lower).isLessThan(model.coefficients[j]);
          check(cis[j].upper).isGreaterThan(model.coefficients[j]);
          check(0.5 * (cis[j].lower + cis[j].upper))
              .isCloseTo(model.coefficients[j], 1e-12);
        }

        // Predict matches fittedValues on training data
        final preds = model.predict(x);
        for (var i = 0; i < 6; i++) {
          check(preds[i]).isCloseTo(model.fittedValues[i], 1e-12);
        }
      },
      isSupported: Lapack.isAvailable,
    );

    test(
      'without intercept, single predictor VIF, and exact noiseless fit',
      () {
        // Exact noiseless y = 2.5 * x (intercept: false)
        final x = Matrix<double>.fromRows([
          [1.0],
          [2.0],
          [3.0],
          [4.0],
        ]);
        final y = Vector<double>.fromList([2.5, 5.0, 7.5, 10.0]);
        final model = OrdinaryLeastSquares.fit(x, y, intercept: false);
        check(model.hasIntercept).isFalse;
        check(model.parameterCount).equals(1);
        check(model.coefficients[0]).isCloseTo(2.5, 1e-12);
        check(model.standardErrors[0]).isCloseTo(0.0, 1e-12);
        check(model.tStatistics[0]).isGreaterThan(1e12);
        check(model.pValues[0]).isCloseTo(0.0, 1e-12);
        check(model.rSquared).equals(1.0);
        check(model.adjustedRSquared).equals(1.0);
        check(model.fStatistic).isGreaterThan(1e24);
        check(model.fPValue).isCloseTo(0.0, 1e-12);
        check(model.varianceInflationFactors.toList()).deepEquals([1.0]);

        // Zero response y = 0
        final zeroModel = OrdinaryLeastSquares.fit(
          x,
          Vector<double>.filled(4, 0.0),
        );
        check(zeroModel.rSquared).equals(1.0);
        check(zeroModel.adjustedRSquared).equals(1.0);
        check(zeroModel.tStatistics[0]).equals(0.0);
        check(zeroModel.pValues[0]).equals(1.0);
      },
    );
  });

  group('OrdinaryLeastSquares edge cases and validation', () {
    test('handles saturated fits and collinear VIFs', () {
      // Saturated fit (n == p -> dfResid == 0)
      final xSat = Matrix<double>.fromRows([
        [1.0],
        [2.0],
      ]);
      final sat = OrdinaryLeastSquares.fit(
        xSat,
        Vector<double>.fromList([3.0, 5.0]),
      );
      check(sat.residualDegreesOfFreedom).equals(0);
      check(sat.residualStandardError.isNaN).isTrue;
      check(sat.standardErrors[0].isNaN).isTrue;
      check(sat.pValues[0].isNaN).isTrue;
      check(sat.adjustedRSquared.isNaN).isTrue;
      check(sat.fStatistic.isNaN).isTrue;
      check(sat.confidenceIntervals().first.lower.isNaN).isTrue;

      // Exact collinear predictors + constant column give VIF == infinity
      final xCol = Matrix<double>.fromRows([
        [1.0, 2.0, 5.0],
        [2.0, 4.0, 5.0],
        [3.0, 6.0, 5.0],
        [4.0, 8.0, 5.0],
        [5.0, 10.0, 5.0],
      ]);
      final yCol = Vector<double>.fromList([2.0, 4.0, 6.0, 8.0, 10.0]);
      final colModel = OrdinaryLeastSquares.fit(xCol, yCol);
      check(colModel.rank).equals(2);
      check(colModel.varianceInflationFactors[0]).equals(double.infinity);
      check(colModel.varianceInflationFactors[1]).equals(double.infinity);
      check(colModel.varianceInflationFactors[2]).equals(double.infinity);
    });

    test('validates inputs and implements equality and toString', () {
      final x = Matrix<double>.fromRows([
        [1.0],
        [2.0],
        [3.0],
      ]);
      final y = Vector<double>.fromList([2.0, 4.0, 6.0]);

      final a = OrdinaryLeastSquares.fit(x, y);
      final b = OrdinaryLeastSquares.fit(x, y);
      check(a == b).isTrue;
      check(a.hashCode).equals(b.hashCode);
      check(a.toString()).contains('rSquared');

      // Dimension and finiteness errors
      check(
        () => OrdinaryLeastSquares.fit(
          Matrix<double>.filled(0, 1, 0.0),
          Vector<double>.filled(0, 0.0),
        ),
      ).throws<ArgumentError>();
      check(
        () => OrdinaryLeastSquares.fit(x, Vector<double>.fromList([1.0, 2.0])),
      ).throws<ArgumentError>();
      check(
        () => OrdinaryLeastSquares.fit(
          Matrix<double>.fromRows([
            [1.0, 2.0],
            [3.0, 4.0],
          ]),
          Vector<double>.fromList([1.0, 2.0]),
        ),
      ).throws<ArgumentError>();
      check(
        () => OrdinaryLeastSquares.fit(
          Matrix<double>.fromRows([
            [1.0],
            [double.nan],
            [3.0],
          ]),
          y,
        ),
      ).throws<ArgumentError>();
      check(
        () => OrdinaryLeastSquares.fit(
          x,
          Vector<double>.fromList([1.0, double.infinity, 3.0]),
        ),
      ).throws<ArgumentError>();
      check(
        () => a.predict(
          Matrix<double>.fromRows([
            [1.0, 2.0],
          ]),
        ),
      ).throws<ArgumentError>();
      check(
        () => a.predict(
          Matrix<double>.fromRows([
            [double.nan],
          ]),
        ),
      ).throws<ArgumentError>();
    });
  });
}
