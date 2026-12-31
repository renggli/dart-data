import 'package:checks/checks.dart';
import 'package:data/linear.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('fitRidge L2 regression', () {
    test(
      'alpha == 0 recovers OLS and larger alpha monotonically shrinks norm',
      () {
        final x = Matrix<double>.fromRows([
          [1.0, 0.5],
          [2.0, 1.2],
          [3.0, 2.1],
          [4.0, 2.9],
          [5.0, 4.2],
          [6.0, 4.8],
        ]);
        final y = Vector<double>.fromList([3.2, 5.1, 7.9, 9.8, 13.1, 14.9]);

        final ols = OrdinaryLeastSquares.fit(x, y);
        final ridge0 = RegularizedRegression.fitRidge(x, y, alpha: 0.0);
        check(ridge0.intercept).isCloseTo(ols.coefficients[0], 1e-11);
        check(ridge0.coefficients[0]).isCloseTo(ols.coefficients[1], 1e-11);
        check(ridge0.coefficients[1]).isCloseTo(ols.coefficients[2], 1e-11);
        check(ridge0.rSquared).isCloseTo(ols.rSquared, 1e-12);
        check(ridge0.converged).isTrue;

        final ridge1 = RegularizedRegression.fitRidge(x, y, alpha: 5.0);
        final ridge10 = RegularizedRegression.fitRidge(x, y, alpha: 50.0);
        double normSq(Vector<double> v) => v[0] * v[0] + v[1] * v[1];
        check(normSq(ridge1.coefficients))
            .isLessThan(normSq(ridge0.coefficients));
        check(normSq(ridge10.coefficients))
            .isLessThan(normSq(ridge1.coefficients));

        final preds = ridge1.predict(x);
        for (var i = 0; i < 6; i++) {
          check(preds[i]).isCloseTo(ridge1.fittedValues[i], 1e-12);
        }
      },
    );

    test('standardize and k-fold cross-validation select optimal penalty', () {
      // Exact linear relationship y = 1 + 2*x1 (zero noise) prefers small alpha
      final x = Matrix<double>.fromRows([
        [1.0, 100.0],
        [2.0, 200.0],
        [3.0, 150.0],
        [4.0, 250.0],
        [5.0, 300.0],
        [6.0, 350.0],
      ]);
      final y = Vector<double>.fromList([3.0, 5.0, 7.0, 9.0, 11.0, 13.0]);

      final cvModel = RegularizedRegression.fitRidge(
        x,
        y,
        alphas: const [100.0, 10.0, 1e-6],
        crossValidationFolds: 3,
        standardize: true,
      );
      check(cvModel.alpha).equals(1e-6);
      check(cvModel.crossValidationScores).isNotNull().length.equals(3);
      check(cvModel.crossValidationMse).isNotNull().isLessThan(1e-8);
      check(cvModel.intercept).isCloseTo(1.0, 1e-4);
      check(cvModel.coefficients[0]).isCloseTo(2.0, 1e-4);
      check(cvModel.coefficients[1]).isCloseTo(0.0, 1e-4);

      // Without intercept
      final noInt = RegularizedRegression.fitRidge(
        Matrix<double>.fromRows([
          [1.0],
          [2.0],
          [3.0],
        ]),
        Vector<double>.fromList([2.0, 4.0, 6.0]),
        alpha: 0.0,
        intercept: false,
      );
      check(noInt.intercept).equals(0.0);
      check(noInt.coefficients[0]).isCloseTo(2.0, 1e-12);
      check(noInt.rSquared).isCloseTo(1.0, 1e-12);
    });
  });

  group('fitLasso L1 regression', () {
    test('coordinate descent achieves exact sparsity and satisfies KKT conditions', () {
      // Orthogonal columns centered around 0: col0 has signal, col1 is pure noise/zero corr
      final x = Matrix<double>.fromRows([
        [-1.0, -1.0],
        [-1.0, 1.0],
        [1.0, -1.0],
        [1.0, 1.0],
      ]);
      // Soft threshold on orthogonal columns: col0 corr = 3.0, col1 corr = -0.4
      final yWithNoise = Vector<double>.fromList([2.4, 1.6, 8.4, 7.6]);

      final lasso = RegularizedRegression.fitLasso(x, yWithNoise, alpha: 0.5);
      check(lasso.converged).isTrue;
      check(lasso.intercept).isCloseTo(5.0, 1e-12);
      // Soft threshold S(3.0, 0.5) = 2.5; S(-0.4, 0.5) = 0.0
      check(lasso.coefficients[0]).isCloseTo(2.5, 1e-10);
      check(lasso.coefficients[1]).equals(0.0);

      // Verify KKT optimality |(1/n) X_j^T r| <= alpha + tol
      for (var j = 0; j < 2; j++) {
        var dot = 0.0;
        for (var i = 0; i < 4; i++) {
          dot += x.getUnchecked(i, j) * lasso.residuals[i];
        }
        check((dot / 4.0).abs()).isLessOrEqual(0.5 + 1e-7);
      }
    });

    test(
      'standardize, cross-validation warm starts, and validation errors',
      () {
        final x = Matrix<double>.fromRows([
          [1.0, 0.0],
          [2.0, 0.0],
          [3.0, 0.0],
          [4.0, 0.0],
          [5.0, 0.0],
          [6.0, 0.0],
        ]);
        final y = Vector<double>.fromList([3.0, 5.0, 7.0, 9.0, 11.0, 13.0]);

        final cv = RegularizedRegression.fitLasso(
          x,
          y,
          alphas: const [1e-4, 5.0, 0.5],
          crossValidationFolds: 3,
          standardize: true,
        );
        check(cv.alpha).equals(1e-4);
        check(cv.coefficients[1]).equals(0.0); // Zero-variance column
        check(cv.crossValidationScores!.length).equals(3);

        // Equality & toString
        final same = RegularizedRegression.fitLasso(
          x,
          y,
          alphas: const [1e-4, 5.0, 0.5],
          crossValidationFolds: 3,
          standardize: true,
        );
        check(cv == same).isTrue;
        check(cv.hashCode).equals(same.hashCode);
        check(cv.toString()).contains('alpha');

        // Validation errors
        check(() => RegularizedRegression.fitRidge(x, y, alpha: -1.0))
            .throws<ArgumentError>();
        check(() => RegularizedRegression.fitRidge(x, y, alphas: const []))
            .throws<ArgumentError>();
        check(
          () => RegularizedRegression.fitRidge(
            x,
            y,
            alphas: const [0.1],
            crossValidationFolds: 1,
          ),
        ).throws<ArgumentError>();
        check(() => RegularizedRegression.fitLasso(x, y, alpha: double.nan))
            .throws<ArgumentError>();
        check(() => RegularizedRegression.fitLasso(x, y, maxIterations: 0))
            .throws<ArgumentError>();
        check(() => RegularizedRegression.fitLasso(x, y, tolerance: -1.0))
            .throws<ArgumentError>();
      },
    );

    test('Elastic Net blends L1 sparsity and L2 shrinkage and matches Lasso at l1Ratio=1', () {
      // Correlated features x0, x1 plus irrelevant noise feature x2.
      final x = Matrix<double>.fromRows([
        [1.0, 1.02, 0.3],
        [2.0, 1.98, -0.5],
        [3.0, 3.01, 0.8],
        [4.0, 3.99, -0.2],
        [5.0, 5.03, 0.4],
        [6.0, 5.97, -0.6],
        [7.0, 7.01, 0.1],
        [8.0, 8.00, 0.5],
        [9.0, 8.99, -0.4],
      ]);
      final y = Vector<double>.fromList([
        3.0,
        5.1,
        6.9,
        9.0,
        11.1,
        12.9,
        15.0,
        17.1,
        18.9,
      ]);

      final en = RegularizedRegression.fitElasticNet(
        x,
        y,
        alpha: 0.2,
        l1Ratio: 0.5,
        standardize: true,
      );
      check(en.converged).isTrue;
      check(en.l1Ratio).equals(0.5);
      // Grouping effect on correlated predictors: both x0 and x1 stay active,
      // while irrelevant x2 shrinks strongly toward zero.
      check(en.coefficients[0]).isGreaterThan(0.5);
      check(en.coefficients[1]).isGreaterThan(0.5);
      check(en.coefficients[2].abs()).isLessThan(0.2);

      // l1Ratio == 1.0 reproduces Lasso identically.
      final lasso = RegularizedRegression.fitLasso(x, y, alpha: 0.15);
      final enAsLasso = RegularizedRegression.fitElasticNet(
        x,
        y,
        alpha: 0.15,
        l1Ratio: 1.0,
      );
      check(enAsLasso.intercept).isCloseTo(lasso.intercept, 1e-10);
      for (var j = 0; j < 3; j++) {
        check(enAsLasso.coefficients[j])
            .isCloseTo(lasso.coefficients[j], 1e-10);
      }

      // Cross-validated alpha selection.
      final cv = RegularizedRegression.fitElasticNet(
        x,
        y,
        l1Ratio: 0.5,
        alphas: const [1e-4, 0.5, 5.0],
        crossValidationFolds: 3,
      );
      check(cv.alpha).equals(1e-4);
      check(cv.crossValidationScores!.length).equals(3);

      // Validation errors on l1Ratio.
      check(() => RegularizedRegression.fitElasticNet(x, y, l1Ratio: -0.1))
          .throws<ArgumentError>();
      check(() => RegularizedRegression.fitElasticNet(x, y, l1Ratio: 1.1))
          .throws<ArgumentError>();
    });
  });
}
