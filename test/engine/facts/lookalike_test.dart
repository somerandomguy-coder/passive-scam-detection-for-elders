import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/facts/facts.dart';
import 'package:pausentry/engine/models.dart';

UrlIndicator url(String u, {String? brandToken, bool punycode = false}) {
  final host = Uri.parse(u.contains('://') ? u : 'http://$u').host;
  final parts = host.split('.');
  return UrlIndicator(
    url: u,
    registeredDomain: approxRegisteredDomain(host),
    tld: parts.last,
    isPunycode: punycode,
    brandTokenInDomain: brandToken,
  );
}

void main() {
  late LookalikeChecker checker;

  setUpAll(() {
    final dir = OfficialDirectory.fromJson(
        File('assets/data/directory/entities.json').readAsStringSync());
    final brands = BrandTokens.fromJson(
        File('assets/data/brands/brand_tokens.json').readAsStringSync());
    checker = LookalikeChecker(dir, brands);
  });

  List<String> ids(Indicators i) => checker.checkSync(i).map((h) => h.id).toList();

  group('official links', () {
    test('real CommBank link → F_URL_IS_OFFICIAL_DOMAIN with offsets', () {
      final hits = checker.checkSync(Indicators(
        claimedBrand: 'commbank',
        urls: [url('https://www.commbank.com.au/support')],
      ));
      expect(hits.single.id, 'F_URL_IS_OFFICIAL_DOMAIN');
      expect(hits.single.points, 0);
      expect(hits.single.offsets,
          containsAll(['H_BRAND_LINK_SMS', 'H_BRAND_IN_UNOFFICIAL']));
      expect(hits.single.plain, contains('CommBank'));
      expect(hits.single.plain.toLowerCase(), isNot(contains('safe')));
    });

    test('one real link plus one fake link → no official offset', () {
      final got = ids(Indicators(claimedBrand: 'commbank', urls: [
        url('https://commbank.com.au'),
        url('https://cornmbank.com.au/login'),
      ]));
      expect(got, isNot(contains('F_URL_IS_OFFICIAL_DOMAIN')));
      expect(got, contains('F_LOOKALIKE_DOMAIN'));
    });

    test('userinfo trick commbank.com.au@evil is not official', () {
      final got = ids(Indicators(
        claimedBrand: 'commbank',
        urls: [url('https://commbank.com.au@login-check.help/')],
      ));
      expect(got, isNot(contains('F_URL_IS_OFFICIAL_DOMAIN')));
    });

    test('claims CommBank but links to auspost.com.au → no offset, no lookalike', () {
      expect(
          ids(Indicators(
              claimedBrand: 'commbank', urls: [url('https://auspost.com.au')])),
          isEmpty);
    });

    test('Medicare uses the Services Australia domain', () {
      expect(
          ids(Indicators(
              claimedBrand: 'medicare',
              urls: [url('https://www.servicesaustralia.gov.au/medicare')])),
          ['F_URL_IS_OFFICIAL_DOMAIN']);
    });
  });

  group('lookalikes', () {
    test('Greek ο in punycode → lookalike of CommBank', () {
      final hits = checker.checkSync(Indicators(
        claimedBrand: 'commbank',
        urls: [url('https://xn--cmmbank-8of.com.au/login', punycode: true)],
      ));
      expect(hits.map((h) => h.id), ['F_LOOKALIKE_DOMAIN']);
      expect(hits.single.points, 3);
      expect(hits.single.plain, contains('CommBank'));
    });

    test('rn → m trick', () {
      expect(ids(Indicators(urls: [url('cornmbank.com.au')])),
          ['F_LOOKALIKE_DOMAIN']);
    });

    test('typo within distance 2 of a long name', () {
      expect(ids(Indicators(urls: [url('https://westpak.com.au')])),
          ['F_LOOKALIKE_DOMAIN']);
    });

    test('brand stuffed into a subdomain', () {
      expect(
          ids(Indicators(
              urls: [url('https://commbank.com.au.verify-now.help/login')])),
          ['F_LOOKALIKE_DOMAIN']);
    });

    test('brand token in an unofficial domain when A did not flag it', () {
      expect(ids(Indicators(urls: [url('https://mygov-refund.com')])),
          ['F_LOOKALIKE_DOMAIN']);
    });

    test('no double count when A already set brandTokenInDomain', () {
      expect(
          ids(Indicators(claimedBrand: 'commbank', urls: [
            url('https://commbank-secure-au.help/login', brandToken: 'commbank')
          ])),
          isEmpty);
    });
  });

  group('no false alarms', () {
    test('ordinary site with no brand', () {
      expect(ids(Indicators(urls: [url('https://www.abc.net.au/news')])),
          isEmpty);
    });

    test('short-name typo only counts when that brand is claimed', () {
      // ample.com is one letter off apple.com.
      expect(ids(Indicators(urls: [url('https://ample.com')])), isEmpty);
      expect(
          ids(Indicators(claimedBrand: 'apple', urls: [url('https://ample.com')])),
          ['F_LOOKALIKE_DOMAIN']);
    });

    test('short token must be a whole label (tomato.com is not the ATO)', () {
      expect(ids(Indicators(urls: [url('https://tomato.com')])), isEmpty);
    });

    test('no urls → no hits', () {
      expect(ids(const Indicators(claimedBrand: 'commbank')), isEmpty);
    });
  });

  test('approxRegisteredDomain', () {
    expect(approxRegisteredDomain('www.commbank.com.au'), 'commbank.com.au');
    expect(approxRegisteredDomain('a.b.evil.help'), 'evil.help');
    expect(approxRegisteredDomain('my.gov.au'), 'my.gov.au');
  });
}
