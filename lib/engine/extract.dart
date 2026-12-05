// Pure Dart: do not import package:flutter here. Owner: Builder A.
//
// Tier-1 step 3 (docs/02 §1): pull structured indicators out of the message.
//
// DECISION: extract() is meant to run on normalise() output BEFORE redaction,
// in memory only. Redaction replaces body phone numbers with [PHONE], but the
// numbers are evidence that Builder B's phone checks need. Only the redacted
// text is ever displayed, stored, logged or sent anywhere (AGENTS.md rule 4).
import 'dart:convert';

import 'models.dart';
import 'normalise.dart';

// ---------------------------------------------------------------------------
// Brands
// ---------------------------------------------------------------------------

/// Built-in brand aliases, keyed by directory entity id (same ids as
/// assets/data/brands/brand_tokens.json). Multi-word aliases match as phrases
/// in the message text.
// DECISION: built-in fallback, as the A1 task allows. lib/engine cannot use
// rootBundle, so the app/tests load brand_tokens.json and pass it in via
// parseBrandTokens() + extract(brandAliases: …); these spaced aliases are
// merged in so "Commonwealth Bank" still matches the compact token list.
const Map<String, List<String>> kDefaultBrandAliases = {
  'commbank': ['commbank', 'commonwealth bank', 'netbank'],
  'nab': ['nab', 'national australia bank'],
  'westpac': ['westpac'],
  'anz': ['anz'],
  'ato': ['ato', 'australian taxation office', 'tax office'],
  'mygov': ['mygov', 'my gov'],
  'services_australia': ['centrelink', 'services australia'],
  'medicare': ['medicare'],
  'auspost': ['australia post', 'auspost', 'aus post'],
  'linkt': ['linkt'],
  'telstra': ['telstra'],
  'optus': ['optus'],
};

/// Parses Builder B's brand_tokens.json (`{"tokens": {id: [token, …]}}`) and
/// merges it with [kDefaultBrandAliases]. Returns the defaults if the JSON is
/// missing or malformed: a bad data file must never crash a check.
Map<String, List<String>> parseBrandTokens(String? json) {
  final merged = <String, Set<String>>{
    for (final e in kDefaultBrandAliases.entries) e.key: {...e.value},
  };
  if (json != null) {
    try {
      final tokens =
          (jsonDecode(json) as Map<String, dynamic>)['tokens']
              as Map<String, dynamic>;
      for (final e in tokens.entries) {
        merged
            .putIfAbsent(e.key, () => <String>{})
            .addAll((e.value as List).map((t) => t.toString().toLowerCase()));
      }
    } catch (_) {
      // Fall back to the defaults.
    }
  }
  return {for (final e in merged.entries) e.key: e.value.toList()};
}

/// Brand token in a domain. Tokens shorter than 4 characters (nab, anz, ato)
/// must equal a whole hyphen/dot-separated part, per brand_tokens.json's
/// short_token_policy, so "snabble.com" does not match "nab".
String? brandTokenInDomain(
  String registeredDomain,
  Map<String, List<String>> aliases,
) {
  final host = matchForm(registeredDomain);
  final parts = host.split(RegExp(r'[.\-]'));
  for (final list in aliases.values) {
    for (final alias in list) {
      final token = alias.replaceAll(' ', '');
      if (token.isEmpty) continue;
      if (token.length < 4 ? parts.contains(token) : host.contains(token)) {
        return token;
      }
    }
  }
  return null;
}

String? _claimedBrand(String mf, Map<String, List<String>> aliases) {
  // Earliest mention wins ("CommBank: … via NAB" → commbank).
  String? best;
  var bestAt = 1 << 30;
  final compact = mf.replaceAll(RegExp(r'[\s\-]'), '');
  for (final e in aliases.entries) {
    for (final alias in e.value) {
      final m = RegExp('(?<![a-z0-9])${RegExp.escape(alias)}(?![a-z0-9])')
          .firstMatch(mf);
      var at = m?.start;
      // Long compact tokens ("australiapost") may be written with spaces.
      if (at == null && alias.length >= 8 && !alias.contains(' ')) {
        final c = compact.indexOf(alias);
        if (c >= 0) at = c; // position is approximate; fine for ordering
      }
      if (at != null && at < bestAt) {
        bestAt = at;
        best = e.key;
      }
    }
  }
  return best;
}

// ---------------------------------------------------------------------------
// URLs and domains
// ---------------------------------------------------------------------------

/// Two-level public suffixes we care about (small bundled PSL subset).
const Set<String> _multiSuffixes = {
  'com.au',
  'net.au',
  'org.au',
  'gov.au',
  'edu.au',
  'id.au',
  'asn.au',
  'co.uk',
  'org.uk',
  'gov.uk',
  'ac.uk',
  'co.nz',
  'org.nz',
  'govt.nz',
  'co.in',
  'com.sg',
  'com.hk',
  'com.cn',
  'com.ph',
  'com.my',
  'co.jp',
  'co.za',
  'com.br',
};

/// Single-level TLDs recognised for bare domains (no http:// or www.).
/// URLs with a scheme or www. are accepted with any TLD.
const Set<String> _tlds = {
  'com',
  'net',
  'org',
  'info',
  'biz',
  'gov',
  'edu',
  'io',
  'co',
  'me',
  'tv',
  'cc',
  'app',
  'dev',
  'xyz',
  'top',
  'online',
  'site',
  'shop',
  'store',
  'help',
  'link',
  'live',
  'club',
  'icu',
  'vip',
  'buzz',
  'support',
  'win',
  'click',
  'pro',
  'cloud',
  'host',
  'website',
  'services',
  'center',
  'today',
  'au',
  'uk',
  'nz',
  'us',
  'ca',
  'in',
  'cn',
  'ph',
  'sg',
  'hk',
  'my',
  'id',
  'ru',
  'tk',
  'ml',
  'ga',
  'cf',
  'gq',
  'pw',
  'ws',
  'ly',
  'gl',
  'to',
  'su',
};

/// Candidate URL spans: scheme URLs, www. hosts, and bare host.tld[/path].
final RegExp _urlCandidate = RegExp(
  r'(?:https?://|www\.)[^\s<>"]+'
  r'|(?<![\w@.\-])(?:[a-z0-9¡-￿](?:[a-z0-9¡-￿\-]*[a-z0-9¡-￿])?\.)+[a-z]{2,24}(?:/[^\s<>"]*)?',
  caseSensitive: false,
);

const String _trailingPunct = '.,;:!?)]}\'"';

/// A URL found in text, with its character span.
class UrlSpan {
  final int start;
  final int end;
  final String url;
  final String host;
  const UrlSpan(this.start, this.end, this.url, this.host);
}

/// Finds URLs in [text]. Shared with redact() so URLs are never redacted.
List<UrlSpan> findUrls(String text) {
  final out = <UrlSpan>[];
  for (final m in _urlCandidate.allMatches(text)) {
    var url = m[0]!;
    while (url.isNotEmpty && _trailingPunct.contains(url[url.length - 1])) {
      url = url.substring(0, url.length - 1);
    }
    final hasScheme = RegExp(
      r'^(?:https?://|www\.)',
      caseSensitive: false,
    ).hasMatch(url);
    final host = _hostOf(url);
    if (host.isEmpty || !host.contains('.')) continue;
    if (!hasScheme) {
      // Bare domain: only accept known TLDs, to skip "e.g." or "Mr.Smith".
      final tld = host.split('.').last;
      if (!_tlds.contains(tld) && !_multiSuffixes.contains(_lastTwo(host))) {
        continue;
      }
    }
    out.add(UrlSpan(m.start, m.start + url.length, url, host));
  }
  return out;
}

String _hostOf(String url) {
  var s = url.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
  s = s.split(RegExp(r'[/?#]')).first;
  s = s.split('@').last; // drop user-info ("https://commbank.com.au@evil.xyz")
  s = s.split(':').first; // drop port
  return s.toLowerCase();
}

String _lastTwo(String host) {
  final l = host.split('.');
  return l.length >= 2 ? '${l[l.length - 2]}.${l.last}' : host;
}

final RegExp _ipv4 = RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$');

UrlIndicator _toIndicator(UrlSpan u, Map<String, List<String>> aliases) {
  final host = u.host.startsWith('www.') ? u.host.substring(4) : u.host;
  final isIp = _ipv4.hasMatch(host);
  final labels = host.split('.');
  String suffix;
  String registered;
  if (isIp) {
    suffix = '';
    registered = host;
  } else if (labels.length >= 3 && _multiSuffixes.contains(_lastTwo(host))) {
    suffix = _lastTwo(host);
    registered = labels.sublist(labels.length - 3).join('.');
  } else {
    suffix = labels.last;
    registered = labels.length >= 2
        ? labels.sublist(labels.length - 2).join('.')
        : host;
  }
  // DECISION: a raw non-ASCII host (IDN not yet in xn-- form) is flagged like
  // punycode, since a browser would convert it to xn--.
  final isPunycode =
      labels.any((l) => l.startsWith('xn--')) ||
      host.runes.any((r) => r > 0x7F);
  return UrlIndicator(
    url: u.url,
    registeredDomain: registered,
    // DECISION: tld holds the public suffix ("com.au", "help"), not just the
    // last label, so rules can tell .com.au from .au.
    tld: suffix,
    isPunycode: isPunycode,
    brandTokenInDomain: isIp ? null : brandTokenInDomain(registered, aliases),
  );
}

// ---------------------------------------------------------------------------
// Phones and sender
// ---------------------------------------------------------------------------

/// AU numbers: +61/0 landline and mobile, 13/1300/1800; and international
/// +CC numbers. Shared with redact().
final List<RegExp> phonePatterns = [
  RegExp(
    r'(?<![\w+$.,])(?:\+61[ \-]?\(?0?\)?|\(?0)[2-478]\)?(?:[ \-]?\d){8}(?!\d)',
  ),
  RegExp(r'(?<![\w+$.,])1[38]00(?:[ \-]?\d){6}(?!\d)'),
  RegExp(r'(?<![\w+$.,])13(?:[ \-]?\d){4}(?!\d)'),
  RegExp(
    r'(?<![\w+$.,])(?:\+|00)(?!61)[1-9]\d{0,2}(?:[ \-]?\(?\d\)?){6,12}(?!\d)',
  ),
];

/// Country calling codes → ISO 3166 alpha-2 (longest prefix wins).
// DECISION: a simple table for now (task A1); Builder B's phone.dart may
// replace it. +1 is NANP (US and Canada); we report "US".
const Map<String, String> _callingCodes = {
  '61': 'AU',
  '64': 'NZ',
  '63': 'PH',
  '44': 'GB',
  '1': 'US',
  '91': 'IN',
  '92': 'PK',
  '880': 'BD',
  '94': 'LK',
  '977': 'NP',
  '86': 'CN',
  '852': 'HK',
  '853': 'MO',
  '886': 'TW',
  '81': 'JP',
  '82': 'KR',
  '65': 'SG',
  '60': 'MY',
  '62': 'ID',
  '66': 'TH',
  '84': 'VN',
  '855': 'KH',
  '95': 'MM',
  '234': 'NG',
  '233': 'GH',
  '254': 'KE',
  '27': 'ZA',
  '20': 'EG',
  '971': 'AE',
  '966': 'SA',
  '90': 'TR',
  '7': 'RU',
  '380': 'UA',
  '49': 'DE',
  '33': 'FR',
  '39': 'IT',
  '34': 'ES',
  '31': 'NL',
  '353': 'IE',
  '55': 'BR',
  '52': 'MX',
  '679': 'FJ',
  '675': 'PG',
};

String _compactPhone(String s) {
  final plus = s.trimLeft().startsWith('+');
  var d = s.replaceAll(RegExp(r'\D'), '');
  if (!plus && d.startsWith('00')) return '+${d.substring(2)}';
  return plus ? '+$d' : d;
}

String? _countryOf(String compact) {
  if (compact.startsWith('+')) {
    final d = compact.substring(1);
    for (var len = 3; len >= 1; len--) {
      if (d.length > len && _callingCodes.containsKey(d.substring(0, len))) {
        return _callingCodes[d.substring(0, len)];
      }
    }
    return null;
  }
  // Domestic AU formats: 0X…, 13…, 1300/1800…
  if (RegExp(r'^(0[2-478]\d{8}|1[38]00\d{6}|13\d{4})$').hasMatch(compact)) {
    return 'AU';
  }
  return null;
}

/// "From: +63 917 555 0142" header line (as pasted from an SMS).
final RegExp senderLine = RegExp(
  r'^\s*(?:from|sender)\s*:\s*(.+)$',
  caseSensitive: false,
  multiLine: true,
);

// ---------------------------------------------------------------------------
// Asks and deadlines
// ---------------------------------------------------------------------------

/// Built-in ask phrases, matched against matchForm() text at word boundaries.
// DECISION: hard-coded for A1 only. Task A2 moves these into
// assets/data/lexicons/*.txt; extract(askPhrases: …) already accepts them.
const Map<String, List<String>> kDefaultAskPhrases = {
  'credential_login': [
    'log in',
    'login',
    'log on',
    'sign in',
    'signin',
    'password',
    'passcode',
    'username',
    'verify your account',
    'verify your identity',
    'confirm your details',
    'update your details',
    'confirm your account',
    'reactivate',
    'unlock your account',
    'restore access',
    'netbank login',
  ],
  'otp': [
    'verification code',
    'security code',
    'one time code',
    'one-time code',
    'one time password',
    'one-time password',
    'otp',
    'the code we sent',
    'code we sent',
    'code sent to',
    'read out the code',
    'read me the code',
    'tell me the code',
    'share the code',
    'pin number',
    'your pin',
    'netcode',
  ],
  'safe_account': [
    'safe account',
    'secure account',
    'protected account',
    'holding account',
    'move your money',
    'move your funds',
    'move your savings',
    'transfer your funds',
    'transfer your money to',
    'new account to protect',
  ],
  'remote_access': [
    'anydesk',
    'teamviewer',
    'team viewer',
    'quicksupport',
    'quick support',
    'rustdesk',
    'ultraviewer',
    'logmein',
    'supremo',
    'ammyy',
    'screen share',
    'share your screen',
    'screen sharing',
    'remote access',
    'remote desktop',
  ],
  'gift_card': [
    'gift card',
    'gift cards',
    'giftcard',
    'itunes card',
    'itunes cards',
    'google play card',
    'google play cards',
    'steam card',
    'apple gift card',
    'ebay gift card',
    'vanilla card',
  ],
  'crypto': [
    'bitcoin',
    'btc',
    'crypto',
    'cryptocurrency',
    'usdt',
    'tether',
    'ethereum',
    'bitcoin atm',
    'crypto atm',
    'coinbase',
    'binance',
    'wallet address',
  ],
  'payment': [
    'pay',
    'payment',
    'pay now',
    'payid',
    'bank transfer',
    'transfer',
    'deposit',
    'fee',
    'pay the fine',
    'unpaid fine',
    'outstanding',
    'unpaid',
    'overdue',
    'invoice',
    'bpay',
    'toll',
    'settle',
    'release fee',
    'customs fee',
    'redelivery fee',
  ],
  'personal_info': [
    'date of birth',
    'dob',
    'driver licence',
    'drivers licence',
    "driver's licence",
    'licence number',
    'passport',
    'tax file number',
    'tfn',
    'medicare number',
    'card number',
    'card details',
    'bank details',
    'account details',
    'account number',
    'personal details',
    'confirm your address',
    'update your address',
    'security question',
  ],
};

/// Verbs that, together with a link, mean "log in through this link".
final RegExp _verifyVerb = RegExp(
  r'(?<![a-z])(verify|confirm|update|unlock|reactivate|restore|validate|secure)(?![a-z])',
);
final RegExp _loginPath = RegExp(
  r'(login|log-in|logon|signin|sign-in|verify|secure|account|auth)',
  caseSensitive: false,
);

/// The part of a URL after the host ("/login?x=1"), so a path check never
/// matches the host name itself.
String _pathOf(String url) {
  final s = url.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
  final i = s.indexOf(RegExp(r'[/?#]'));
  return i < 0 ? '' : s.substring(i);
}

final List<RegExp> _deadlineNumeric = [
  RegExp(
    r'\b(?:within|in|next)\s+\d+\s*(?:hours?|hrs?|h|minutes?|mins?|days?)\b',
  ),
  RegExp(r'\bby\s+\d{1,2}(?::\d{2})?\s*(?:am|pm)\b'),
];
const List<String> _deadlinePhrases = [
  'today',
  'tonight',
  'immediately',
  'urgent',
  'urgently',
  'asap',
  'right away',
  'act now',
  'expires',
  'expire',
  'expiring',
  'by midnight',
  'last chance',
  'final notice',
  'final reminder',
  'final warning',
  'deadline',
  'before it is too late',
  'permanent closure',
  'permanently closed',
  'will be suspended',
  'will be closed',
  'will be cancelled',
  'will be blocked',
  'will be locked',
  'will be deactivated',
];

bool _hasPhrase(String mf, String phrase) {
  final p = matchForm(phrase);
  return RegExp('(?<![a-z0-9])${RegExp.escape(p)}(?![a-z0-9])').hasMatch(mf);
}

// ---------------------------------------------------------------------------
// extract()
// ---------------------------------------------------------------------------

/// Builds [Indicators] from a message.
///
/// [text] should be normalise() output (raw text is normalised again here,
/// so either is fine). [sender] is the SMS sender / caller id if known; if it
/// is null, a leading "From: …" line in the text is used instead.
/// [brandAliases] comes from parseBrandTokens(); [askPhrases] from lexicons.
Indicators extract(
  String text, {
  String? sender,
  Channel channel = Channel.unknown,
  Map<String, List<String>>? brandAliases,
  Map<String, List<String>> askPhrases = kDefaultAskPhrases,
}) {
  final aliases = brandAliases ?? kDefaultBrandAliases;
  var norm = normalise(text);

  // Sender: explicit, else a "From:" header line, which is then excluded from
  // the body so its number is not counted as a phone in the body.
  // DECISION: CheckInput has no SMS sender field yet (only callerNumber), so we
  // read a pasted "From:" line. Raised with the team; see A1 PR notes.
  var senderRaw = sender?.trim();
  final header = senderLine.firstMatch(norm);
  if (header != null) {
    senderRaw ??= header[1]!.trim();
    norm = norm.replaceRange(header.start, header.end, '');
  }
  String? senderCountry;
  if (senderRaw != null && senderRaw.isNotEmpty) {
    final looksLikePhone = RegExp(r'^[+\d][\d\s\-()]{4,}$').hasMatch(senderRaw);
    // DECISION: alphanumeric sender ids ("CommBank") and emails get no country
    // and senderIsAu=false: we can't verify them, and they can be spoofed.
    if (looksLikePhone) senderCountry = _countryOf(_compactPhone(senderRaw));
  }

  final urlSpans = findUrls(norm);
  final urls = [for (final u in urlSpans) _toIndicator(u, aliases)];

  // Phones in the body (not the sender, not inside URLs).
  final phones = <String>[];
  final taken = <List<int>>[
    for (final u in urlSpans) [u.start, u.end],
  ];
  for (final re in phonePatterns) {
    for (final m in re.allMatches(norm)) {
      if (taken.any((t) => m.start < t[1] && m.end > t[0])) continue;
      taken.add([m.start, m.end]);
      final p = _compactPhone(m[0]!);
      if (!phones.contains(p)) phones.add(p);
    }
  }

  final mf = matchForm(norm);
  final lower = norm.toLowerCase();

  final asks = <String>{};
  for (final e in askPhrases.entries) {
    if (e.value.any((p) => _hasPhrase(mf, p))) asks.add(e.key);
  }
  // A verify/confirm verb plus a link, or a login-looking link path, is an
  // ask to log in through that link (docs/02 §1: "Verify … /login").
  if (urlSpans.isNotEmpty &&
      (_verifyVerb.hasMatch(mf) ||
          urlSpans.any((u) => _loginPath.hasMatch(_pathOf(u.url))))) {
    asks.add('credential_login');
  }

  final hasDeadline =
      _deadlineNumeric.any((r) => r.hasMatch(lower)) ||
      _deadlinePhrases.any((p) => _hasPhrase(mf, p));

  return Indicators(
    senderRaw: senderRaw,
    senderCountry: senderCountry,
    senderIsAu: senderCountry == 'AU',
    claimedBrand: _claimedBrand(mf, aliases),
    urls: urls,
    phones: phones,
    asks: asks,
    hasDeadline: hasDeadline,
  );
}
