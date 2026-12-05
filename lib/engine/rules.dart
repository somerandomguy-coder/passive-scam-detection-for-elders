// Pure Dart: do not import package:flutter here. Owner: Builder A.
//
// Tier-1 step 4 (docs/02 §2): the YAML rule engine.
//
// Rules and lexicons are loaded from strings, so tests and tool/eval.dart can
// read the files with dart:io and the app with rootBundle.
import 'package:yaml/yaml.dart';

import 'models.dart';
import 'normalise.dart';

/// Display names for {brand} in `plain:` sentences, keyed by directory id.
// DECISION: built-in until Builder B's directory exposes display names to the
// engine; RuleSet.evaluate(brandNames: …) can override.
const Map<String, String> kBrandDisplayNames = {
  'commbank': 'CommBank',
  'nab': 'NAB',
  'westpac': 'Westpac',
  'anz': 'ANZ',
  'ato': 'the ATO',
  'mygov': 'myGov',
  'services_australia': 'Services Australia',
  'medicare': 'Medicare',
  'auspost': 'Australia Post',
  'linkt': 'Linkt',
  'telstra': 'Telstra',
  'optus': 'Optus',
  'vodafone': 'Vodafone',
  'afp': 'the AFP',
  'microsoft': 'Microsoft',
  'apple': 'Apple',
};

/// Parses one lexicon file: one phrase per line, `#` comments, blank lines
/// ignored, and a line wrapped in `/…/` is a regex.
List<String> parseLexicon(String fileText) => [
  for (final raw in fileText.split('\n'))
    if (raw.trim().isNotEmpty && !raw.trim().startsWith('#')) raw.trim(),
];

/// Everything one rule evaluation looks at.
class RuleContext {
  final Modality modality;
  final Channel channel;

  /// matchForm() of the message or transcript ('' for tap-only calls).
  final String matchText;
  final Indicators indicators;
  final Map<String, Answer> callAnswers;

  const RuleContext({
    required this.modality,
    required this.channel,
    required this.matchText,
    required this.indicators,
    this.callAnswers = const {},
  });
}

/// A compiled `match:` condition.
typedef RuleCondition = bool Function(RuleContext c);

class Rule {
  final String id;
  final RuleType type;
  final Set<Modality> modality;
  final RuleCondition condition;
  final int points;
  final Band? floor;
  final int consequence;
  final String tactic;
  final String plain;
  final String? action;
  final List<String> offsetBy;

  const Rule._({
    required this.id,
    required this.type,
    required this.modality,
    required this.condition,
    required this.points,
    required this.floor,
    required this.consequence,
    required this.tactic,
    required this.plain,
    required this.action,
    required this.offsetBy,
  });

  bool matches(RuleContext c) => modality.contains(c.modality) && condition(c);
}

class RuleSet {
  /// e.g. "au-2026-12"; goes into Verdict provenance.
  final String version;
  final List<Rule> rules;
  final Map<String, RegExp> _lexicons;

  RuleSet._(this.version, this.rules, this._lexicons);

  /// Lexicon names (without "lex.") that [yaml] refers to, so a loader can
  /// read exactly those files from `assets/data/lexicons/NAME.txt`.
  static Set<String> referencedLexicons(String yaml) => {
    for (final m in RegExp(r'lex\.([a-z0-9_]+)').allMatches(yaml)) m[1]!,
  };

  /// Builds a rule set from the rules YAML and lexicon contents.
  ///
  /// [lexicons] maps a name ("safe_account" or "lex.safe_account") to its
  /// lines (see [parseLexicon]). [extraRules] takes rule maps in the same
  /// shape, e.g. Builder B's `OfficialDirectory.generatedInvariantRules()`.
  ///
  /// Throws [FormatException] for anything malformed: an unknown key,
  /// operator or lexicon is a bug in the data, not something to skip quietly.
  factory RuleSet.fromYaml(
    String yaml,
    Map<String, List<String>> lexicons, {
    List<Map<String, dynamic>> extraRules = const [],
  }) {
    final doc = loadYaml(yaml);
    String version = 'unknown';
    Object? ruleList = doc;
    if (doc is YamlMap) {
      version = '${doc['version'] ?? 'unknown'}';
      ruleList = doc['rules'];
    }
    if (ruleList is! List) {
      throw const FormatException('rules YAML: expected a list of rules');
    }

    final compiled = <String, RegExp>{
      for (final e in lexicons.entries)
        e.key.replaceFirst(RegExp(r'^lex\.'), ''): _compileLexicon(
          e.key,
          e.value,
        ),
    };

    final parser = _Parser(compiled);
    final rules = <Rule>[];
    final ids = <String>{};
    for (final raw in [...ruleList, ...extraRules]) {
      final rule = parser.rule(_plain(raw));
      if (!ids.add(rule.id)) {
        throw FormatException('duplicate rule id ${rule.id}');
      }
      rules.add(rule);
    }
    return RuleSet._(version, rules, compiled);
  }

  /// True if lexicon [name] matches [matchText] (already in matchForm).
  bool lexiconMatches(String name, String matchText) =>
      _lexicons[name.replaceFirst(RegExp(r'^lex\.'), '')]?.hasMatch(
        matchText,
      ) ??
      false;

  /// Runs every rule and returns the hits, in file order.
  ///
  /// [text] is the message or call transcript; phrase matching runs on
  /// matchForm(text). Pass the pre-redaction normalised text, in memory only
  /// (see extract.dart).
  List<RuleHit> evaluate({
    required Modality modality,
    Channel channel = Channel.unknown,
    String? text,
    required Indicators indicators,
    Map<String, Answer> callAnswers = const {},
    Map<String, String> brandNames = kBrandDisplayNames,
  }) {
    final ctx = RuleContext(
      modality: modality,
      channel: channel,
      matchText: text == null ? '' : matchForm(text),
      indicators: indicators,
      callAnswers: callAnswers,
    );
    final brand = indicators.claimedBrand;
    final brandName = brand == null
        ? 'they'
        : (brandNames[brand] ?? _titleCase(brand));
    return [
      for (final r in rules)
        if (r.matches(ctx))
          RuleHit(
            id: r.id,
            type: r.type,
            points: r.points,
            floor: r.floor,
            consequence: r.consequence,
            tactic: r.tactic,
            plain: _interpolate(r.plain, brandName),
            action: r.action,
            offsetBy: r.offsetBy,
          ),
    ];
  }
}

// ---------------------------------------------------------------------------
// Parsing
// ---------------------------------------------------------------------------

String _titleCase(String id) => id.isEmpty
    ? id
    : id[0].toUpperCase() + id.substring(1).replaceAll('_', ' ');

/// "{brand}" → name; a sentence that starts with "the ATO" gets "The ATO".
String _interpolate(String plain, String brandName) {
  var s = plain;
  if (s.startsWith('{brand}')) {
    s = brandName[0].toUpperCase() + brandName.substring(1) + s.substring(7);
  }
  return s.replaceAll('{brand}', brandName);
}

/// Converts YamlMap/YamlList into plain Dart maps and lists.
dynamic _plain(dynamic v) {
  if (v is Map) {
    return <String, dynamic>{
      for (final e in v.entries) '${e.key}': _plain(e.value),
    };
  }
  if (v is List) return [for (final x in v) _plain(x)];
  return v;
}

/// One regex per lexicon, matched against matchForm text. Plain phrases match
/// whole words only ("safe account" not inside "unsafe accounting") and go
/// through matchForm() too, so "acc0unt" in a lexicon and in a message both
/// become "account". Regex lines get only a start-of-word check: they decide
/// their own ending (e.g. `pay \$?\d` must match "pay $900").
RegExp _compileLexicon(String name, List<String> lines) {
  final phrases = <String>[];
  final regexes = <String>[];
  for (final line in lines) {
    if (line.length > 2 && line.startsWith('/') && line.endsWith('/')) {
      final body = line.substring(1, line.length - 1);
      try {
        RegExp(body);
      } on FormatException catch (e) {
        throw FormatException('lexicon $name: bad regex /$body/: ${e.message}');
      }
      regexes.add('(?:$body)');
    } else {
      final words = matchForm(line).split(' ').map(RegExp.escape);
      phrases.add(words.join(r'\s+'));
    }
  }
  if (phrases.isEmpty && regexes.isEmpty) {
    throw FormatException('lexicon $name is empty');
  }
  final alts = [
    if (phrases.isNotEmpty) '(?:${phrases.join('|')})(?![a-z0-9])',
    ...regexes,
  ];
  return RegExp('(?<![a-z0-9])(?:${alts.join('|')})');
}

const _ruleKeys = {
  'id', 'type', 'modality', 'match', 'points', 'floor', 'consequence',
  'tactic', 'plain', 'action', 'offset_by',
  // Metadata, ignored by the engine (Builder B's generated rules use these).
  'entity', 'generated_from', 'note',
};

class _Parser {
  final Map<String, RegExp> lexicons;
  _Parser(this.lexicons);

  Rule rule(dynamic raw) {
    if (raw is! Map<String, dynamic>) {
      throw FormatException('rule must be a map: $raw');
    }
    final id = raw['id'];
    if (id is! String || id.isEmpty) {
      throw FormatException('rule without id: $raw');
    }
    for (final k in raw.keys) {
      if (!_ruleKeys.contains(k)) {
        throw FormatException('$id: unknown key "$k"');
      }
    }
    final type = RuleType.values.firstWhere(
      (t) => t.name == raw['type'],
      orElse: () => throw FormatException('$id: bad type ${raw['type']}'),
    );
    final plain = raw['plain'];
    if (plain is! String || plain.trim().isEmpty) {
      throw FormatException('$id: plain sentence is required');
    }
    final floor = raw['floor'] == null ? null : _band(id, raw['floor']);
    final points = (raw['points'] ?? 0) as int;
    final consequence = (raw['consequence'] ?? 0) as int;
    if (consequence < 0 || consequence > 5) {
      throw FormatException('$id: consequence must be 0..5');
    }
    if (type == RuleType.invariant && floor == null) {
      throw FormatException('$id: invariant rules need a floor');
    }
    // DECISION: only heuristics carry points (docs/02 §2.1). Context rules may
    // set a floor (e.g. CHECK for an unsolicited bank call, docs/01 §4.2).
    if (type != RuleType.heuristic && points != 0) {
      throw FormatException('$id: only heuristic rules have points');
    }
    if (type == RuleType.heuristic && points <= 0) {
      throw FormatException('$id: heuristic rules need points > 0');
    }
    final offsetBy = [
      for (final o in (raw['offset_by'] ?? const []) as List) '$o',
    ];
    if (type == RuleType.invariant && offsetBy.isNotEmpty) {
      throw FormatException('$id: invariant rules can never be offset');
    }
    if (raw['match'] == null) throw FormatException('$id: match is required');

    return Rule._(
      id: id,
      type: type,
      modality: _modalities(id, raw['modality']),
      condition: cond(id, raw['match']),
      points: points,
      floor: floor,
      consequence: consequence,
      tactic: '${raw['tactic'] ?? ''}',
      plain: plain.trim(),
      action: raw['action'] as String?,
      offsetBy: offsetBy,
    );
  }

  Band _band(String id, dynamic v) => Band.values.firstWhere(
    (b) => b.wire == '$v'.toUpperCase() || b.name == '$v',
    orElse: () => throw FormatException('$id: bad floor $v'),
  );

  Set<Modality> _modalities(String id, dynamic v) {
    if (v == null) return Modality.values.toSet();
    final list = v is List ? v : [v];
    return {
      for (final m in list)
        Modality.values.firstWhere(
          (x) => x.name == '$m',
          orElse: () => throw FormatException('$id: bad modality $m'),
        ),
    };
  }

  /// A condition is a map with exactly one operator key, or a list (= all).
  RuleCondition cond(String id, dynamic node) {
    if (node is List) return _all([for (final n in node) cond(id, n)]);
    if (node is! Map<String, dynamic> || node.length != 1) {
      throw FormatException('$id: a condition needs exactly one key: $node');
    }
    final key = node.keys.single;
    final v = node[key];
    switch (key) {
      case 'all':
        return _all([for (final n in v as List) cond(id, n)]);
      case 'any':
        final cs = [for (final n in v as List) cond(id, n)];
        return (c) => cs.any((f) => f(c));
      case 'not':
        final inner = cond(id, v);
        return (c) => !inner(c);
      case 'any_phrase':
        final res = [
          for (final n in (v is List ? v : [v])) _lex(id, '$n'),
        ];
        return (c) => res.any((r) => r.hasMatch(c.matchText));
      case 'indicator':
        return _indicator(id, '$v');
      case 'channel':
        final want = {
          for (final x in (v is List ? v : [v])) _channel(id, '$x'),
        };
        return (c) => want.contains(c.channel);
      case 'modality':
        final want = _modalities(id, v);
        return (c) => want.contains(c.modality);
      case 'call_answer':
        return _callAnswer(id, v);
      // Builder B's generated-rule shorthand (directory never_does).
      case 'claimed_brand':
        return (c) => c.indicators.claimedBrand == '$v';
      case 'asks_contains':
        return (c) => c.indicators.asks.contains('$v');
      case 'url_count_gt':
        final n = v as int;
        return (c) => c.indicators.urls.length > n;
      default:
        throw FormatException('$id: unknown condition "$key"');
    }
  }

  RuleCondition _all(List<RuleCondition> cs) =>
      (c) => cs.every((f) => f(c));

  RegExp _lex(String id, String ref) {
    final name = ref.replaceFirst(RegExp(r'^lex\.'), '');
    return lexicons[name] ??
        (throw FormatException('$id: unknown lexicon "$ref"'));
  }

  Channel _channel(String id, String s) => Channel.values.firstWhere(
    (x) => x.name == s,
    orElse: () => throw FormatException('$id: bad channel $s'),
  );

  /// `call_answer: {q_safe_account: yes}`. "Not sure" counts as yes; several
  /// entries mean any of them.
  RuleCondition _callAnswer(String id, dynamic v) {
    if (v is! Map<String, dynamic> || v.isEmpty) {
      throw FormatException('$id: call_answer needs {question_id: yes|no}');
    }
    final checks = <RuleCondition>[];
    for (final e in v.entries) {
      final want = '${e.value}'.toLowerCase();
      // YAML reads bare yes/no as booleans.
      final yes = want == 'yes' || want == 'true';
      final no = want == 'no' || want == 'false';
      if (!yes && !no) {
        throw FormatException('$id: call_answer must be yes or no');
      }
      checks.add((c) {
        final a = c.callAnswers[e.key];
        if (a == null) return false;
        final isYes = a == Answer.yes || a == Answer.notSure;
        return yes ? isYes : a == Answer.no;
      });
    }
    return (c) => checks.any((f) => f(c));
  }

  /// Indicator expressions: `<field>` (truthy) or `<field> <op> <value>`.
  ///   claimed_brand · claimed_brand in ato,mygov · urls.count > 0 ·
  ///   phones.count > 0 · sender_is_au == false · sender_country != null ·
  ///   sender_raw contains unverified · asks contains otp · has_deadline ·
  ///   url.is_punycode · url.brand_token_in_domain · url.tld not_in com.au,au ·
  ///   url.registered_domain in_lex lex.url_shorteners
  /// `url.*` fields are true if ANY link satisfies the test.
  RuleCondition _indicator(String id, String expr) {
    final m = RegExp(
      r'^\s*([a-z_.]+)\s*(?:(==|!=|>=|<=|>|<|contains|not_in|in_lex|in)\s*(.+?))?\s*$',
    ).firstMatch(expr);
    if (m == null) throw FormatException('$id: bad indicator "$expr"');
    final field = m[1]!;
    final op = m[2];
    final arg = m[3];

    if (field.startsWith('url.')) {
      final get = _urlField(id, field.substring(4));
      final test = _test(id, expr, op, arg);
      return (c) => c.indicators.urls.any((u) => test(get(u)));
    }
    final get = _field(id, field);
    final test = _test(id, expr, op, arg);
    return (c) => test(get(c.indicators));
  }

  dynamic Function(Indicators) _field(String id, String f) => switch (f) {
    'claimed_brand' => (i) => i.claimedBrand,
    'urls.count' => (i) => i.urls.length,
    'phones.count' => (i) => i.phones.length,
    'sender_is_au' => (i) => i.senderIsAu,
    'sender_country' => (i) => i.senderCountry,
    'sender_raw' => (i) => i.senderRaw,
    'asks' => (i) => i.asks,
    'has_deadline' => (i) => i.hasDeadline,
    _ => throw FormatException('$id: unknown indicator "$f"'),
  };

  dynamic Function(UrlIndicator) _urlField(String id, String f) => switch (f) {
    'is_punycode' => (u) => u.isPunycode,
    'brand_token_in_domain' => (u) => u.brandTokenInDomain,
    'tld' => (u) => u.tld,
    'registered_domain' => (u) => u.registeredDomain,
    _ => throw FormatException('$id: unknown url field "$f"'),
  };

  bool Function(dynamic) _test(
    String id,
    String expr,
    String? op,
    String? arg,
  ) {
    if (op == null) {
      // Truthy: true, non-null, non-empty, non-zero.
      return (v) => switch (v) {
        null => false,
        bool b => b,
        num n => n != 0,
        String s => s.isNotEmpty,
        Iterable it => it.isNotEmpty,
        _ => true,
      };
    }
    final a = arg!.trim();
    dynamic lit() => switch (a) {
      'null' => null,
      'true' => true,
      'false' => false,
      _ => int.tryParse(a) ?? a,
    };
    switch (op) {
      case '==':
        final want = lit();
        return (v) => v == want;
      case '!=':
        final want = lit();
        return (v) => v != want;
      case '>' || '>=' || '<' || '<=':
        final n =
            int.tryParse(a) ??
            (throw FormatException('$id: "$expr" needs a number'));
        return (v) {
          if (v is! num) return false;
          return switch (op) {
            '>' => v > n,
            '>=' => v >= n,
            '<' => v < n,
            _ => v <= n,
          };
        };
      case 'contains':
        final want = a.toLowerCase();
        return (v) => switch (v) {
          Iterable it => it.contains(a),
          String s => s.toLowerCase().contains(want),
          _ => false,
        };
      case 'in' || 'not_in':
        final set = a.split(',').map((s) => s.trim()).toSet();
        return op == 'in'
            ? (v) => v != null && set.contains('$v')
            : (v) => v != null && !set.contains('$v');
      case 'in_lex':
        final re = _lex(id, a);
        return (v) => v != null && re.hasMatch(matchForm('$v'));
    }
    throw FormatException('$id: bad operator in "$expr"');
  }
}
