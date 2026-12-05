// SHARED CONTRACT. Pure Dart: do not import package:flutter here.
// Changing field names or signatures needs team agreement, plus a matching
// update to schema/verdict.schema.json (see AGENTS.md).

/// Risk bands. There is deliberately no "safe" band.
enum Band { noStrongSigns, check, stop, protect }

extension BandOrder on Band {
  /// Higher = more severe. Use [maxBand] to combine floors, never lower them.
  int get severity => index;
  String get wire => const {
        Band.noStrongSigns: 'NO_STRONG_SIGNS',
        Band.check: 'CHECK',
        Band.stop: 'STOP',
        Band.protect: 'PROTECT',
      }[this]!;
}

Band maxBand(Band a, Band b) => a.severity >= b.severity ? a : b;

enum Modality { text, call }

enum Channel { sms, chat, email, phoneInbound, unknown }

enum CallPhase { before, during, after }

enum RuleType { invariant, heuristic, context }

/// Answer to a tap question in the call flow. `notSure` is treated as `yes`.
enum Answer { yes, no, notSure }

class CheckInput {
  final Modality modality;
  final Channel channel;

  /// Raw text (text modality) or speech transcript (call modality).
  /// Never persisted, never logged.
  final String? text;
  final CallPhase? callPhase;

  /// Call question id -> answer (ids defined in assets/data/call_questions.yaml).
  final Map<String, Answer> callAnswers;
  final String? callerNumber;

  /// User has said they already paid / tapped / gave a code / installed an app.
  final bool userAlreadyActed;

  const CheckInput({
    required this.modality,
    this.channel = Channel.unknown,
    this.text,
    this.callPhase,
    this.callAnswers = const {},
    this.callerNumber,
    this.userAlreadyActed = false,
  });
}

class UrlIndicator {
  final String url; // defanged when displayed
  final String registeredDomain;
  final String tld;
  final bool isPunycode;
  final String? brandTokenInDomain;

  const UrlIndicator({
    required this.url,
    required this.registeredDomain,
    required this.tld,
    this.isPunycode = false,
    this.brandTokenInDomain,
  });
}

class Indicators {
  final String? senderRaw;
  final String? senderCountry; // ISO 3166 alpha-2
  final bool senderIsAu;
  final String? claimedBrand; // directory entity id, e.g. "commbank"
  final List<UrlIndicator> urls;
  final List<String> phones;

  /// Normalised asks, e.g. credential_login, otp, safe_account, remote_access,
  /// gift_card, crypto, payment, personal_info.
  final Set<String> asks;
  final bool hasDeadline;

  const Indicators({
    this.senderRaw,
    this.senderCountry,
    this.senderIsAu = false,
    this.claimedBrand,
    this.urls = const [],
    this.phones = const [],
    this.asks = const {},
    this.hasDeadline = false,
  });
}

class RuleHit {
  final String id;
  final RuleType type;
  final int points;
  final Band? floor;
  final int consequence; // 1..5, 0 = not set
  final String tactic;
  final String plain;
  final String? action;
  final List<String> offsetBy;

  const RuleHit({
    required this.id,
    required this.type,
    this.points = 0,
    this.floor,
    this.consequence = 0,
    this.tactic = '',
    required this.plain,
    this.action,
    this.offsetBy = const [],
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'source': 'rule',
        'type': type.name,
        'points': points,
        if (floor != null) 'floor': floor!.wire,
        'plain': plain,
      };
}

class FactHit {
  final String id; // e.g. F_NEW_DOMAIN, F_FEED_HIT, F_URL_IS_OFFICIAL_DOMAIN
  final int points;
  final Band? floor;

  /// Heuristic rule ids this verified fact cancels.
  final List<String> offsets;
  final String plain;

  const FactHit({
    required this.id,
    this.points = 0,
    this.floor,
    this.offsets = const [],
    required this.plain,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'source': 'fact',
        'points': points,
        if (floor != null) 'floor': floor!.wire,
        'plain': plain,
      };
}

class OfficialChannel {
  final String entityId;
  final String? phone;
  final String? app;
  final String? website;
  final String verifiedAt; // YYYY-MM-DD

  const OfficialChannel({
    required this.entityId,
    this.phone,
    this.app,
    this.website,
    required this.verifiedAt,
  });

  Map<String, dynamic> toJson() => {
        'entity': entityId,
        if (phone != null) 'phone': phone,
        if (app != null) 'app': app,
        if (website != null) 'website': website,
        'verified_at': verifiedAt,
      };
}

class RecommendedAction {
  /// e.g. DO_NOT_TAP, HANG_UP_CALL_BACK, CONTACT_OFFICIAL, REPORT, CALL_BANK_NOW
  final String code;
  final int priority;
  final String plain;
  final OfficialChannel? channel;

  const RecommendedAction({
    required this.code,
    required this.priority,
    required this.plain,
    this.channel,
  });

  Map<String, dynamic> toJson() => {
        'code': code,
        'priority': priority,
        'plain': plain,
        if (channel != null) 'official_channel': channel!.toJson(),
      };
}

class Provenance {
  final String engineVersion;
  final String rulesVersion;
  final List<String> llmUsedFor;

  const Provenance({
    required this.engineVersion,
    required this.rulesVersion,
    this.llmUsedFor = const [],
  });

  Map<String, dynamic> toJson() => {
        'engine_version': engineVersion,
        'rules_version': rulesVersion,
        'llm': {'used_for': llmUsedFor, 'can_lower_risk': false},
        'human_review': false,
      };
}

class Verdict {
  final String verdictId;
  final DateTime issuedAt;
  final Modality modality;
  final Channel channel;
  final Band band;
  final int likelihood; // 1..5 (ISO 31000 style)
  final int consequence; // 1..5
  final List<RuleHit> ruleHits;
  final List<FactHit> factHits;
  final List<String> tactics;
  final List<RecommendedAction> actions;

  /// Short headline, e.g. "STOP. This looks like a scam."
  final String headline;

  /// At most 3 plain-English reasons, taken from rule/fact `plain` sentences.
  final List<String> reasons;
  final String? teachBack;
  final String redactedExcerpt;
  final Provenance provenance;

  static const limitations =
      'This is a second opinion, not a guarantee. If money or passwords are '
      'involved, always check using a number or app you find yourself.';

  const Verdict({
    required this.verdictId,
    required this.issuedAt,
    required this.modality,
    required this.channel,
    required this.band,
    required this.likelihood,
    required this.consequence,
    this.ruleHits = const [],
    this.factHits = const [],
    this.tactics = const [],
    required this.actions,
    required this.headline,
    required this.reasons,
    this.teachBack,
    this.redactedExcerpt = '',
    required this.provenance,
  });

  /// Must validate against schema/verdict.schema.json.
  Map<String, dynamic> toJson() => {
        'schema': 'second-opinion-verdict/0.1',
        'verdict_id': verdictId,
        'issued_at': issuedAt.toUtc().toIso8601String(),
        'subject': {
          'modality': modality.name,
          'channel': channel.name,
          'redacted_excerpt': redactedExcerpt,
        },
        'risk': {
          'band': band.wire,
          'likelihood': likelihood,
          'consequence': consequence,
        },
        'tactics': tactics,
        'signals': [
          ...ruleHits.map((r) => r.toJson()),
          ...factHits.map((f) => f.toJson()),
        ],
        'recommended_actions': actions.map((a) => a.toJson()).toList(),
        'explanation': {
          'headline': headline,
          'reasons': reasons,
          if (teachBack != null) 'teach_back': teachBack,
        },
        'provenance': provenance.toJson(),
        'limitations': limitations,
      };
}
