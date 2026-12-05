// UX experiment "The Pause" (ux/takeover): what a warning screen shows.
//
// Built only from the payload of Pausentry's own warning (engine sentences,
// passed by Android only when the secret token matches) or, if the engine
// was not available, from the demo rules data file. Never the message text.
// No LLM is involved.
import '../../engine/models.dart';
import '../band_style.dart';
import '../message_checks/message_checks_api.dart';
import '../message_checks/simulated_verdict_screen.dart' show DemoRuleBook;

class AlertContent {
  /// Highest band of the warning. Never lowered, never green.
  final Band band;

  /// Checked by the real engine on this phone (else: simple demo rules).
  final bool fromEngine;
  final String appName;
  final List<String> reasons;
  final String action;
  final String actedHeadline;
  final List<String> actedSteps;

  /// The user tapped "I already replied or paid" on the notification.
  final bool acted;

  const AlertContent({
    required this.band,
    required this.fromEngine,
    required this.appName,
    required this.reasons,
    required this.action,
    required this.actedHeadline,
    required this.actedSteps,
    this.acted = false,
  });

  /// STOP and PROTECT take over the whole screen. CHECK does not.
  bool get takesOver => acted || band.severity >= Band.stop.severity;

  /// The one short reason shown on the takeover.
  String get reason =>
      reasons.isEmpty ? 'It has signs that scammers use.' : reasons.first;

  String get sourceLabel => fromEngine
      ? 'PROTOTYPE · checked on this phone'
      : 'SIMULATED CHECK · demo rules';

  static const fallbackAction =
      "Don't reply, tap links or pay yet. Check it yourself first.";

  factory AlertContent.from(OpenPayload p, DemoRuleBook rules) {
    final hits = [
      for (final id in p.ruleIds)
        if (rules.rules[id] != null) rules.rules[id]!,
    ];
    var band = BandStyle.bandFromWire(p.band);
    for (final r in hits) {
      band = maxBand(band, BandStyle.bandFromWire(r.band));
    }
    final engine = p.fromEngine;
    return AlertContent(
      band: band,
      fromEngine: engine,
      appName: p.appLabel ?? 'a messaging app',
      reasons: engine ? p.reasons : [for (final r in hits) r.plain],
      action:
          (engine ? p.action : (hits.isEmpty ? null : hits.first.action)) ??
          fallbackAction,
      actedHeadline: (engine ? p.actedHeadline : null) ?? rules.actedHeadline,
      actedSteps: engine && p.actedSteps.isNotEmpty
          ? p.actedSteps
          : rules.actedSteps,
      acted: p.acted,
    );
  }
}
