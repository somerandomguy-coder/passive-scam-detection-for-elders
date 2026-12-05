// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// Official-Channel Directory: the verified list of real contact details for
// Australian organisations. It is the ONLY source of phone numbers / URLs the
// app may show to a user (AGENTS.md rule 3).
import 'dart:convert';

import '../models.dart';

class OfficialPhone {
  final String number;
  final String purpose;

  /// YYYY-MM-DD once a human checked it on the official site, else null.
  final String? verifiedAt;

  const OfficialPhone({
    required this.number,
    required this.purpose,
    this.verifiedAt,
  });

  bool get isVerified => verifiedAt != null && verifiedAt!.isNotEmpty;

  factory OfficialPhone.fromJson(Map<String, dynamic> j) => OfficialPhone(
        number: j['number'] as String,
        purpose: (j['purpose'] as String?) ?? '',
        verifiedAt: j['verified_at'] as String?,
      );
}

class DirectoryEntity {
  final String id;
  final String displayName;
  final List<String> names;
  final String category;
  final List<String> officialDomains;
  final List<OfficialPhone> officialPhones;
  final List<String> officialApps;
  final Set<String> neverDoes;
  final String? reportUrl;
  final String source;
  final String? verifiedAt;

  const DirectoryEntity({
    required this.id,
    required this.displayName,
    required this.names,
    required this.category,
    required this.officialDomains,
    required this.officialPhones,
    required this.officialApps,
    required this.neverDoes,
    this.reportUrl,
    required this.source,
    this.verifiedAt,
  });

  factory DirectoryEntity.fromJson(Map<String, dynamic> j) => DirectoryEntity(
        id: j['id'] as String,
        displayName: (j['display_name'] as String?) ?? j['id'] as String,
        names: _strings(j['names']).map((s) => s.toLowerCase()).toList(),
        category: (j['category'] as String?) ?? 'other',
        officialDomains:
            _strings(j['official_domains']).map((s) => s.toLowerCase()).toList(),
        officialPhones: ((j['official_phones'] as List?) ?? const [])
            .map((p) => OfficialPhone.fromJson(p as Map<String, dynamic>))
            .toList(),
        officialApps: _strings(j['official_apps']),
        neverDoes: _strings(j['never_does']).toSet(),
        reportUrl: j['report_url'] as String?,
        source: (j['source'] as String?) ?? '',
        verifiedAt: j['verified_at'] as String?,
      );

  /// Display name capitalised for the start of a sentence
  /// ("the ATO" → "The ATO never…").
  String get sentenceName {
    final n = displayName;
    return n.isEmpty ? n : n[0].toUpperCase() + n.substring(1);
  }
}

/// How each `never_does` item becomes a rule condition. Shape agreed with
/// Builder A's rule engine; see docs/contracts/directory-rules.md.
class _NeverDoesSpec {
  final List<Map<String, dynamic>> conditions;
  final List<String> modality;
  final int consequence;
  final String tactic;
  final String action;
  final String plain; // {name} is replaced with the entity's sentence name

  const _NeverDoesSpec({
    required this.conditions,
    required this.modality,
    required this.consequence,
    required this.tactic,
    required this.action,
    required this.plain,
  });
}

const Map<String, _NeverDoesSpec> _neverDoesSpecs = {
  'sms_login_link': _NeverDoesSpec(
    conditions: [
      {'channel': 'sms'},
      {'url_count_gt': 0},
      {'asks_contains': 'credential_login'},
    ],
    modality: ['text'],
    consequence: 4,
    tactic: 'impersonation',
    action: 'DO_NOT_TAP',
    plain: '{name} never sends a text with a link asking you to log in.',
  ),
  'ask_otp': _NeverDoesSpec(
    conditions: [
      {'asks_contains': 'otp'},
    ],
    modality: ['text', 'call'],
    consequence: 4,
    tactic: 'impersonation',
    action: 'HANG_UP_CALL_BACK',
    plain: '{name} never asks you to tell them a code sent to your phone.',
  ),
  'ask_password': _NeverDoesSpec(
    conditions: [
      {'asks_contains': 'credential_login'},
    ],
    modality: ['text', 'call'],
    consequence: 4,
    tactic: 'impersonation',
    action: 'HANG_UP_CALL_BACK',
    plain: '{name} never asks for your password.',
  ),
  'safe_account': _NeverDoesSpec(
    conditions: [
      {'asks_contains': 'safe_account'},
    ],
    modality: ['text', 'call'],
    consequence: 5,
    tactic: 'impersonation',
    action: 'HANG_UP_CALL_BACK',
    plain: '{name} never asks you to move money to a "safe account".',
  ),
  'remote_access': _NeverDoesSpec(
    conditions: [
      {'asks_contains': 'remote_access'},
    ],
    modality: ['text', 'call'],
    consequence: 5,
    tactic: 'remote_access',
    action: 'HANG_UP_CALL_BACK',
    plain:
        '{name} never asks you to install an app that lets them control your device.',
  ),
  'gift_card_payment': _NeverDoesSpec(
    conditions: [
      {'asks_contains': 'gift_card'},
    ],
    modality: ['text', 'call'],
    consequence: 5,
    tactic: 'impersonation',
    action: 'HANG_UP_CALL_BACK',
    plain: '{name} never asks you to pay with gift cards.',
  ),
  'crypto_payment': _NeverDoesSpec(
    conditions: [
      {'asks_contains': 'crypto'},
    ],
    modality: ['text', 'call'],
    consequence: 5,
    tactic: 'impersonation',
    action: 'HANG_UP_CALL_BACK',
    plain: '{name} never asks you to pay with crypto or at a Bitcoin machine.',
  ),
  'threaten_arrest': _NeverDoesSpec(
    conditions: [
      {'any_phrase': ['lex.threat_arrest']},
    ],
    modality: ['text', 'call'],
    consequence: 4,
    tactic: 'threat',
    action: 'HANG_UP_CALL_BACK',
    plain: '{name} never threatens to have you arrested if you don\'t pay now.',
  ),
  'unsolicited_support_call': _NeverDoesSpec(
    conditions: [],
    modality: ['call'],
    consequence: 5,
    tactic: 'remote_access',
    action: 'HANG_UP_CALL_BACK',
    plain:
        '{name} never calls you out of the blue about a problem with your computer.',
  ),
  'ask_payment': _NeverDoesSpec(
    conditions: [
      {'asks_contains': 'payment'},
    ],
    modality: ['text', 'call'],
    consequence: 3,
    tactic: 'impersonation',
    action: 'HANG_UP_CALL_BACK',
    plain: '{name} never asks you to pay them.',
  ),
};

/// Vocabulary accepted in `never_does`.
Set<String> get neverDoesVocabulary => _neverDoesSpecs.keys.toSet();

class OfficialDirectory {
  final String version;
  final List<DirectoryEntity> entities;
  final Map<String, DirectoryEntity> _byId;

  OfficialDirectory(this.version, this.entities)
      : _byId = {for (final e in entities) e.id: e};

  factory OfficialDirectory.fromJson(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    final list = (j['entities'] as List)
        .map((e) => DirectoryEntity.fromJson(e as Map<String, dynamic>))
        .toList();
    return OfficialDirectory((j['version'] as String?) ?? 'unknown', list);
  }

  DirectoryEntity? byId(String id) => _byId[id];

  /// Finds which organisation a message claims to be from. Matches whole
  /// words/phrases only, preferring the longest alias ("commonwealth bank"
  /// over "bank"-like short hits). Returns the entity id or null.
  String? findClaimedEntity(String text) {
    final lower = text.toLowerCase();
    String? bestId;
    var bestLen = 0;
    for (final e in entities) {
      for (final name in e.names) {
        if (name.length <= bestLen) continue;
        final re = RegExp('(^|[^a-z0-9])${RegExp.escape(name)}(\$|[^a-z0-9])');
        if (re.hasMatch(lower)) {
          bestId = e.id;
          bestLen = name.length;
        }
      }
    }
    return bestId;
  }

  /// True if [host] (a registered domain or any subdomain of it) belongs to
  /// the entity. `www.commbank.com.au` and `commbank.com.au` are official;
  /// `commbank.com.au.evil.help` is not.
  bool isOfficialDomain(String entityId, String host) {
    final e = _byId[entityId];
    if (e == null) return false;
    final h = host.toLowerCase().replaceAll(RegExp(r'\.$'), '');
    return e.officialDomains.any((d) => h == d || h.endsWith('.$d'));
  }

  /// True if [host] belongs to ANY entity in the directory.
  String? ownerOfDomain(String host) {
    for (final e in entities) {
      if (isOfficialDomain(e.id, host)) return e.id;
    }
    return null;
  }

  /// True if [number] (any formatting) is one of the entity's listed numbers.
  /// NOTE: callers must never use this to LOWER risk (caller ID is spoofable).
  bool isListedNumber(String entityId, String number) {
    final e = _byId[entityId];
    if (e == null) return false;
    final n = _digits(number);
    return e.officialPhones.any((p) => _digits(p.number) == n);
  }

  /// The channel to recommend. The phone number is only included when it has
  /// been human-verified, unless [allowUnverified] (debug/demo builds only).
  OfficialChannel? officialChannel(String entityId,
      {bool allowUnverified = false}) {
    final e = _byId[entityId];
    if (e == null) return null;
    OfficialPhone? phone;
    for (final p in e.officialPhones) {
      if (p.isVerified || allowUnverified) {
        phone = p;
        break;
      }
    }
    return OfficialChannel(
      entityId: e.id,
      phone: phone?.number,
      app: e.officialApps.isEmpty ? null : e.officialApps.first,
      website: e.officialDomains.isEmpty
          ? null
          : 'https://${e.officialDomains.first}',
      verifiedAt: phone?.verifiedAt ?? e.verifiedAt ?? 'unverified',
    );
  }

  Set<String> neverDoes(String entityId) =>
      _byId[entityId]?.neverDoes ?? const {};

  /// Unknown `never_does` values (typos) across the directory. Should be empty.
  List<String> unknownNeverDoes() => [
        for (final e in entities)
          for (final n in e.neverDoes)
            if (!_neverDoesSpecs.containsKey(n)) '${e.id}:$n',
      ];

  /// Brand-specific invariant rules: "entity X + ask Y" → floor STOP.
  /// Returned in the same map shape as rules in assets/data/rules/*.yaml so
  /// Builder A's RuleSet can append them. See docs/contracts/directory-rules.md.
  List<Map<String, dynamic>> generatedInvariantRules() {
    final rules = <Map<String, dynamic>>[];
    for (final e in entities) {
      for (final item in e.neverDoes) {
        final spec = _neverDoesSpecs[item];
        if (spec == null) continue;
        rules.add({
          'id': 'INV_DIR_${e.id.toUpperCase()}_${item.toUpperCase()}',
          'type': 'invariant',
          'modality': spec.modality,
          'match': {
            'all': [
              {'claimed_brand': e.id},
              ...spec.conditions,
            ],
          },
          'floor': 'STOP',
          'consequence': spec.consequence,
          'tactic': spec.tactic,
          'plain': spec.plain.replaceAll('{name}', e.sentenceName),
          'action': spec.action,
          'entity': e.id,
          'generated_from': 'directory:${e.id}:$item',
        });
      }
    }
    return rules;
  }

  /// Verification status for the human checklist.
  List<String> unverifiedPhones() => [
        for (final e in entities)
          for (final p in e.officialPhones)
            if (!p.isVerified) '${e.id}: ${p.number} (${p.purpose}) → ${e.source}',
      ];
}

/// Brand tokens for lookalike detection (used by lookalike.dart in Task B2).
class BrandTokens {
  final Map<String, List<String>> tokens;

  const BrandTokens(this.tokens);

  factory BrandTokens.fromJson(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    final t = (j['tokens'] as Map<String, dynamic>).map((k, v) =>
        MapEntry(k, _strings(v).map((s) => s.toLowerCase()).toList()));
    return BrandTokens(t);
  }

  /// Returns the entity id whose brand token appears in [registeredDomain],
  /// e.g. `commbank-secure-au.help` → `commbank`. Short tokens (< 4 chars)
  /// must be a whole label part (split on `.` and `-`) to avoid false hits.
  String? brandIn(String registeredDomain) {
    final d = registeredDomain.toLowerCase();
    final parts = d.split(RegExp(r'[.\-]')).toSet();
    final squashed = d.replaceAll(RegExp(r'[.\-]'), '');
    String? best;
    var bestLen = 0;
    tokens.forEach((entityId, list) {
      for (final t in list) {
        final hit = t.length < 4 ? parts.contains(t) : squashed.contains(t);
        if (hit && t.length > bestLen) {
          best = entityId;
          bestLen = t.length;
        }
      }
    });
    return best;
  }
}

List<String> _strings(Object? v) =>
    ((v as List?) ?? const []).map((e) => e.toString()).toList();

String _digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');
