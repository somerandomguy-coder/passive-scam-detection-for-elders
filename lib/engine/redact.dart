// Pure Dart: do not import package:flutter here. Owner: Builder A.
//
// Tier-1 step 2 (docs/02 §1): remove personal data on the device, before any
// network call (AGENTS.md rule 4). URLs, brand names and the sender line are
// kept, because they are evidence, not personal data.
import 'extract.dart'
    show findUrls, kDefaultBrandAliases, phonePatterns, senderLine;
import 'normalise.dart';

enum RedactionType { acct, bsb, card, medicare, phone, name, address }

extension RedactionToken on RedactionType {
  String get token => const {
    RedactionType.acct: '[ACCT]',
    RedactionType.bsb: '[BSB]',
    RedactionType.card: '[CARD]',
    RedactionType.medicare: '[MEDICARE]',
    RedactionType.phone: '[PHONE]',
    RedactionType.name: '[NAME]',
    RedactionType.address: '[ADDRESS]',
  }[this]!;
}

class RedactionResult {
  /// Normalised text with personal data replaced by tokens such as [CARD].
  final String text;

  /// How many items of each type were replaced (every type present, 0 if none).
  final Map<RedactionType, int> counts;

  const RedactionResult(this.text, this.counts);

  int get total => counts.values.fold(0, (a, b) => a + b);
}

/// Redacts personal data from [text].
///
/// Order matters: the most specific patterns run first (card → Medicare → BSB
/// → account → phone → address → names), so a 16-digit card is never split
/// into an account number and a phone number.
// DECISION: redact() normalises its input itself, so zero-width characters or
// fullwidth digits can't be used to slip a card number past the patterns.
RedactionResult redact(
  String text, {
  Map<String, List<String>> brandAliases = kDefaultBrandAliases,
}) {
  final norm = normalise(text);
  final counts = {for (final t in RedactionType.values) t: 0};
  final brands = _brandForms(brandAliases);

  // Protected spans: URLs and the "From:" sender line are never redacted.
  final keep = <List<int>>[
    for (final u in findUrls(norm)) [u.start, u.end],
    for (final m in senderLine.allMatches(norm)) [m.start, m.end],
  ]..sort((a, b) => a[0].compareTo(b[0]));

  final out = StringBuffer();
  var pos = 0;
  for (final k in keep) {
    if (k[0] < pos) continue; // overlapping spans
    out.write(_redactFree(norm.substring(pos, k[0]), counts, brands));
    out.write(norm.substring(k[0], k[1]));
    pos = k[1];
  }
  out.write(_redactFree(norm.substring(pos), counts, brands));
  return RedactionResult(out.toString(), counts);
}

// ---------------------------------------------------------------------------

String _redactFree(
  String s,
  Map<RedactionType, int> counts,
  Set<String> brands,
) {
  if (s.trim().isEmpty) return s;

  String sub(
    RegExp re,
    RedactionType type,
    bool Function(Match m, String s) ok,
  ) {
    return s.replaceAllMapped(re, (m) {
      if (!ok(m, s)) return m[0]!;
      counts[type] = counts[type]! + 1;
      return type.token;
    });
  }

  // 1. Card numbers: 13–19 digits (spaces/dashes allowed), Luhn-valid.
  s = sub(_card, RedactionType.card, (m, _) {
    final d = m[0]!.replaceAll(RegExp(r'\D'), '');
    return d.length >= 13 && d.length <= 19 && luhnValid(d);
  });

  // 2. Medicare: 10–11 digits near "medicare".
  s = sub(
    _medicare,
    RedactionType.medicare,
    (m, t) => _near(t, m, const ['medicare'], before: 40, after: 20),
  );

  // 3. BSB: \d{3}-?\d{3} next to "bsb" (or, if hyphenated, next to "account").
  s = sub(_bsb, RedactionType.bsb, (m, t) {
    if (_near(t, m, const ['bsb'], before: 20, after: 20)) return true;
    return m[0]!.contains('-') &&
        _near(t, m, const ['account', 'acc', 'acct'], before: 20);
  });

  // 4a. Account numbers: 6–10 digits near "acc"/"account".
  s = sub(
    _account,
    RedactionType.acct,
    (m, t) => _near(t, m, const ['acc', 'a/c', 'acct'], before: 30),
  );
  // 4b. "ending 4821" / "ends in 4821".
  // DECISION: partial account/card numbers after "ending" are redacted too
  // (docs/02 §1 shows "account ending [ACCT]"), even without "account" nearby.
  s = s.replaceAllMapped(_ending, (m) {
    counts[RedactionType.acct] = counts[RedactionType.acct]! + 1;
    return '${m[1]}${RedactionType.acct.token}';
  });

  // 5. Phone numbers in the body (AU and international).
  for (final re in phonePatterns) {
    s = sub(re, RedactionType.phone, (_, _) => true);
  }

  // 6. Simple AU street addresses ("12 Rose St", "3/45 Main Road").
  s = sub(_address, RedactionType.address, (_, _) => true);

  // 7. Names after greetings and sign-offs, and "Name Surname, [ADDRESS]".
  String names(RegExp re) => s.replaceAllMapped(re, (m) {
    final name = _trimName(m[2]!);
    if (name == null || _notAName(name, brands)) return m[0]!;
    counts[RedactionType.name] = counts[RedactionType.name]! + 1;
    return '${m[1]}${RedactionType.name.token}${m[2]!.substring(name.length)}';
  });
  s = names(_greetingName);
  s = names(_signOffName);
  s = names(_nameBeforeAddress);
  return s;
}

/// Luhn checksum for card numbers.
bool luhnValid(String digits) {
  var sum = 0;
  var alt = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var n = digits.codeUnitAt(i) - 48;
    if (alt) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    alt = !alt;
  }
  return digits.isNotEmpty && sum % 10 == 0;
}

/// True if any keyword appears in the window around [m] (matched on
/// matchForm, so "acc0unt" still counts as "account").
bool _near(
  String s,
  Match m,
  List<String> keywords, {
  int before = 30,
  int after = 0,
}) {
  final from = (m.start - before).clamp(0, s.length);
  final to = (m.end + after).clamp(0, s.length);
  final window = matchForm(
    '${s.substring(from, m.start)} ${s.substring(m.end, to)}',
  );
  return keywords.any(
    (k) => RegExp('(?<![a-z])${RegExp.escape(k)}').hasMatch(window),
  );
}

final RegExp _card = RegExp(r'(?<![\d\w])(?:\d[ \-]?){12,18}\d(?!\d)');
final RegExp _medicare = RegExp(r'(?<!\d)\d{4} ?\d{5} ?\d(?: ?\d)?(?!\d)');
final RegExp _bsb = RegExp(r'(?<!\d)\d{3}-?\d{3}(?!\d)');
final RegExp _account = RegExp(r'(?<!\d)\d(?: ?\d){5,9}(?!\d)');
final RegExp _ending = RegExp(
  r'(\b(?:ending|ends|ending in|ends in|ends with|last (?:4|four) digits)\s*:?\s*(?:in\s+|with\s+)?)\d{3,4}(?!\d)',
  caseSensitive: false,
);

const String _streetTypes =
    'St|Street|Rd|Road|Ave|Avenue|Dr|Drive|Ct|Court|Pl|Place|Cres|Crescent|'
    'Pde|Parade|Hwy|Highway|Ln|Lane|Tce|Terrace|Blvd|Bvd|Boulevard|Way|Cl|'
    'Close|Cct|Circuit|Gr|Grove|Sq|Square';
final RegExp _address = RegExp(
  r'(?<![\w/])(?:\d+[A-Za-z]?/)?\d{1,5}[A-Za-z]? (?:[A-Z][a-z]+ ){1,3}(?:'
  '$_streetTypes'
  r')\b',
);

const String _nameWord = r"[A-Z][a-zA-Z'\-]+";
const String _titled = r'(?:(?:Mr|Mrs|Ms|Miss|Mx|Dr|Prof)\.? )?';
final RegExp _greetingName = RegExp(
  r"((?<![A-Za-z])(?:[Hh]i|[Hh]ello|[Hh]ey|[Dd]ear|G'?day|g'?day|[Gg]ood (?:morning|afternoon|evening))[ ,]+)"
  '($_titled$_nameWord(?: $_nameWord)?)',
);
final RegExp _signOffName = RegExp(
  r'((?<![A-Za-z])(?:[Kk]ind [Rr]egards|[Bb]est [Rr]egards|[Ww]arm [Rr]egards|[Rr]egards|[Tt]hanks|[Tt]hank you|[Cc]heers|[Yy]ours sincerely|[Ss]incerely|[Yy]ours truly|[Bb]est wishes|[Ll]ove) *,?\s+)'
  '($_titled$_nameWord(?: $_nameWord)?)',
);
final RegExp _nameBeforeAddress = RegExp(
  '(^|[\\n,.:;] *)($_nameWord(?: $_nameWord){1,2})(?=,? *\\[ADDRESS\\])',
);

/// Words that follow "Hi"/"Love" but are not personal names.
// DECISION: family words stay visible ("Hi Mum" is a key scam signal for the
// rules), as do generic forms of address ("Dear Customer").
const Set<String> _notNames = {
  // family
  'mum', 'mom', 'mummy', 'mother', 'dad', 'daddy', 'father', 'nan', 'nana',
  'nanna', 'gran', 'grandma', 'grandpa', 'granny', 'pop', 'poppy', 'son',
  'daughter', 'sis', 'sister', 'bro', 'brother', 'darling', 'love', 'sweetie',
  'honey', 'mate', 'aunty', 'auntie', 'uncle',
  // generic
  'customer', 'customers', 'client', 'sir', 'madam', 'member', 'members',
  'valued', 'user', 'team', 'there', 'all', 'friend', 'friends', 'everyone',
  'everybody', 'account', 'holder', 'cardholder', 'folks', 'guys', 'you',
  'the', 'your', 'our', 'we', 'i', 'it', 'this', 'please', 'call', 'from',
  'for', 'again', 'support', 'service', 'services',
};

/// Second words that end a name ("Hi Margaret Your account…" → "Margaret").
String? _trimName(String captured) {
  final words = captured.split(' ');
  final titled = RegExp(r'^(Mr|Mrs|Ms|Miss|Mx|Dr|Prof)\.?$').hasMatch(words[0]);
  final first = titled ? 1 : 0;
  if (words.length <= first) return null;
  var end = words.length;
  for (var i = first + 1; i < words.length; i++) {
    if (_notNames.contains(words[i].toLowerCase())) {
      end = i;
      break;
    }
  }
  return words.sublist(0, end).join(' ');
}

bool _notAName(String name, Set<String> brands) {
  final words = name
      .split(' ')
      .where((w) => !RegExp(r'^(Mr|Mrs|Ms|Miss|Mx|Dr|Prof)\.?$').hasMatch(w))
      .toList();
  if (words.isEmpty) return true;
  final firstLower = words.first.toLowerCase();
  if (_notNames.contains(firstLower)) return true;
  // All-caps words are acronyms or brands ("NAB", "ATO"), not names.
  if (words.any((w) => w.length >= 2 && w == w.toUpperCase())) return true;
  final mf = matchForm(name);
  final compact = mf.replaceAll(' ', '');
  return brands.any(
    (b) =>
        compact == b ||
        RegExp('(?<![a-z])${RegExp.escape(b)}(?![a-z])').hasMatch(mf),
  );
}

Set<String> _brandForms(Map<String, List<String>> aliases) => {
  for (final list in aliases.values)
    for (final a in list) ...[
      a.toLowerCase(),
      a.toLowerCase().replaceAll(' ', ''),
    ],
};
