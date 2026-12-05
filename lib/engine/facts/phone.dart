// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// Light phone-number parsing (no libphonenumber dependency): country from the
// calling code, and Australian number types. Good enough for "is this an
// overseas number?" and "is this one of the bank's listed numbers?".
//
// Emits:
//   F_FOREIGN_SENDER_FOR_AU_BRAND  points 3, when the message claims a
//                                  directory organisation but came from an
//                                  overseas number.
//   F_CALLER_NUMBER_MATCHES        points 0, NO offsets. Caller ID can be
//                                  faked, so a match never lowers risk
//                                  (AGENTS.md rule 7). It only adds a warning.
import '../models.dart';
import 'directory.dart';
import 'fact_checker.dart';
import 'fact_copy.dart';

enum AuNumberType {
  mobile, // 04xx xxx xxx
  landline, // 02/03/07/08 xxxx xxxx
  local13, // 13 xx xx
  local1300, // 1300 xxx xxx
  freecall1800, // 1800 xxx xxx
  premium19, // 19xx: premium SMS / calls
  unknown,
}

class ParsedPhone {
  /// ISO 3166 alpha-2, e.g. AU, PH. Null when the calling code is not in our
  /// small table (it is still known to be overseas when [isInternational]).
  final String? country;

  /// True when the number was written with an international prefix that is
  /// not +61.
  final bool isInternational;

  /// AU national form with leading 0 (e.g. 0412345678, 132221), or the
  /// digits after the calling code for overseas numbers.
  final String national;
  final String callingCode;
  final AuNumberType auType;

  const ParsedPhone({
    required this.country,
    required this.isInternational,
    required this.national,
    required this.callingCode,
    this.auType = AuNumberType.unknown,
  });

  bool get isAu => callingCode == '61';
  String get e164 => '+$callingCode${isAu ? national.replaceFirst(RegExp(r'^0'), '') : national}';
}

/// Parses [raw]. Returns null for things that are not phone numbers, such as
/// an alphanumeric sender ID ("CommBank") or an empty string.
ParsedPhone? parsePhone(String? raw) {
  if (raw == null) return null;
  final s = raw.trim();
  if (s.isEmpty || RegExp(r'[A-Za-z]').hasMatch(s)) return null;
  var digits = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 6 || digits.length > 19) return null;

  var international = s.startsWith('+');
  if (!international && digits.startsWith('0011')) {
    // Australian international dialling prefix.
    digits = digits.substring(4);
    international = true;
  } else if (!international &&
      digits.startsWith('00') &&
      digits.length > 10) {
    digits = digits.substring(2);
    international = true;
  }

  if (digits.length > 15) return null; // E.164 maximum

  if (international) {
    final cc = _callingCode(digits);
    final rest = digits.substring(cc.length);
    if (cc == '61') {
      final national = rest.startsWith('1') ? rest : '0$rest';
      return ParsedPhone(
        country: 'AU',
        isInternational: false,
        national: national,
        callingCode: '61',
        auType: _auType(national),
      );
    }
    return ParsedPhone(
      country: _countries[cc],
      isInternational: true,
      national: rest,
      callingCode: cc,
    );
  }

  // No international prefix: read it as an Australian number.
  final type = _auType(digits);
  if (type == AuNumberType.unknown) return null;
  return ParsedPhone(
    country: 'AU',
    isInternational: false,
    national: digits,
    callingCode: '61',
    auType: type,
  );
}

/// True when [a] and [b] are the same number in any formatting
/// ("+61 13 2221" == "13 2221", "+61 412 345 678" == "0412 345 678").
bool samePhone(String a, String b) {
  final pa = parsePhone(a), pb = parsePhone(b);
  if (pa == null || pb == null) return false;
  return pa.e164 == pb.e164;
}

AuNumberType _auType(String n) {
  if (RegExp(r'^04\d{8}$').hasMatch(n)) return AuNumberType.mobile;
  if (RegExp(r'^0[2378]\d{8}$').hasMatch(n)) return AuNumberType.landline;
  if (RegExp(r'^13\d{4}$').hasMatch(n)) return AuNumberType.local13;
  if (RegExp(r'^1300\d{6}$').hasMatch(n)) return AuNumberType.local1300;
  if (RegExp(r'^1800\d{6}$').hasMatch(n)) return AuNumberType.freecall1800;
  if (RegExp(r'^19\d{4,8}$').hasMatch(n)) return AuNumberType.premium19;
  return AuNumberType.unknown;
}

String _callingCode(String digits) {
  for (final len in [3, 2, 1]) {
    if (digits.length > len && _countries.containsKey(digits.substring(0, len))) {
      return digits.substring(0, len);
    }
  }
  // Unknown code: treat the first digit as the code so the number is still
  // known to be overseas (+61 is always in the table above).
  return digits.substring(0, 1);
}

/// Calling codes we see most in scams reaching Australia, plus neighbours.
const Map<String, String> _countries = {
  '61': 'AU', '64': 'NZ', '1': 'US', '44': 'GB', '63': 'PH', '91': 'IN',
  '92': 'PK', '880': 'BD', '86': 'CN', '852': 'HK', '853': 'MO', '886': 'TW',
  '62': 'ID', '60': 'MY', '65': 'SG', '66': 'TH', '84': 'VN', '855': 'KH',
  '95': 'MM', '856': 'LA', '81': 'JP', '82': 'KR', '7': 'RU', '33': 'FR',
  '49': 'DE', '34': 'ES', '39': 'IT', '31': 'NL', '27': 'ZA', '234': 'NG',
  '233': 'GH', '254': 'KE', '255': 'TZ', '256': 'UG', '971': 'AE',
  '966': 'SA', '94': 'LK', '977': 'NP', '20': 'EG', '90': 'TR', '55': 'BR',
  '52': 'MX', '675': 'PG', '679': 'FJ',
};

class PhoneChecker implements FactChecker {
  final OfficialDirectory directory;
  final FactCopy copy;

  PhoneChecker(this.directory, {this.copy = FactCopy.defaults});

  @override
  Future<List<FactHit>> check(Indicators indicators) async =>
      checkSync(indicators);

  // DECISION: Indicators has no separate caller-number field, so for calls
  // we read Indicators.senderRaw (Builder A copies CheckInput.callerNumber
  // into it). See docs/contracts/fact-checkers.md.
  List<FactHit> checkSync(Indicators ind) {
    final claimed = ind.claimedBrand;
    if (claimed == null) return const [];
    final entity = directory.byId(claimed);
    if (entity == null) return const [];

    final hits = <FactHit>[];
    final parsed = parsePhone(ind.senderRaw);
    final overseas = parsed != null
        ? parsed.isInternational
        : (ind.senderCountry != null && ind.senderCountry != 'AU');
    if (overseas) {
      hits.add(FactHit(
        id: 'F_FOREIGN_SENDER_FOR_AU_BRAND',
        points: 3,
        // Same signal as Builder A's H_FOREIGN_SENDER_AU rule. Replacing it
        // (equal points) keeps the total the same if both fire.
        offsets: const ['H_FOREIGN_SENDER_AU'],
        plain: copy.get('F_FOREIGN_SENDER_FOR_AU_BRAND', {'name': entity.displayName}),
      ));
    }

    final sender = ind.senderRaw;
    if (sender != null &&
        entity.officialPhones.any((p) => samePhone(p.number, sender))) {
      hits.add(FactHit(
        id: 'F_CALLER_NUMBER_MATCHES',
        points: 0,
        // No offsets, on purpose: caller ID can be spoofed.
        plain: copy.get('F_CALLER_NUMBER_MATCHES', {'name': entity.displayName}),
      ));
    }
    return hits;
  }
}
