// Pure Dart: do not import package:flutter here. Owner: Builder A.
//
// Tier-1 step 1 (docs/02 §1): undo cheap obfuscation before anything else.
//
// Two forms come out of this file:
// - normalise(): cleaned text with the original case kept. Use it for display,
//   redaction, URL and phone extraction.
// - matchForm(): lowercase + de-leet + dotted-acronym collapse. Use it ONLY for
//   phrase/keyword matching. It deliberately mangles some digits and symbols,
//   so never extract URLs, phone numbers or amounts from it.

/// Invisible characters scammers insert to split words ("ac​count").
/// U+200B–U+200D and U+FEFF/U+2060 per the task; also soft hyphen, Mongolian
/// vowel separator and invisible math operators.
// DECISION: strip a few extra invisible code points beyond the task list. They
// have no visible effect, so stripping them can only help matching.
final RegExp _invisible = RegExp('[­᠎​-‍⁠-⁤﻿]');

/// Horizontal whitespace, including Unicode spaces that NFKC maps to U+0020.
final RegExp _hSpace = RegExp('[ \t\f\v   -   　]+');

const Map<String, String> _compat = {
  // Ligatures (NFKC decomposes these).
  'ﬀ': 'ff', 'ﬁ': 'fi', 'ﬂ': 'fl', 'ﬃ': 'ffi',
  'ﬄ': 'ffl', 'ﬅ': 'st', 'ﬆ': 'st',
  // Curly quotes (phones type these), so "don’t" matches "don't".
  '\u2018': "'",
  '\u2019': "'",
  '\u201C': '"',
  '\u201D': '"',
  // Common compatibility forms.
  '․': '.', '‥': '..', '…': '...',
  '™': 'TM', '№': 'No',
  '¹': '1', '²': '2', '³': '3',
};

/// NFKC-style cleanup without a Unicode-tables dependency:
/// fullwidth ASCII, mathematical alphanumerics (𝐂𝐨𝐦𝐦𝐁𝐚𝐧𝐤), circled letters,
/// ligatures and Unicode spaces are mapped to plain ASCII; invisible characters
/// are removed; runs of spaces collapse to one; line breaks are kept (single).
// DECISION: keep single line breaks instead of collapsing them to spaces, so a
// leading "From: …" sender line and the shape of the message survive for
// display and for extract().
String normalise(String raw) {
  final sb = StringBuffer();
  for (final rune in raw.runes) {
    sb.write(_mapRune(rune));
  }
  var s = sb.toString().replaceAll(_invisible, '');
  s = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  s = s.replaceAll(_hSpace, ' ');
  s = s.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).join('\n');
  return s;
}

String _mapRune(int r) {
  // Fullwidth ASCII variants U+FF01–U+FF5E → U+0021–U+007E.
  if (r >= 0xFF01 && r <= 0xFF5E) return String.fromCharCode(r - 0xFEE0);
  // Mathematical alphanumeric letters U+1D400–U+1D6A3: 13 styles × 52 letters.
  if (r >= 0x1D400 && r <= 0x1D6A3) {
    final i = (r - 0x1D400) % 52;
    return String.fromCharCode(i < 26 ? 0x41 + i : 0x61 + i - 26);
  }
  // Mathematical digits U+1D7CE–U+1D7FF: 5 styles × 10 digits.
  if (r >= 0x1D7CE && r <= 0x1D7FF) {
    return String.fromCharCode(0x30 + (r - 0x1D7CE) % 10);
  }
  // Circled letters Ⓐ–Ⓩ, ⓐ–ⓩ.
  if (r >= 0x24B6 && r <= 0x24CF) return String.fromCharCode(0x41 + r - 0x24B6);
  if (r >= 0x24D0 && r <= 0x24E9) return String.fromCharCode(0x61 + r - 0x24D0);
  final s = String.fromCharCode(r);
  return _compat[s] ?? s;
}

const Map<String, String> _leet = {
  '0': 'o',
  '1': 'i',
  '3': 'e',
  '4': 'a',
  '5': 's',
  '@': 'a',
  r'$': 's',
};

bool _isLetter(String c) => (c.compareTo('a') >= 0 && c.compareTo('z') <= 0);
bool _isDigit(String c) => c.compareTo('0') >= 0 && c.compareTo('9') <= 0;

/// Dotted single letters: "a.t.o" → "ato", "p.a.y.i.d" → "payid".
final RegExp _dottedLetters = RegExp(
  r'(?<![a-z0-9])[a-z](?:\.[a-z])+(?![a-z0-9])',
);

/// Lowercase, de-leet and collapse dotted acronyms, for phrase matching only.
///
/// `acc0unt` → `account`, `P@yID` → `payid`, `A.T.O` → `ato`.
// DECISION: a leet character is only mapped when it touches a letter and does
// not touch a plain digit. Context-free mapping would turn "within 24 hours"
// into "within 2a hours" and break deadline phrases. "1" maps to "i" (the
// task allows i or l; "i" is the more common substitution, e.g. "l1nk").
// Lexicon phrases must also be passed through matchForm() so both sides agree.
String matchForm(String s) {
  final lower = normalise(s).toLowerCase();
  final chars = lower.split('');
  final out = StringBuffer();
  for (var i = 0; i < chars.length; i++) {
    final c = chars[i];
    final mapped = _leet[c];
    if (mapped == null) {
      out.write(c);
      continue;
    }
    final prev = i > 0 ? chars[i - 1] : '';
    final next = i + 1 < chars.length ? chars[i + 1] : '';
    bool plainDigit(String x) => _isDigit(x) && !_leet.containsKey(x);
    final touchesLetter =
        _isLetter(prev) ||
        _isLetter(next) ||
        // Runs of leet chars inside a word ("b1tc01n"): look one further.
        (_leet.containsKey(prev) && i > 1 && _isLetter(chars[i - 2])) ||
        (_leet.containsKey(next) &&
            i + 2 < chars.length &&
            _isLetter(chars[i + 2]));
    if (touchesLetter && !plainDigit(prev) && !plainDigit(next)) {
      out.write(mapped);
    } else {
      out.write(c);
    }
  }
  return out.toString().replaceAllMapped(
    _dottedLetters,
    (m) => m[0]!.replaceAll('.', ''),
  );
}
