import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/facts/facts.dart';
import 'package:pausentry/engine/models.dart';

UrlIndicator url(String u) =>
    UrlIndicator(url: u, registeredDomain: '', tld: '');

void main() {
  late OfficialDirectory dir;

  setUpAll(() {
    dir = OfficialDirectory.fromJson(
        File('assets/data/directory/entities.json').readAsStringSync());
  });

  const fixture = '''
# comment
https://phish.example.net/login/
http://sites.example.org/u/bad-page
bad-host.help
commbank.com.au
''';

  FeedChecker checker() =>
      FeedChecker(FeedSet.fromTexts([fixture]), directory: dir);

  List<FactHit> run(String u) =>
      checker().checkSync(Indicators(urls: [url(u)]));

  test('parses URLs and hosts, skips comments', () {
    final f = FeedSet.fromTexts([fixture]);
    expect(f.urls, contains('phish.example.net/login'));
    expect(f.hosts, contains('bad-host.help'));
    expect(f.size, 4);
  });

  test('exact URL hit → F_FEED_HIT with floor STOP', () {
    final hits = run('HTTPS://phish.example.net/login');
    expect(hits.single.id, 'F_FEED_HIT');
    expect(hits.single.floor, Band.stop);
  });

  test('URL hit ignores query string and www', () {
    expect(run('https://www.phish.example.net/login/?id=7'), isNotEmpty);
  });

  test('whole-host entry covers any path and subdomain', () {
    expect(run('https://bad-host.help/anything'), isNotEmpty);
    expect(run('https://login.bad-host.help/'), isNotEmpty);
  });

  test('URL entry on a shared host does not block the whole host', () {
    expect(run('http://sites.example.org/u/bad-page'), isNotEmpty);
    expect(run('http://sites.example.org/u/good-page'), isEmpty);
  });

  test('a feed line can never block an official directory domain', () {
    expect(run('https://www.commbank.com.au/'), isEmpty);
  });

  test('defanged URLs still match', () {
    expect(run('hxxps://bad-host[.]help/x'), isNotEmpty);
  });

  test('unlisted link → no hit', () {
    expect(run('https://example.com/'), isEmpty);
  });

  test('bundled feed files parse and include the demo domain', () {
    final texts = [
      for (final p in feedAssetPaths) File(p).readAsStringSync(),
    ];
    final c = FeedChecker(FeedSet.fromTexts(texts), directory: dir);
    expect(
        c.checkSync(Indicators(
            urls: [url('https://commbank-secure-au.help/login')])),
        isNotEmpty);
  });
}
