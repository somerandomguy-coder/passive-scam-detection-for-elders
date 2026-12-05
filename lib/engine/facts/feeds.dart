// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// Known-bad link lists (OpenPhish, URLhaus, our demo list) held as hash sets.
// Lookups are local: nothing about the message leaves the phone.
//
// Emits F_FEED_HIT with floor STOP.
import '../models.dart';
import 'directory.dart';
import 'fact_checker.dart';
import 'fact_copy.dart';
import 'url_host.dart';

class FeedSet {
  /// Normalised full URLs (no scheme, no trailing slash).
  final Set<String> urls;

  /// Whole hosts listed as bad (every URL on them counts).
  final Set<String> hosts;

  FeedSet({Set<String>? urls, Set<String>? hosts})
      : urls = urls ?? <String>{},
        hosts = hosts ?? <String>{};

  int get size => urls.length + hosts.length;

  /// Parses one feed file: one entry per line, `#` starts a comment.
  /// A line with a `/` is a URL; a bare name is a whole host.
  void addText(String text) {
    for (var line in text.split('\n')) {
      line = line.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final withoutScheme = line.replaceFirst(RegExp(r'^[a-z]+://', caseSensitive: false), '');
      if (withoutScheme.contains('/')) {
        urls.add(normaliseFeedUrl(line));
      } else {
        hosts.add(withoutScheme.toLowerCase().replaceAll(RegExp(r'\.$'), ''));
      }
    }
  }

  static FeedSet fromTexts(Iterable<String> texts) {
    final f = FeedSet();
    for (final t in texts) {
      f.addText(t);
    }
    return f;
  }
}

/// `HTTPS://Evil.help/login/?x=1` → `evil.help/login/?x=1` →
/// `evil.help/login?x=1` style: lowercase, no scheme, no `www.`, no trailing
/// slash before the query.
String normaliseFeedUrl(String url) {
  var u = url.trim().toLowerCase();
  u = u.replaceFirst(RegExp(r'^[a-z]+://'), '');
  u = u.replaceFirst(RegExp(r'^www\.'), '');
  u = u.replaceFirst(RegExp(r'#.*$'), '');
  final q = u.indexOf('?');
  var path = q < 0 ? u : u.substring(0, q);
  final query = q < 0 ? '' : u.substring(q);
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return '$path$query';
}

class FeedChecker implements FactChecker {
  final FeedSet feeds;

  /// Used so a bad whole-host entry can never mark an official domain
  /// (protects against a poisoned or mistaken feed line).
  final OfficialDirectory? directory;
  final FactCopy copy;

  FeedChecker(this.feeds, {this.directory, this.copy = FactCopy.defaults});

  @override
  Future<List<FactHit>> check(Indicators indicators) async =>
      checkSync(indicators);

  List<FactHit> checkSync(Indicators ind) {
    for (final u in ind.urls) {
      if (isListed(u)) {
        return [
          FactHit(id: 'F_FEED_HIT', floor: Band.stop, plain: copy.get('F_FEED_HIT')),
        ];
      }
    }
    return const [];
  }

  bool isListed(UrlIndicator u) {
    final n = normaliseFeedUrl(u.url.replaceFirst(RegExp(r'^hxxp', caseSensitive: false), 'http').replaceAll('[.]', '.'));
    final q = n.indexOf('?');
    if (feeds.urls.contains(n) || (q > 0 && feeds.urls.contains(n.substring(0, q)))) {
      return true; // Exact URL entries count even on big shared hosts.
    }
    final host = hostOf(u).replaceFirst(RegExp(r'^www\.'), '');
    if (directory?.ownerOfDomain(host) != null) return false;
    // The host itself or any parent domain listed as a whole host.
    final labels = host.split('.');
    for (var i = 0; i < labels.length - 1; i++) {
      if (feeds.hosts.contains(labels.sublist(i).join('.'))) return true;
    }
    return false;
  }
}
