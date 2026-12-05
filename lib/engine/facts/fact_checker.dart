// Pure Dart: do not import package:flutter here.
import '../models.dart';

/// Tier 2: ground-truth checks the scammer's wording cannot fake.
abstract class FactChecker {
  Future<List<FactHit>> check(Indicators indicators);
}

/// A checker that finds nothing (tests, and the engine's no-data fallback).
class NoFactChecker implements FactChecker {
  const NoFactChecker();

  @override
  Future<List<FactHit>> check(Indicators indicators) async => const [];
}

/// Runs several checkers in parallel. A checker that throws or times out is
/// skipped: a failed fact check must never lower risk.
class CompositeFactChecker implements FactChecker {
  final List<FactChecker> checkers;
  final Duration timeout;

  const CompositeFactChecker(
    this.checkers, {
    this.timeout = const Duration(milliseconds: 800),
  });

  @override
  Future<List<FactHit>> check(Indicators indicators) async {
    final results = await Future.wait(checkers.map((c) => c
        .check(indicators)
        .timeout(timeout, onTimeout: () => const <FactHit>[])
        .catchError((Object _) => const <FactHit>[])));
    return results.expand((r) => r).toList();
  }
}
