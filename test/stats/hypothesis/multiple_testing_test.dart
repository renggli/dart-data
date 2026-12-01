import 'package:checks/checks.dart';
import 'package:data/stats.dart';
import 'package:test/scaffolding.dart';

void main() {
  group('adjustPValues FWER methods', () {
    const samplePValues = [0.01, 0.04, 0.03, 0.005];

    test('Bonferroni scales by m and clamps at 1.0', () {
      final adj = adjustPValues(
        samplePValues,
        method: MultipleTestingMethod.bonferroni,
      );
      check(adj).deepEquals([0.04, 0.16, 0.12, 0.02]);

      final saturated = adjustPValues([
        0.5,
        0.8,
      ], method: MultipleTestingMethod.bonferroni);
      check(saturated).deepEquals([1.0, 1.0]);
    });

    test('Holm matches R p.adjust step-down monotonicity', () {
      final adj = adjustPValues(
        samplePValues,
        method: MultipleTestingMethod.holm,
      );
      check(adj.length).equals(4);
      check(adj[0]).isCloseTo(0.03, 1e-12);
      check(adj[1]).isCloseTo(0.06, 1e-12);
      check(adj[2]).isCloseTo(0.06, 1e-12);
      check(adj[3]).isCloseTo(0.02, 1e-12);
    });
  });

  group('adjustPValues FDR methods', () {
    const samplePValues = [0.01, 0.04, 0.03, 0.005];

    test('Benjamini-Hochberg matches R p.adjust default', () {
      final adj = adjustPValues(samplePValues);
      check(adj.length).equals(4);
      check(adj[0]).isCloseTo(0.02, 1e-12);
      check(adj[1]).isCloseTo(0.04, 1e-12);
      check(adj[2]).isCloseTo(0.04, 1e-12);
      check(adj[3]).isCloseTo(0.02, 1e-12);

      // Tied p-values enforce step-up minimum monotonicity.
      final tied = adjustPValues([0.02, 0.02, 0.5]);
      check(tied[0]).isCloseTo(0.03, 1e-12);
      check(tied[1]).isCloseTo(0.03, 1e-12);
      check(tied[2]).isCloseTo(0.5, 1e-12);
    });

    test('Benjamini-Yekutieli scales by harmonic factor and matches R', () {
      final adj = adjustPValues(
        samplePValues,
        method: MultipleTestingMethod.benjaminiYekutieli,
      );
      const c4 = 1.0 + 0.5 + 1.0 / 3.0 + 0.25;
      check(adj[0]).isCloseTo(0.02 * c4, 1e-12);
      check(adj[1]).isCloseTo(0.04 * c4, 1e-12);
      check(adj[2]).isCloseTo(0.04 * c4, 1e-12);
      check(adj[3]).isCloseTo(0.02 * c4, 1e-12);
    });
  });

  group('adjustPValues edge cases and validation', () {
    test('handles empty, single, and boundary inputs', () {
      check(adjustPValues(const [])).isEmpty;
      for (final method in MultipleTestingMethod.values) {
        check(adjustPValues([0.25], method: method)).deepEquals([0.25]);
        check(adjustPValues([-0.0, 1.0], method: method))
            .deepEquals([0.0, 1.0]);
      }
    });

    test('rejects invalid probabilities with InvalidProbabilityError', () {
      check(() => adjustPValues([-0.01])).throws<InvalidProbabilityError>();
      check(() => adjustPValues([1.01])).throws<InvalidProbabilityError>();
      check(() => adjustPValues([double.nan]))
          .throws<InvalidProbabilityError>();
      check(() => adjustPValues([0.2, double.infinity]))
          .throws<InvalidProbabilityError>();
    });
  });
}
