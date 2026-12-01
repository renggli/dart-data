import 'dart:collection';
import 'dart:typed_data';

import 'csc_matrix.dart';

/// Fill-reducing permutation heuristic for sparse direct factorizations.
enum SparseOrdering {
  /// Natural matrix ordering (`0, 1, ..., n - 1`).
  none,

  /// Reverse Cuthill-McKee bandwidth-reducing ordering.
  rcm,

  /// Approximate Minimum Degree fill-reducing ordering.
  amd,
}

/// Computes a Reverse Cuthill-McKee (RCM) permutation for the sparsity pattern
/// of square [matrix].
///
/// Symmetrizes the sparsity pattern as `A + A^T`, locates a pseudo-peripheral
/// starting vertex per connected component using the George-Liu heuristic,
/// traverses levels in ascending vertex degree order, and reverses the resulting
/// component order to reduce matrix bandwidth and envelope fill-in.
///
/// Throws [ArgumentError] if [matrix] is not square.
List<int> rcmOrder(CscMatrix<Object?> matrix) {
  if (matrix.rowCount != matrix.columnCount) {
    throw ArgumentError(
      'RCM ordering requires a square matrix, got (${matrix.rowCount} x ${matrix.columnCount}).',
    );
  }
  final n = matrix.rowCount;
  if (n == 0) return const [];

  final adj = _buildSymAdjacency(matrix);
  final visited = List<bool>.filled(n, false);
  final order = Int32List(n);
  var outIdx = 0;

  // Sort nodes by degree ascending for deterministic component seed selection.
  final nodesByDeg = List<int>.generate(n, (i) => i)
    ..sort((a, b) {
      final cmp = adj[a].length.compareTo(adj[b].length);
      return cmp != 0 ? cmp : a.compareTo(b);
    });

  final dist = Int32List(n)..fillRange(0, n, -1);
  final bfsQueue = Queue<int>();

  int findPseudoPeripheral(int seed) {
    var root = seed;
    var maxDist = -1;
    final touched = <int>[];

    while (true) {
      for (final node in touched) {
        dist[node] = -1;
      }
      touched.clear();
      bfsQueue.clear();

      dist[root] = 0;
      touched.add(root);
      bfsQueue.add(root);
      var currentMax = 0;

      while (bfsQueue.isNotEmpty) {
        final u = bfsQueue.removeFirst();
        final d = dist[u] + 1;
        for (final v in adj[u]) {
          if (dist[v] == -1) {
            dist[v] = d;
            if (d > currentMax) currentMax = d;
            touched.add(v);
            bfsQueue.add(v);
          }
        }
      }

      if (currentMax <= maxDist) break;
      maxDist = currentMax;

      var best = root;
      var bestDeg = 1 << 30;
      for (final node in touched) {
        if (dist[node] == currentMax) {
          final deg = adj[node].length;
          if (deg < bestDeg || (deg == bestDeg && node < best)) {
            bestDeg = deg;
            best = node;
          }
        }
      }
      if (best == root) break;
      root = best;
    }

    for (final node in touched) {
      dist[node] = -1;
    }
    return root;
  }

  final compOrder = <int>[];
  for (final seed in nodesByDeg) {
    if (visited[seed]) continue;
    final start = findPseudoPeripheral(seed);
    compOrder.clear();
    bfsQueue.clear();

    visited[start] = true;
    bfsQueue.add(start);

    while (bfsQueue.isNotEmpty) {
      final u = bfsQueue.removeFirst();
      compOrder.add(u);
      final nbrs = <int>[];
      for (final v in adj[u]) {
        if (!visited[v]) {
          visited[v] = true;
          nbrs.add(v);
        }
      }
      if (nbrs.length > 1) {
        nbrs.sort((a, b) {
          final cmp = adj[a].length.compareTo(adj[b].length);
          return cmp != 0 ? cmp : a.compareTo(b);
        });
      }
      for (final v in nbrs) {
        bfsQueue.add(v);
      }
    }

    // Reverse this component's Cuthill-McKee ordering.
    for (var i = compOrder.length - 1; i >= 0; i--) {
      order[outIdx++] = compOrder[i];
    }
  }

  return order.toList(growable: false);
}

/// Computes an Approximate Minimum Degree (AMD) fill-reducing permutation for
/// the sparsity pattern of square [matrix].
///
/// Symmetrizes the sparsity pattern as `A + A^T`, iteratively selects an
/// uneliminated vertex of minimum current degree, merges its neighborhood
/// clique to simulate Cholesky/LU elimination fill-in, and updates affected
/// vertex degrees using a bucketed priority structure.
///
/// Throws [ArgumentError] if [matrix] is not square.
List<int> amdOrder(CscMatrix<Object?> matrix) {
  if (matrix.rowCount != matrix.columnCount) {
    throw ArgumentError(
      'AMD ordering requires a square matrix, got (${matrix.rowCount} x ${matrix.columnCount}).',
    );
  }
  final n = matrix.rowCount;
  if (n == 0) return const [];

  final sym = _buildSymAdjacency(matrix);
  final adj = [for (var i = 0; i < n; i++) Set<int>.of(sym[i])];
  final eliminated = List<bool>.filled(n, false);
  final degrees = Int32List(n);
  final buckets = List<List<int>>.generate(n, (_) => <int>[]);

  for (var i = 0; i < n; i++) {
    final deg = adj[i].length;
    degrees[i] = deg;
    buckets[deg].add(i);
  }

  final order = Int32List(n);
  var minDeg = 0;

  for (var step = 0; step < n; step++) {
    while (minDeg < n) {
      final bucket = buckets[minDeg];
      var found = false;
      while (bucket.isNotEmpty) {
        final candidate = bucket.removeLast();
        if (!eliminated[candidate] && degrees[candidate] == minDeg) {
          order[step] = candidate;
          eliminated[candidate] = true;
          found = true;

          final nbrs = adj[candidate].toList(growable: false);
          adj[candidate].clear();

          // Connect all neighbors into a clique (elimination fill-in).
          for (var i = 0; i < nbrs.length; i++) {
            final u = nbrs[i];
            final uAdj = adj[u];
            uAdj.remove(candidate);
            // Cap clique absorption on huge dense hubs to preserve O(N) runtime.
            if (nbrs.length <= 256) {
              for (var j = 0; j < nbrs.length; j++) {
                if (i != j) uAdj.add(nbrs[j]);
              }
            }
            final newDeg = uAdj.length < n ? uAdj.length : n - 1;
            if (newDeg != degrees[u]) {
              degrees[u] = newDeg;
              buckets[newDeg].add(u);
              if (newDeg < minDeg) {
                minDeg = newDeg;
              }
            }
          }
          break;
        }
      }
      if (found) break;
      minDeg++;
    }
  }

  return order.toList(growable: false);
}

List<List<int>> _buildSymAdjacency(CscMatrix<Object?> matrix) {
  final n = matrix.rowCount;
  final sets = List<Set<int>>.generate(n, (_) => <int>{});
  for (var col = 0; col < n; col++) {
    final start = matrix.columnPointers[col];
    final end = matrix.columnPointers[col + 1];
    for (var p = start; p < end; p++) {
      final row = matrix.rowIndices[p];
      if (row != col) {
        sets[col].add(row);
        sets[row].add(col);
      }
    }
  }
  return [
    for (var i = 0; i < n; i++) (sets[i].toList(growable: false)..sort()),
  ];
}
