// Integration check for the demo: A1 extract() feeds B2's offline fact
// checkers (no network: no http client, so no domain-age lookups).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/extract.dart';
import 'package:pausentry/engine/facts/facts.dart';
import 'package:pausentry/engine/models.dart';

void main() {
  test('A1 indicators → B2 offline facts on the docs CommBank SMS', () async {
    final brandJson =
        File('assets/data/brands/brand_tokens.json').readAsStringSync();
    final ind = extract(
      'From: +63 917 555 0142\n'
      'CommBank: Your account is SUSPENDED. Log in within 2 hrs to verify: '
      'https://commbank-secure-au.help/login',
      channel: Channel.sms,
      brandAliases: parseBrandTokens(brandJson),
    );
    expect(ind.claimedBrand, 'commbank');

    final facts = buildFactChecker(
      directoryJson:
          File('assets/data/directory/entities.json').readAsStringSync(),
      brandTokensJson: brandJson,
      feedTexts: [for (final p in feedAssetPaths) File(p).readAsStringSync()],
    );
    final ids = (await facts.check(ind)).map((h) => h.id).toSet();
    expect(ids, containsAll(['F_FEED_HIT', 'F_FOREIGN_SENDER_FOR_AU_BRAND']));
    expect(ids, isNot(contains('F_URL_IS_OFFICIAL_DOMAIN')));
  });
}
