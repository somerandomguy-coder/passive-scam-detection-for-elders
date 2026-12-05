// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// Small, dependency-free helpers for spotting disguised domains:
//   * punycode decoding (RFC 3492), so `xn--cmmbank-8of` reads as `cοmmbank`
//   * a confusables "skeleton" (a tiny subset of Unicode TR39), so a Greek ο,
//     a Cyrillic а, `rn` or `0` all collapse to the Latin letter they imitate
//   * Levenshtein edit distance

/// Decodes one punycode label body (without the `xn--` prefix).
/// Throws [FormatException] on bad input.
String punycodeDecode(String input) {
  const base = 36, tMin = 1, tMax = 26, initialBias = 72, initialN = 128;
  final output = <int>[];
  var n = initialN, i = 0, bias = initialBias;

  final b = input.lastIndexOf('-');
  if (b > 0) {
    for (final cu in input.substring(0, b).codeUnits) {
      if (cu >= 0x80) throw const FormatException('non-basic code point');
      output.add(cu);
    }
  }
  var idx = b > 0 ? b + 1 : 0;
  while (idx < input.length) {
    final oldI = i;
    var w = 1;
    for (var k = base;; k += base) {
      if (idx >= input.length) throw const FormatException('truncated');
      final digit = _punyDigit(input.codeUnitAt(idx++));
      if (digit >= base) throw const FormatException('bad digit');
      i += digit * w;
      final t = k <= bias ? tMin : (k >= bias + tMax ? tMax : k - bias);
      if (digit < t) break;
      w *= base - t;
      if (w > 0x7fffffff) throw const FormatException('overflow');
    }
    bias = _adapt(i - oldI, output.length + 1, oldI == 0);
    n += i ~/ (output.length + 1);
    if (n > 0x10ffff) throw const FormatException('code point out of range');
    i %= output.length + 1;
    output.insert(i, n);
    i++;
  }
  return String.fromCharCodes(output);
}

int _punyDigit(int cu) {
  if (cu >= 0x30 && cu <= 0x39) return cu - 22; // '0'..'9' → 26..35
  if (cu >= 0x41 && cu <= 0x5a) return cu - 0x41; // 'A'..'Z'
  if (cu >= 0x61 && cu <= 0x7a) return cu - 0x61; // 'a'..'z'
  return 36;
}

int _adapt(int delta, int numPoints, bool first) {
  delta = first ? delta ~/ 700 : delta ~/ 2;
  delta += delta ~/ numPoints;
  var k = 0;
  while (delta > ((36 - 1) * 26) ~/ 2) {
    delta ~/= 36 - 1;
    k += 36;
  }
  return k + (36 * delta) ~/ (delta + 38);
}

/// Decodes every `xn--` label in [host]. Labels that fail to decode are kept
/// as they are. Returns the host lowercased.
String decodeHost(String host) => host
    .toLowerCase()
    .split('.')
    .map((label) {
      if (!label.startsWith('xn--')) return label;
      try {
        return punycodeDecode(label.substring(4));
      } on FormatException {
        return label;
      }
    })
    .join('.');

bool hasPunycode(String host) =>
    host.toLowerCase().split('.').any((l) => l.startsWith('xn--'));

/// Single characters that imitate a Latin letter. Cyrillic and Greek
/// lookalikes, a few accented letters, and digits used as letters.
const Map<String, String> _confusables = {
  // Cyrillic
  'а': 'a', 'в': 'b', 'е': 'e', 'ё': 'e', 'к': 'k', 'м': 'm', 'н': 'h',
  'о': 'o', 'р': 'p', 'с': 'c', 'т': 't', 'у': 'y', 'х': 'x', 'і': 'i',
  'ї': 'i', 'ј': 'j', 'ѕ': 's', 'ԁ': 'd', 'һ': 'h', 'ӏ': 'l', 'ԛ': 'q',
  'ԝ': 'w', 'ү': 'y', 'ɡ': 'g',
  // Greek
  'α': 'a', 'β': 'b', 'ε': 'e', 'η': 'n', 'ι': 'i', 'κ': 'k', 'ν': 'v',
  'ο': 'o', 'ρ': 'p', 'τ': 't', 'υ': 'u', 'χ': 'x', 'ω': 'w', 'ϲ': 'c',
  // Latin with marks, and other Latin lookalikes
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a',
  'ç': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ì': 'i',
  'í': 'i', 'î': 'i', 'ï': 'i', 'ı': 'i', 'ł': 'l', 'ñ': 'n', 'ò': 'o',
  'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ō': 'o', 'ù': 'u',
  'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ý': 'y', 'ÿ': 'y', 'ß': 'ss',
  // Digits pretending to be letters
  '0': 'o', '1': 'l',
};

/// Collapses lookalike characters so `cοmmbank` (Greek ο), `c0mmbank` and
/// `cornmbank` all become `commbank`. Compare skeletons, never show them.
String skeleton(String s) {
  final buf = StringBuffer();
  for (final rune in s.toLowerCase().runes) {
    final ch = String.fromCharCode(rune);
    buf.write(_confusables[ch] ?? ch);
  }
  return buf.toString().replaceAll('rn', 'm').replaceAll('vv', 'w');
}

/// Classic Levenshtein distance. Stops early and returns [max] + 1 once the
/// distance is known to exceed [max].
int levenshtein(String a, String b, {int max = 1 << 30}) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var prev = List<int>.generate(b.length + 1, (j) => j);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0);
    cur[0] = i;
    var rowMin = cur[0];
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      final v = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost]
          .reduce((x, y) => x < y ? x : y);
      cur[j] = v;
      if (v < rowMin) rowMin = v;
    }
    if (rowMin > max) return max + 1;
    prev = cur;
  }
  return prev[b.length];
}
