// Pure Dart: do not import package:flutter here.
import 'facts/fact_checker.dart';
import 'models.dart';

/// Facade the UI calls. Signature is a shared contract.
///
/// M0 STUB: returns a fixed CHECK verdict so the UI can be built in parallel.
/// Builder A replaces the internals (normalise → redact → extract → rules →
/// facts → score → recommend) without changing the signature.
class PausentryEngine {
  final FactChecker factChecker;

  PausentryEngine({FactChecker? factChecker})
      : factChecker = factChecker ?? const NoFactChecker();

  static const engineVersion = '0.0.1-stub';
  static const rulesVersion = 'none';

  Future<Verdict> check(CheckInput input) async {
    final band = input.userAlreadyActed ? Band.protect : Band.check;
    return Verdict(
      verdictId: 'sov_stub_${DateTime.now().microsecondsSinceEpoch}',
      issuedAt: DateTime.now(),
      modality: input.modality,
      channel: input.channel,
      band: band,
      likelihood: 3,
      consequence: 3,
      tactics: const [],
      headline: band == Band.protect
          ? 'Let\'s protect you now.'
          : 'CHECK. We can\'t confirm this is real.',
      reasons: const [
        'This is a placeholder result while the engine is being built.',
      ],
      actions: const [
        RecommendedAction(
          code: 'CONTACT_OFFICIAL',
          priority: 1,
          plain: 'Check using a number or app you find yourself.',
        ),
      ],
      provenance: const Provenance(
        engineVersion: engineVersion,
        rulesVersion: rulesVersion,
      ),
    );
  }
}
