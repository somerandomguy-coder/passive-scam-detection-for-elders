// Downloads public phishing/malware URL feeds into assets/data/feeds/.
//
//   dart run tool/refresh_feeds.dart
//
// Sources (check their terms before any commercial use):
//   * OpenPhish community feed: https://openphish.com/feed.txt
//     (free community feed; see https://openphish.com/ for terms)
//   * URLhaus online URLs (abuse.ch): https://urlhaus.abuse.ch/downloads/text_online/
//     (data released under CC0). Needs a free abuse.ch Auth-Key: set
//     URLHAUS_AUTH_KEY in your environment. Without it, URLhaus is skipped.
//
// Only downloads lists. Nothing about any user or message is sent.
// A source that fails keeps its previous snapshot.
import 'dart:io';

const _sources = {
  'openphish.txt': 'https://openphish.com/feed.txt',
  'urlhaus.txt': 'https://urlhaus.abuse.ch/downloads/text_online/',
};

const _maxLines = 20000; // keep the app bundle small

Future<void> main() async {
  final dir = Directory('assets/data/feeds');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = 'pausentry-feed-refresh';
  var failures = 0;

  final urlhausKey = Platform.environment['URLHAUS_AUTH_KEY'];
  var attempted = 0;

  for (final entry in _sources.entries) {
    final file = File('${dir.path}/${entry.key}');
    final headers = <String, String>{};
    if (entry.key == 'urlhaus.txt') {
      if (urlhausKey == null || urlhausKey.isEmpty) {
        stdout.writeln('urlhaus.txt: skipped (set URLHAUS_AUTH_KEY to fetch)');
        continue;
      }
      headers['Auth-Key'] = urlhausKey;
    }
    attempted++;
    try {
      final body = await _get(client, entry.value, headers)
          .timeout(const Duration(seconds: 60));
      final lines = body
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('#'))
          .take(_maxLines)
          .toList();
      if (lines.isEmpty) throw StateError('empty feed');
      final stamp = DateTime.now().toUtc().toIso8601String();
      file.writeAsStringSync(
          '# source: ${entry.value}\n# fetched: $stamp\n# lines: ${lines.length}\n'
          '${lines.join('\n')}\n');
      stdout.writeln('${entry.key}: ${lines.length} entries');
    } catch (e) {
      failures++;
      stderr.writeln('${entry.key}: kept old snapshot ($e)');
    }
  }
  client.close(force: true);
  if (attempted > 0 && failures == attempted) exitCode = 1;
}

Future<String> _get(
    HttpClient client, String url, Map<String, String> headers) async {
  final req = await client.getUrl(Uri.parse(url));
  headers.forEach(req.headers.set);
  final res = await req.close();
  if (res.statusCode != 200) {
    await res.drain<void>();
    throw HttpException('HTTP ${res.statusCode}', uri: Uri.parse(url));
  }
  return res.transform(const SystemEncoding().decoder).join();
}
