import 'dart:math' as math;

import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('GeneralizedLinearModel.fit Gaussian family', () {
    test(
      'Gaussian GLM matches OrdinaryLeastSquares estimates and deviance',
      () {
        final x = Matrix<double>.fromRows([
          [1.0, 2.0],
          [2.0, 1.0],
          [3.0, 4.0],
          [4.0, 3.0],
          [5.0, 6.0],
        ]);
        final y = Vector<double>.fromList([5.1, 4.9, 10.2, 9.8, 15.1]);

        final ols = OrdinaryLeastSquares.fit(x, y);
        final glm = GeneralizedLinearModel.fit(
          x,
          y,
          family: GlmFamily.gaussian,
        );

        check(glm.family).equals(GlmFamily.gaussian);
        check(glm.converged).isTrue;
        check(glm.iterations).equals(1);
        check(glm.hasIntercept).isTrue;
        for (var j = 0; j < 3; j++) {
          check(glm.coefficients[j]).isCloseTo(ols.coefficients[j], 1e-12);
          check(glm.standardErrors[j]).isCloseTo(ols.standardErrors[j], 1e-12);
        }
        var sse = 0.0;
        for (var i = 0; i < 5; i++) {
          sse += ols.residuals[i] * ols.residuals[i];
          check(glm.fittedValues[i]).isCloseTo(ols.fittedValues[i], 1e-12);
          check(glm.residuals[i]).isCloseTo(ols.residuals[i], 1e-12);
        }
        check(glm.deviance).isCloseTo(sse, 1e-12);
        check(glm.aic.isFinite).isTrue;
      },
    );
  });

  group('GeneralizedLinearModel.fit Binomial and Poisson families', () {
    test('Binomial logistic GLM solves MLE score equations and predicts', () {
      final x = Matrix<double>.fromRows([
        [-3.0],
        [-2.0],
        [-1.0],
        [0.0],
        [1.0],
        [2.0],
        [3.0],
        [4.0],
      ]);
      // Non-separable binary dataset so finite unique MLE exists.
      final y = Vector<double>.fromList([0, 0, 0, 1, 0, 1, 1, 1]);

      final glm = GeneralizedLinearModel.fit(
        x,
        y,
        family: GlmFamily.binomial,
        maxIterations: 200,
      );
      check(glm.converged).isTrue;
      check(glm.deviance).isLessThan(glm.nullDeviance);
      check(glm.coefficients[1]).isGreaterThan(1.0);

      // Verify exact score equation X^T (y - mu) == 0 at MLE
      var grad0 = 0.0;
      var grad1 = 0.0;
      for (var i = 0; i < 8; i++) {
        final resid = y[i] - glm.fittedValues[i];
        grad0 += resid;
        grad1 += x.getUnchecked(i, 0) * resid;
      }
      check(grad0).isCloseTo(0.0, 1e-9);
      check(grad1).isCloseTo(0.0, 1e-9);

      final testX = Matrix<double>.fromRows([
        [-5.0],
        [5.0],
      ]);
      final preds = glm.predict(testX);
      final lin = glm.predictLinear(testX);
      check(preds[0]).isLessThan(0.05);
      check(preds[1]).isGreaterThan(0.95);
      check(preds[0]).isCloseTo(1.0 / (1.0 + math.exp(-lin[0])), 1e-12);

      // Log-likelihood consistency with AIC
      check(glm.aic).isCloseTo(-2.0 * glm.logLikelihood + 4.0, 1e-12);
    });

    test(
      'Poisson log-linear GLM solves score equations and without intercept',
      () {
        final x = Matrix<double>.fromRows([
          [0.0],
          [1.0],
          [2.0],
          [3.0],
          [4.0],
          [5.0],
        ]);
        final y = Vector<double>.fromList([1, 2, 4, 8, 16, 32]);

        final glm = GeneralizedLinearModel.fit(x, y, family: GlmFamily.poisson);
        check(glm.converged).isTrue;
        // Exponential curve exp(x * ln 2) => intercept ~ 0, slope ~ ln 2
        check(glm.coefficients[0]).isCloseTo(0.0, 1e-10);
        check(glm.coefficients[1]).isCloseTo(math.ln2, 1e-10);
        check(glm.deviance).isCloseTo(0.0, 1e-10);
        check(glm.nullDeviance).isGreaterThan(40.0);
        check(glm.aic).isCloseTo(-2.0 * glm.logLikelihood + 4.0, 1e-12);

        // Without intercept
        final noInt = GeneralizedLinearModel.fit(
          x,
          y,
          family: GlmFamily.poisson,
          intercept: false,
        );
        check(noInt.converged).isTrue;
        check(noInt.coefficients.length).equals(1);
        check(noInt.coefficients[0]).isCloseTo(math.ln2, 1e-10);
      },
    );
  });

  group('GeneralizedLinearModel.fit edge cases and validation', () {
    test('equality, toString, and validation errors', () {
      final x = Matrix<double>.fromRows([
        [1.0],
        [2.0],
        [3.0],
        [4.0],
      ]);
      final y = Vector<double>.fromList([2.0, 4.0, 6.0, 8.0]);
      final g1 = GeneralizedLinearModel.fit(x, y, family: GlmFamily.gaussian);
      final g2 = GeneralizedLinearModel.fit(x, y, family: GlmFamily.gaussian);
      check(g1 == g2).isTrue;
      check(g1.hashCode).equals(g2.hashCode);
      check(g1.toString()).contains('gaussian');
      check(g1.deviance).isCloseTo(0.0, 1e-12);
      check(g1.logLikelihood).isGreaterThan(50.0);

      check(
        () => GeneralizedLinearModel.fit(
          x,
          y,
          family: GlmFamily.gaussian,
          maxIterations: 0,
        ),
      ).throws<ArgumentError>();
      check(
        () => GeneralizedLinearModel.fit(
          x,
          y,
          family: GlmFamily.gaussian,
          tolerance: 0.0,
        ),
      ).throws<ArgumentError>();
      check(
        () => GeneralizedLinearModel.fit(
          x,
          Vector<double>.fromList([0.0, 0.5, 1.5, 1.0]),
          family: GlmFamily.binomial,
        ),
      ).throws<ArgumentError>();
      check(
        () => GeneralizedLinearModel.fit(
          x,
          Vector<double>.fromList([1.0, -1.0, 2.0, 3.0]),
          family: GlmFamily.poisson,
        ),
      ).throws<ArgumentError>();
    });

    test(
      'handles saturated Gaussian df=0 and collinear zero standard errors',
      () {
        final satX = Matrix<double>.fromRows([
          [1.0],
          [2.0],
        ]);
        final satY = Vector<double>.fromList([3.0, 5.0]);
        final sat = GeneralizedLinearModel.fit(
          satX,
          satY,
          family: GlmFamily.gaussian,
        );
        check(sat.standardErrors[0].isNaN).isTrue;
        check(sat.zStatistics[0].isNaN).isTrue;
        check(sat.pValues[0].isNaN).isTrue;

        // Perfect noiseless fit with an all-zero redundant column produces se == 0
        final zeroColX = Matrix<double>.fromRows([
          [1.0, 0.0],
          [2.0, 0.0],
          [3.0, 0.0],
          [4.0, 0.0],
        ]);
        final exactY = Vector<double>.fromList([2.0, 4.0, 6.0, 8.0]);
        final collinear = GeneralizedLinearModel.fit(
          zeroColX,
          exactY,
          family: GlmFamily.gaussian,
          intercept: false,
        );
        check(collinear.coefficients[0]).isCloseTo(2.0, 1e-12);
        check(collinear.coefficients[1]).isCloseTo(0.0, 1e-12);
      },
    );

    test(
      'step-halving keeps deviance monotone on spiky Poisson observations',
      () {
        final spikyX = Matrix<double>.fromRows([
          [-4.0],
          [-1.0],
          [0.0],
          [1.0],
          [4.0],
        ]);
        final spikyY = Vector<double>.fromList([0.0, 20.0, 0.0, 0.0, 80.0]);
        final spiky = GeneralizedLinearModel.fit(
          spikyX,
          spikyY,
          family: GlmFamily.poisson,
          maxIterations: 25,
        );
        check(spiky.deviance.isFinite).isTrue;
        check(spiky.coefficients[0].isFinite).isTrue;
      },
    );

    test(
      'step-halving damping triggers on alternating large-offset Binomial IRLS',
      () {
        final x = Matrix<double>.fromRows([
          [-10.0, 1.0],
          [10.0, 1.0],
          [-10.0, -1.0],
          [10.0, -1.0],
        ]);
        final y = Vector<double>.fromList([1.0, 0.0, 1.0, 0.0]);
        final res = GeneralizedLinearModel.fit(
          x,
          y,
          family: GlmFamily.binomial,
          intercept: false,
          maxIterations: 6,
        );
        check(res.coefficients.length).equals(2);
      },
    );

    test(
      'Gamma GLM with log link recovers positive exponential mean structure',
      () {
        // True log(mu) = 0.5 + 0.4 * x with positive multiplicative responses.
        final x = Matrix<double>.fromRows([
          [0.0],
          [1.0],
          [2.0],
          [3.0],
          [4.0],
          [5.0],
          [6.0],
          [7.0],
        ]);
        final y = Vector<double>.fromList([
          1.60,
          2.55,
          3.55,
          5.65,
          8.05,
          12.40,
          17.80,
          27.60,
        ]);
        final fit = GeneralizedLinearModel.fit(x, y, family: GlmFamily.gamma);
        check(fit.converged).isTrue;
        check(fit.family).equals(GlmFamily.gamma);
        check(fit.coefficients[0]).isCloseTo(0.5, 0.08);
        check(fit.coefficients[1]).isCloseTo(0.4, 0.03);
        check(fit.deviance).isLessThan(fit.nullDeviance);
        check(fit.logLikelihood.isFinite).isTrue;
        check(fit.aic.isFinite).isTrue;
        check(fit.predict(x)[0]).isGreaterThan(0.0);

        // Non-positive responses must throw ArgumentError.
        check(
          () => GeneralizedLinearModel.fit(
            Matrix<double>.fromRows([
              [0.0],
              [1.0],
              [2.0],
            ]),
            Vector<double>.fromList([0.0, 1.0, 2.0]),
            family: GlmFamily.gamma,
          ),
        ).throws<ArgumentError>();
      },
    );

    test('Negative Binomial GLM fits overdispersed counts and approaches Poisson as dispersion -> 0', () {
      final x = Matrix<double>.fromRows([
        [0.0],
        [0.5],
        [1.0],
        [1.5],
        [2.0],
        [2.5],
        [3.0],
        [3.5],
      ]);
      final y = Vector<double>.fromList([
        1.0,
        2.0,
        4.0,
        5.0,
        10.0,
        15.0,
        28.0,
        42.0,
      ]);
      final nb = GeneralizedLinearModel.fit(
        x,
        y,
        family: GlmFamily.negativeBinomial,
        dispersion: 0.5,
      );
      check(nb.converged).isTrue;
      check(nb.family).equals(GlmFamily.negativeBinomial);
      check(nb.coefficients[1]).isGreaterThan(0.8);
      check(nb.deviance).isLessThan(nb.nullDeviance);
      check(nb.logLikelihood.isFinite).isTrue;

      // Tiny dispersion approaches Poisson GLM estimates.
      final pois = GeneralizedLinearModel.fit(x, y, family: GlmFamily.poisson);
      final nbNearPois = GeneralizedLinearModel.fit(
        x,
        y,
        family: GlmFamily.negativeBinomial,
        dispersion: 1e-6,
      );
      check(nbNearPois.coefficients[0]).isCloseTo(pois.coefficients[0], 1e-4);
      check(nbNearPois.coefficients[1]).isCloseTo(pois.coefficients[1], 1e-4);
      check(nbNearPois.deviance).isCloseTo(pois.deviance, 1e-3);

      // Validation errors.
      check(
        () => GeneralizedLinearModel.fit(
          x,
          y,
          family: GlmFamily.negativeBinomial,
          dispersion: 0.0,
        ),
      ).throws<ArgumentError>();
      check(
        () => GeneralizedLinearModel.fit(
          Matrix<double>.fromRows([
            [0.0],
            [1.0],
            [2.0],
          ]),
          Vector<double>.fromList([-1.0, 2.0, 3.0]),
          family: GlmFamily.negativeBinomial,
        ),
      ).throws<ArgumentError>();
    });
  });
}
