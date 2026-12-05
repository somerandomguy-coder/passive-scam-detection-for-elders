// Pure Dart: do not import package:flutter here.
//
// Deterministic engine (demo integration, written by nam for the sprint;
// Builder A owns this file and may replace the scoring with A3):
//   normalise → redact → extract (A1) → rules (A2) → offline facts (B2)
//   → score (docs/02 §4) → recommend (templates, generic actions only).
// No LLM. No network (facts are built without an http client).
import '../chat/templates.dart';
import 'extract.dart';
import 'facts/facts.dart';
import 'models.dart';
import 'redact.dart';
import 'rules.dart';

/// Facade the UI calls. Signature of [check] is a shared contract.
class PausentryEngine {
  final FactChecker factChecker;
  final RuleSet? rules;
  final Map<String, List<String>>? brandAliases;
  final Templates? templates;

  PausentryEngine({
    FactChecker? factChecker,
    this.rules,
    this.brandAliases,
    this.templates,
  }) : factChecker = factChecker ?? const NoFactChecker();

  static const engineVersion = '0.1.0-demo';
  String get rulesVersion => rules?.version ?? 'none';

  /// Loads rules, lexicons, directory, brand tokens, feeds and templates.
  /// [read] reads a bundled asset as text (in the app: rootBundle.loadString;
  /// in tests: File(path).readAsString).
  static Future<PausentryEngine> load(
      Future<String> Function(String assetPath) read) async {
    final rulesYaml = await read('assets/data/rules/au-2026-12.yaml');
    final lexicons = <String, List<String>>{
      for (final name in RuleSet.referencedLexicons(rulesYaml))
        name: parseLexicon(await read('assets/data/lexicons/$name.txt')),
    };
    final directoryJson = await read('assets/data/directory/entities.json');
    final brandJson = await read('assets/data/brands/brand_tokens.json');
    final directory = OfficialDirectory.fromJson(directoryJson);

    RuleSet rules;
    try {
      rules = RuleSet.fromYaml(rulesYaml, lexicons,
          extraRules: directory.generatedInvariantRules());
    } on FormatException {
      // DECISION: if the generated directory rules don't load, keep the
      // hand-written rules rather than failing the whole engine.
      rules = RuleSet.fromYaml(rulesYaml, lexicons);
    }

    final feeds = <String>[];
    for (final p in feedAssetPaths) {
      try {
        feeds.add(await read(p));
      } catch (_) {/* a missing feed file is not fatal */}
    }
    final templates =
        Templates.fromYaml(await read('assets/data/templates/en-AU.yaml'));

    return PausentryEngine(
      rules: rules,
      brandAliases: parseBrandTokens(brandJson),
      templates: templates,
      factChecker: buildFactChecker(
        directoryJson: directoryJson,
        brandTokensJson: brandJson,
        feedTexts: feeds,
        copy: templates.factCopy,
      ),
    );
  }

  Future<Verdict> check(CheckInput input) async {
    final rules = this.rules;
    final text = input.text?.trim() ?? '';
    if (rules == null || (input.modality == Modality.text && text.isEmpty)) {
      return _fallback(input, 'We could not check this message yet.');
    }
    try {
      return await _check(input, rules, text);
    } catch (_) {
      // Never crash, never lower: any failure is at least CHECK.
      return _fallback(input, 'Something went wrong while checking.');
    }
  }

  Future<Verdict> _check(CheckInput input, RuleSet rules, String text) async {
    final aliases = brandAliases ?? kDefaultBrandAliases;
    final redacted = redact(text, brandAliases: aliases);
    final ind = extract(text,
        sender: input.modality == Modality.call ? input.callerNumber : null,
        channel: input.channel,
        brandAliases: aliases);

    final hits = rules.evaluate(
      modality: input.modality,
      channel: input.channel,
      text: text,
      indicators: ind,
      callAnswers: input.callAnswers,
    );
    final facts = await factChecker.check(ind);

    // --- Score (docs/02 §4) ---
    final offsets = {for (final f in facts) ...f.offsets};
    final counted = [
      for (final h in hits)
        if (h.type != RuleType.heuristic ||
            !(offsets.contains(h.id) ||
                h.offsetBy.any((o) => facts.any((f) => f.id == o))))
          h,
    ];
    final points = counted.fold<int>(0, (n, h) => n + h.points) +
        facts.fold<int>(0, (n, f) => n + f.points);
    final likelihood = points <= 0
        ? 1
        : points <= 3
            ? 2
            : points <= 6
                ? 3
                : points <= 9
                    ? 4
                    : 5;
    var consequence = 1;
    for (final h in counted) {
      if (h.consequence > consequence) consequence = h.consequence;
    }
    for (final a in ind.asks) {
      final c = _askConsequence[a] ?? 1;
      if (c > consequence) consequence = c;
    }

    var band = Band.noStrongSigns;
    for (final h in counted) {
      if (h.floor != null) band = maxBand(band, h.floor!);
    }
    for (final f in facts) {
      if (f.floor != null) band = maxBand(band, f.floor!);
    }
    if (likelihood >= 4 || (likelihood >= 3 && consequence >= 4)) {
      band = maxBand(band, Band.stop);
    }
    // Consequence beats wording (AGENTS.md rule 5).
    if (consequence >= 3) band = maxBand(band, Band.check);
    if (input.userAlreadyActed) band = Band.protect;

    // --- Explain and recommend ---
    final ordered = [...counted]..sort((a, b) {
        final inv = (b.type == RuleType.invariant ? 1 : 0) -
            (a.type == RuleType.invariant ? 1 : 0);
        return inv != 0 ? inv : b.points.compareTo(a.points);
      });
    final reasons = <String>[];
    for (final s in [...ordered.map((h) => h.plain), ...facts.map((f) => f.plain)]) {
      if (s.trim().isNotEmpty && !reasons.contains(s)) reasons.add(s);
      if (reasons.length == 3) break;
    }
    final tactics = <String>{
      for (final h in ordered)
        if (h.tactic.isNotEmpty) h.tactic,
    }.toList();

    // Actions: generic wording only (no channel), because directory phone
    // numbers are not verified yet. Never anything from the message.
    final codes = <String>[
      if (band == Band.protect) ...['CALL_BANK_NOW', 'REPORT', 'IDCARE'],
      for (final h in ordered)
        if (h.action != null) h.action!,
      if (band != Band.noStrongSigns) 'CONTACT_OFFICIAL',
      if (band == Band.stop) 'REPORT',
    ];
    final actions = <RecommendedAction>[];
    // DECISION: "hang up" makes no sense for a text; use the check-yourself
    // action instead (same intent: contact them through a channel you trust).
    final fitted = [
      for (final c in codes)
        input.modality == Modality.text && c == 'HANG_UP_CALL_BACK'
            ? 'CONTACT_OFFICIAL'
            : c,
    ];
    for (final code in {...fitted}) {
      actions.add(RecommendedAction(
        code: code,
        priority: actions.length + 1,
        plain: templates?.action(code) ??
            'Check with them using a number or app you find yourself.',
      ));
    }
    if (actions.isEmpty) {
      // No strong signs: a gentle "still check before paying" step.
      actions.add(RecommendedAction(
        code: 'STILL_CHECK',
        priority: 1,
        plain: templates?.action('STILL_CHECK') ??
            'If it later asks for money or a code, check with them first.',
      ));
    }

    return Verdict(
      verdictId: 'sov_${DateTime.now().microsecondsSinceEpoch}',
      issuedAt: DateTime.now(),
      modality: input.modality,
      channel: input.channel,
      band: band,
      likelihood: likelihood,
      consequence: consequence,
      ruleHits: counted,
      factHits: facts,
      tactics: tactics,
      actions: actions,
      headline: templates?.headline(band) ?? _headlines[band]!,
      reasons: reasons.isEmpty
          ? ['We did not find the usual scam signs.']
          : reasons,
      teachBack: band == Band.stop || band == Band.protect
          ? templates?.teachBack(tactics)
          : null,
      redactedExcerpt: redacted.text,
      provenance: Provenance(
          engineVersion: engineVersion, rulesVersion: rulesVersion),
    );
  }

  Verdict _fallback(CheckInput input, String reason) {
    final band = input.userAlreadyActed ? Band.protect : Band.check;
    return Verdict(
      verdictId: 'sov_${DateTime.now().microsecondsSinceEpoch}',
      issuedAt: DateTime.now(),
      modality: input.modality,
      channel: input.channel,
      band: band,
      likelihood: 3,
      consequence: 3,
      headline: templates?.headline(band) ?? _headlines[band]!,
      reasons: [reason],
      actions: const [
        RecommendedAction(
          code: 'CONTACT_OFFICIAL',
          priority: 1,
          plain: 'Check with them using a number or app you find yourself.',
        ),
      ],
      provenance:
          Provenance(engineVersion: engineVersion, rulesVersion: rulesVersion),
    );
  }

  static const Map<String, int> _askConsequence = {
    'personal_info': 2,
    'payment': 3,
    'credential_login': 4,
    'otp': 4,
    'card_details': 4,
    'safe_account': 5,
    'remote_access': 5,
    'gift_card': 5,
    'crypto': 5,
  };

  static const Map<Band, String> _headlines = {
    Band.noStrongSigns:
        'No strong scam signs found. But still check before you pay or share anything.',
    Band.check: 'CHECK before you do anything.',
    Band.stop: 'STOP. This looks like a scam.',
    Band.protect: 'Let\'s protect you now.',
  };
}
