// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// Loads assets/data/templates/en-AU.yaml: the app's plain-English voice when
// the LLM is off, and the fallback when the LLM's answer fails the guard.
// The app reads the file with rootBundle.loadString and passes the text in.
import 'package:yaml/yaml.dart';

import '../engine/facts/fact_copy.dart';
import '../engine/models.dart';

class ChatChip {
  final String id;
  final String label;
  final List<String> keywords;

  /// Band wire name (or "default") → answer template.
  final Map<String, String> answers;

  const ChatChip({
    required this.id,
    required this.label,
    required this.keywords,
    required this.answers,
  });
}

class Templates {
  final String version;
  final Map<String, String> _headlines;
  final Map<String, String> _bandIntro;

  /// action code → ordered variants (with_app / with_phone / generic).
  final Map<String, Map<String, String>> _actions;
  final Map<String, String> _teachBack;
  final Map<String, String> factSentences;
  final List<ChatChip> chips;
  final Map<String, String> _chatFallback;

  Templates._(
    this.version,
    this._headlines,
    this._bandIntro,
    this._actions,
    this._teachBack,
    this.factSentences,
    this.chips,
    this._chatFallback,
  );

  factory Templates.fromYaml(String source) {
    final y = loadYaml(source) as YamlMap;
    final actions = <String, Map<String, String>>{};
    (y['actions'] as YamlMap? ?? YamlMap()).forEach((code, variants) {
      actions['$code'] = _strMap(variants);
    });
    final chips = <ChatChip>[
      for (final c in (y['chips'] as YamlList? ?? YamlList()))
        ChatChip(
          id: '${c['id']}',
          label: '${c['label']}',
          keywords: [
            for (final k in (c['keywords'] as YamlList? ?? YamlList()))
              '$k'.toLowerCase(),
          ],
          answers: _strMap(c['answers']),
        ),
    ];
    return Templates._(
      '${y['version'] ?? 'unknown'}',
      _strMap(y['headlines']),
      _strMap(y['band_intro']),
      actions,
      _strMap(y['teach_back']),
      _strMap(y['facts']),
      chips,
      _strMap(y['chat_fallback']),
    );
  }

  /// Fact sentences for the fact checkers.
  FactCopy get factCopy => FactCopy.defaults.withOverrides(factSentences);

  String headline(Band band) =>
      _headlines[band.wire] ?? _builtInHeadlines[band]!;

  String bandIntro(Band band) => _bandIntro[band.wire] ?? '';

  /// The sentence for an action. Picks the first variant whose slots can be
  /// filled: `with_phone` only with a (verified) directory phone, `with_app`
  /// only with an app name. [entityName] is the directory display name.
  String action(String code, {OfficialChannel? channel, String? entityName}) {
    final variants = _actions[code] ?? _actions['CONTACT_OFFICIAL'] ?? const {};
    final slots = <String, String>{
      'phone': ?channel?.phone,
      'app': ?channel?.app,
      'entity': ?entityName,
      'name': ?entityName,
    };
    for (final template in variants.values) {
      final filled = fill(template, slots);
      if (!filled.contains('{')) return filled;
    }
    return 'Check with them using a number or app you find yourself.';
  }

  /// "Tip for next time" for the verdict's first tactic.
  String teachBack(Iterable<String> tactics) {
    for (final t in tactics) {
      final s = _teachBack[t];
      if (s != null) return s;
    }
    return _teachBack['default'] ?? '';
  }

  /// Best chip for a typed question, by keyword hits. Null if nothing fits.
  ChatChip? matchChip(String userText) {
    final text = ' ${userText.toLowerCase().replaceAll(RegExp(r"[^a-z' ]"), ' ')} ';
    ChatChip? best;
    var bestScore = 0;
    for (final c in chips) {
      var score = 0;
      for (final k in c.keywords) {
        if (text.contains(' $k ') || (k.contains(' ') && text.contains(k))) {
          score += k.contains(' ') ? 2 : 1; // phrases beat single words
        }
      }
      if (score > bestScore) {
        best = c;
        bestScore = score;
      }
    }
    return best;
  }

  ChatChip? chipById(String id) {
    for (final c in chips) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Template answer to a chip for this verdict.
  String chipAnswer(String chipId, Verdict verdict) {
    final chip = chipById(chipId);
    final template = chip == null
        ? (_chatFallback['default'] ?? '{action}')
        : (chip.answers[verdict.band.wire] ?? chip.answers['default'] ?? '{action}');
    return _forVerdict(template, verdict);
  }

  /// Answer for a free-typed question: nearest chip, else the fallback.
  String answer(String userText, Verdict verdict) {
    final chip = matchChip(userText);
    if (chip != null) return chipAnswer(chip.id, verdict);
    return _forVerdict(_chatFallback['default'] ?? '{action}', verdict);
  }

  String _forVerdict(String template, Verdict v) {
    final actions = [...v.actions]..sort((a, b) => a.priority.compareTo(b.priority));
    final main = actions.isEmpty
        ? 'Check with them using a number or app you find yourself.'
        : actions.first.plain;
    final reasons = v.reasons.map(_sentence).join(' ');
    return _tidy(fill(template, {'action': main, 'reasons': reasons}));
  }

  static String fill(String template, Map<String, String> slots) {
    var s = template;
    slots.forEach((k, v) => s = s.replaceAll('{$k}', v));
    return s;
  }

  static String _sentence(String s) {
    final t = s.trim();
    if (t.isEmpty) return t;
    return RegExp(r'[.!?]$').hasMatch(t) ? t : '$t.';
  }

  static String _tidy(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Every user-facing string, for the banned-word tests.
  Iterable<String> allStrings() sync* {
    yield* _headlines.values;
    yield* _bandIntro.values;
    for (final v in _actions.values) {
      yield* v.values;
    }
    yield* _teachBack.values;
    yield* factSentences.values;
    for (final c in chips) {
      yield c.label;
      yield* c.answers.values;
    }
    yield* _chatFallback.values;
  }

  static const Map<Band, String> _builtInHeadlines = {
    Band.noStrongSigns:
        'No strong scam signs found. But still check before you pay or share anything.',
    Band.check: 'CHECK before you do anything.',
    Band.stop: 'STOP. This looks like a scam.',
    Band.protect: 'Let\'s protect you now.',
  };
}

Map<String, String> _strMap(Object? m) => m is YamlMap
    ? {for (final e in m.entries) '${e.key}': '${e.value}'}
    : <String, String>{};
