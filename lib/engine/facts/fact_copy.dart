// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// The plain sentences fact checks put on the verdict card.
// DECISION: kept here as defaults so the engine works before Task B3 lands.
// B3 moves them into assets/data/templates/en-AU.yaml and passes overrides in
// through [FactCopy.withOverrides]. Never use the word "safe" in these.

class FactCopy {
  final Map<String, String> _text;

  const FactCopy._(this._text);

  static const FactCopy defaults = FactCopy._(_defaults);

  /// [overrides] maps fact id → sentence (from the templates file).
  FactCopy withOverrides(Map<String, String> overrides) =>
      FactCopy._({..._text, ...overrides});

  /// The sentence for [factId] with `{name}`, `{days}` etc. filled in.
  String get(String factId, [Map<String, String> slots = const {}]) {
    var s = _text[factId] ?? _defaults[factId] ?? '';
    slots.forEach((k, v) => s = s.replaceAll('{$k}', v));
    return s;
  }

  static const Map<String, String> _defaults = {
    'F_URL_IS_OFFICIAL_DOMAIN':
        'The link goes to {name}\'s real website. Still, open the app or '
            'website yourself instead of tapping the link.',
    'F_LOOKALIKE_DOMAIN':
        'The link is made to look like {name}\'s website, but it is not '
            'their real website.',
    'F_LOOKALIKE_DOMAIN_GENERIC':
        'The link is made to look like a real company\'s website, but it is '
            'a different website.',
    'F_FEED_HIT': 'This link is on a list of known scam websites.',
    'F_NEW_DOMAIN': 'The website in the message was set up only {days} ago.',
    'F_FOREIGN_SENDER_FOR_AU_BRAND':
        'It came from an overseas number, not from {name}.',
    'F_CALLER_NUMBER_MATCHES':
        'The number looks like {name}\'s real number. But scammers can fake '
            'the number that shows on your phone. Hang up and call them back '
            'yourself.',
  };
}
