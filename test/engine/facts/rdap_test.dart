import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pausentry/engine/facts/facts.dart';
import 'package:pausentry/engine/models.dart';

UrlIndicator url(String u) =>
    UrlIndicator(url: u, registeredDomain: '', tld: '');

String rdapBody(String? registered) => jsonEncode({
      'objectClassName': 'domain',
      'events': [
        if (registered != null)
          {'eventAction': 'registration', 'eventDate': registered},
        {'eventAction': 'last changed', 'eventDate': '2026-11-01T00:00:00Z'},
      ],
    });

void main() {
  final now = DateTime.utc(2026, 12, 5);
  late OfficialDirectory dir;

  setUpAll(() {
    dir = OfficialDirectory.fromJson(
        File('assets/data/directory/entities.json').readAsStringSync());
  });

  test('3-day-old domain → F_NEW_DOMAIN', () async {
    final requested = <Uri>[];
    final client = MockClient((req) async {
      requested.add(req.url);
      return http.Response(rdapBody('2026-12-02T10:00:00Z'), 200);
    });
    final c = RdapChecker(client, directory: dir, now: () => now);
    final hits = await c.check(Indicators(
        urls: [url('https://login.commbank-secure-au.help/verify?acct=4821')]));
    expect(hits.single.id, 'F_NEW_DOMAIN');
    expect(hits.single.points, 3);
    expect(hits.single.plain, contains('2 days'));
    // Only the bare registered domain left the device: no path or query.
    expect(requested.single.toString(),
        'https://rdap.org/domain/commbank-secure-au.help');
  });

  test('old domain → no hit', () async {
    final client = MockClient(
        (_) async => http.Response(rdapBody('2015-01-01T00:00:00Z'), 200));
    final c = RdapChecker(client, now: () => now);
    expect(await c.check(Indicators(urls: [url('https://example.com')])),
        isEmpty);
  });

  test('.au style response without a registration date → no guess', () async {
    final client = MockClient((_) async => http.Response(rdapBody(null), 200));
    final c = RdapChecker(client, now: () => now);
    expect(await c.check(Indicators(urls: [url('https://example.com.au')])),
        isEmpty);
  });

  test('official directory domains are never looked up', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response(rdapBody('2026-12-04T00:00:00Z'), 200);
    });
    final c = RdapChecker(client, directory: dir, now: () => now);
    await c.check(Indicators(urls: [url('https://www.commbank.com.au/')]));
    expect(calls, 0);
  });

  test('timeout or server error → no hit, no throw', () async {
    final slow = MockClient((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return http.Response(rdapBody('2026-12-04T00:00:00Z'), 200);
    });
    final c = RdapChecker(slow,
        now: () => now, timeout: const Duration(milliseconds: 20));
    expect(await c.check(Indicators(urls: [url('https://new.help')])), isEmpty);

    final broken = MockClient((_) async => http.Response('oops', 500));
    expect(
        await RdapChecker(broken, now: () => now)
            .check(Indicators(urls: [url('https://new.help')])),
        isEmpty);

    final throwing = MockClient((_) async => throw const SocketException('x'));
    expect(
        await RdapChecker(throwing, now: () => now)
            .check(Indicators(urls: [url('https://new.help')])),
        isEmpty);
  });

  test('results are cached for 24 hours', () async {
    var calls = 0;
    var clock = now;
    final client = MockClient((_) async {
      calls++;
      return http.Response(rdapBody('2026-12-01T00:00:00Z'), 200);
    });
    final c = RdapChecker(client, now: () => clock);
    final ind = Indicators(urls: [url('https://new.help/a')]);
    await c.check(ind);
    await c.check(ind);
    expect(calls, 1);
    clock = now.add(const Duration(hours: 25));
    await c.check(ind);
    expect(calls, 2);
  });

  test('IP-address links and non-ASCII hosts are not sent', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response(rdapBody(null), 200);
    });
    final c = RdapChecker(client, now: () => now);
    await c.check(Indicators(urls: [url('http://203.0.113.9/login')]));
    expect(calls, 0);
  });

  test('registrationDate parses and tolerates junk', () {
    expect(registrationDate(rdapBody('2021-05-19T14:07:13.0Z')),
        DateTime.utc(2021, 5, 19, 14, 7, 13));
    expect(registrationDate('not json'), isNull);
    expect(registrationDate('[]'), isNull);
  });
}
