import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/facts/directory.dart';

void main() {
  late OfficialDirectory dir;
  late BrandTokens brands;

  setUpAll(() {
    dir = OfficialDirectory.fromJson(
        File('assets/data/directory/entities.json').readAsStringSync());
    brands = BrandTokens.fromJson(
        File('assets/data/brands/brand_tokens.json').readAsStringSync());
  });

  group('data integrity', () {
    test('has ~20 entities with unique ids', () {
      expect(dir.entities.length, greaterThanOrEqualTo(20));
      final ids = dir.entities.map((e) => e.id).toSet();
      expect(ids.length, dir.entities.length);
    });

    test('every never_does value is in the vocabulary (no typos)', () {
      expect(dir.unknownNeverDoes(), isEmpty);
    });

    test('every entity has a source URL and at least one official domain', () {
      for (final e in dir.entities) {
        expect(e.source, startsWith('https://'), reason: e.id);
        expect(e.officialDomains, isNotEmpty, reason: e.id);
      }
    });

    test('every entity has brand tokens', () {
      for (final e in dir.entities) {
        expect(brands.tokens.containsKey(e.id), isTrue, reason: e.id);
      }
    });
  });

  group('claimed entity', () {
    test('finds brand by alias, whole words only', () {
      expect(dir.findClaimedEntity('CommBank: your account is locked'),
          'commbank');
      expect(dir.findClaimedEntity('Message from the Australian Taxation Office'),
          'ato');
      expect(dir.findClaimedEntity('Your Centrelink payment'),
          'services_australia');
      expect(dir.findClaimedEntity('see you at the cbd tomorrow'), isNull);
      expect(dir.findClaimedEntity('snabble rewards'), isNull);
    });

    test('prefers the longest alias', () {
      expect(dir.findClaimedEntity('Commonwealth Bank alert'), 'commbank');
    });
  });

  group('official domains', () {
    test('official domain and its subdomains pass', () {
      expect(dir.isOfficialDomain('commbank', 'commbank.com.au'), isTrue);
      expect(dir.isOfficialDomain('commbank', 'www.commbank.com.au'), isTrue);
      expect(dir.isOfficialDomain('ato', 'online.ato.gov.au'), isTrue);
    });

    test('lookalikes and suffix tricks fail', () {
      expect(dir.isOfficialDomain('commbank', 'commbank-secure-au.help'),
          isFalse);
      expect(dir.isOfficialDomain('commbank', 'commbank.com.au.evil.help'),
          isFalse);
      expect(dir.isOfficialDomain('commbank', 'xcommbank.com.au'), isFalse);
      expect(dir.isOfficialDomain('ato', 'ato-gov.au'), isFalse);
    });

    test('ownerOfDomain', () {
      expect(dir.ownerOfDomain('auspost.com.au'), 'auspost');
      expect(dir.ownerOfDomain('auspost-redelivery.top'), isNull);
    });
  });

  group('official channel (safety)', () {
    test('unverified phone numbers are NOT exposed by default', () {
      final ch = dir.officialChannel('commbank')!;
      final e = dir.byId('commbank')!;
      final anyVerified = e.officialPhones.any((p) => p.isVerified);
      if (!anyVerified) {
        expect(ch.phone, isNull);
        expect(ch.verifiedAt, 'unverified');
      }
      expect(ch.app, 'CommBank app');
      expect(ch.website, 'https://commbank.com.au');
    });

    test('allowUnverified exposes the candidate number (debug/demo only)', () {
      final ch = dir.officialChannel('commbank', allowUnverified: true)!;
      expect(ch.phone, isNotNull);
    });

    test('verified number is exposed', () {
      final d = OfficialDirectory.fromJson('''
        {"version":"t","entities":[{"id":"x","display_name":"X Bank","names":["x bank"],
         "category":"bank","official_domains":["x.com.au"],
         "official_phones":[{"number":"13 00 00","purpose":"g","verified_at":"2026-12-05"}],
         "official_apps":[],"never_does":[],"source":"https://x.com.au","verified_at":"2026-12-05"}]}
      ''');
      expect(d.officialChannel('x')!.phone, '13 00 00');
      expect(d.officialChannel('x')!.verifiedAt, '2026-12-05');
    });

    test('isListedNumber ignores formatting', () {
      expect(dir.isListedNumber('ato', '132861'), isTrue);
      expect(dir.isListedNumber('ato', '+61 2 9999 9999'), isFalse);
    });
  });

  group('generated invariant rules', () {
    test('one rule per entity × never_does, all floor STOP', () {
      final rules = dir.generatedInvariantRules();
      final expected =
          dir.entities.fold<int>(0, (n, e) => n + e.neverDoes.length);
      expect(rules.length, expected);
      for (final r in rules) {
        expect(r['type'], 'invariant');
        expect(r['floor'], 'STOP');
        expect((r['plain'] as String).contains('{name}'), isFalse);
        // Quoting the scammer's phrase "safe account" is fine; any other
        // "safe" would read as reassurance.
        final plain = (r['plain'] as String)
            .toLowerCase()
            .replaceAll('"safe account"', '');
        expect(plain.contains('safe'), isFalse,
            reason: 'no "safe" reassurance wording: ${r['plain']}');
      }
    });

    test('CommBank OTP rule has the expected shape', () {
      final r = dir
          .generatedInvariantRules()
          .firstWhere((r) => r['id'] == 'INV_DIR_COMMBANK_ASK_OTP');
      expect(r['match'], {
        'all': [
          {'claimed_brand': 'commbank'},
          {'asks_contains': 'otp'},
        ]
      });
      expect(r['plain'],
          'CommBank never asks you to tell them a code sent to your phone.');
      expect(r['modality'], ['text', 'call']);
    });

    test('ATO sentence is capitalised', () {
      final r = dir
          .generatedInvariantRules()
          .firstWhere((r) => r['id'] == 'INV_DIR_ATO_THREATEN_ARREST');
      expect(r['plain'], startsWith('The ATO never'));
    });
  });

  group('brand tokens', () {
    test('finds brand inside unofficial domains', () {
      expect(brands.brandIn('commbank-secure-au.help'), 'commbank');
      expect(brands.brandIn('auspost-redelivery.top'), 'auspost');
      expect(brands.brandIn('mygov-refund.info'), 'mygov');
    });

    test('short tokens need a whole label part', () {
      expect(brands.brandIn('nab-verify.com'), 'nab');
      expect(brands.brandIn('snabble.com'), isNull);
      expect(brands.brandIn('tomato.com'), isNull); // contains "ato"
    });
  });
}
