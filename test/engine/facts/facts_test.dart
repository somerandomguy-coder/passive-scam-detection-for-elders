import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/facts/facts.dart';
import 'package:pausentry/engine/models.dart';

void main() {
  late CompositeFactChecker facts;

  setUpAll(() {
    facts = buildFactChecker(
      directoryJson:
          File('assets/data/directory/entities.json').readAsStringSync(),
      brandTokensJson:
          File('assets/data/brands/brand_tokens.json').readAsStringSync(),
      feedTexts: [for (final p in feedAssetPaths) File(p).readAsStringSync()],
      // No http client: offline, no domain-age lookups.
    );
  });

  test('docs §1 CommBank SMS: feed hit, foreign sender, brand token', () async {
    final hits = await facts.check(const Indicators(
      senderRaw: '+63 917 555 0142',
      senderCountry: 'PH',
      claimedBrand: 'commbank',
      urls: [
        UrlIndicator(
          url: 'https://commbank-secure-au.help/login',
          registeredDomain: 'commbank-secure-au.help',
          tld: 'help',
          brandTokenInDomain: 'commbank',
        ),
      ],
      asks: {'credential_login'},
    ));
    final ids = hits.map((h) => h.id).toSet();
    expect(ids, containsAll(['F_FEED_HIT', 'F_FOREIGN_SENDER_FOR_AU_BRAND']));
    expect(hits.firstWhere((h) => h.id == 'F_FEED_HIT').floor, Band.stop);
    expect(ids, isNot(contains('F_URL_IS_OFFICIAL_DOMAIN')));
  });

  test('genuine-looking CommBank text with the real domain', () async {
    final hits = await facts.check(const Indicators(
      senderRaw: 'CommBank',
      claimedBrand: 'commbank',
      urls: [
        UrlIndicator(
          url: 'https://www.commbank.com.au/app',
          registeredDomain: 'commbank.com.au',
          tld: 'au',
          brandTokenInDomain: 'commbank',
        ),
      ],
    ));
    expect(hits.map((h) => h.id), ['F_URL_IS_OFFICIAL_DOMAIN']);
  });

  test('no fact sentence ever says "safe"', () async {
    for (final id in [
      'F_URL_IS_OFFICIAL_DOMAIN',
      'F_LOOKALIKE_DOMAIN',
      'F_LOOKALIKE_DOMAIN_GENERIC',
      'F_FEED_HIT',
      'F_NEW_DOMAIN',
      'F_FOREIGN_SENDER_FOR_AU_BRAND',
      'F_CALLER_NUMBER_MATCHES',
    ]) {
      final s = FactCopy.defaults.get(id, {'name': 'X', 'days': '3 days'});
      expect(s, isNotEmpty, reason: id);
      expect(s.toLowerCase(), isNot(contains('safe')), reason: id);
      expect(s, isNot(contains('{')), reason: id);
    }
  });
}
