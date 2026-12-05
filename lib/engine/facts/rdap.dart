// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// Domain age via RDAP (the modern WHOIS). This is the only fact check that
// goes over the network. It sends ONLY a bare domain name (no path, no query,
// nothing from the message text), and only for domains that are not in the
// Official-Channel Directory (AGENTS.md rule 4).
//
// Emits F_NEW_DOMAIN (points 3) when the domain was registered < 30 days ago.
//
// Known gap: .au RDAP has no registration date (checked 2026-12-05: only
// "last changed"). For those we return nothing; we never guess.
// TODO(nam): crt.sh first-seen certificate date as a fallback for .au.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';
import 'directory.dart';
import 'fact_checker.dart';
import 'fact_copy.dart';
import 'lookalike.dart' show approxRegisteredDomain;
import 'url_host.dart';

class RdapChecker implements FactChecker {
  final http.Client client;
  final OfficialDirectory? directory;
  final FactCopy copy;

  /// RDAP bootstrap service; it redirects to the right registry.
  final Uri baseUrl;
  final Duration timeout;
  final Duration cacheFor;
  final int newDomainDays;

  /// Max domains looked up per check, so a message full of links stays fast.
  final int maxLookups;
  final DateTime Function() now;

  final Map<String, ({DateTime? registered, DateTime fetchedAt})> _cache = {};

  RdapChecker(
    this.client, {
    this.directory,
    this.copy = FactCopy.defaults,
    Uri? baseUrl,
    this.timeout = const Duration(milliseconds: 800),
    this.cacheFor = const Duration(hours: 24),
    this.newDomainDays = 30,
    this.maxLookups = 3,
    DateTime Function()? now,
  })  : baseUrl = baseUrl ?? Uri.parse('https://rdap.org/'),
        now = now ?? DateTime.now;

  @override
  Future<List<FactHit>> check(Indicators indicators) async {
    final domains = <String>{};
    for (final u in indicators.urls) {
      final host = hostOf(u);
      if (host.isEmpty || isIpHost(host)) continue;
      if (directory?.ownerOfDomain(host) != null) continue;
      domains.add(approxRegisteredDomain(host));
      if (domains.length >= maxLookups) break;
    }
    if (domains.isEmpty) return const [];

    final ages = await Future.wait(domains.map(registeredAt));
    int? youngest;
    for (final r in ages) {
      if (r == null) continue;
      final days = now().toUtc().difference(r).inDays;
      if (days >= 0 && (youngest == null || days < youngest)) youngest = days;
    }
    if (youngest == null || youngest >= newDomainDays) return const [];
    return [
      FactHit(
        id: 'F_NEW_DOMAIN',
        points: 3,
        plain: copy.get('F_NEW_DOMAIN', {'days': _days(youngest)}),
      ),
    ];
  }

  /// Registration date of [domain], or null if unknown. Never throws.
  Future<DateTime?> registeredAt(String domain) async {
    final key = domain.toLowerCase();
    final cached = _cache[key];
    if (cached != null && now().difference(cached.fetchedAt) < cacheFor) {
      return cached.registered;
    }
    // Only plain ASCII domain names (incl. xn-- form) leave the device.
    if (!RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(key)) return null;
    try {
      final uri = baseUrl.resolve('domain/${Uri.encodeComponent(key)}');
      final res = await client
          .get(uri, headers: const {'Accept': 'application/rdap+json'})
          .timeout(timeout);
      DateTime? registered;
      if (res.statusCode == 200) {
        registered = registrationDate(res.body);
      } else if (res.statusCode != 404) {
        return null; // Server trouble: don't cache, don't guess.
      }
      _cache[key] = (registered: registered, fetchedAt: now());
      return registered;
    } catch (_) {
      return null; // Timeout or network error: no fact, never lowers risk.
    }
  }

  static String _days(int d) => d <= 1 ? '1 day' : '$d days';
}

/// Reads the `registration` event from an RDAP domain response.
DateTime? registrationDate(String body) {
  try {
    final j = jsonDecode(body);
    if (j is! Map<String, dynamic>) return null;
    for (final e in (j['events'] as List?) ?? const []) {
      if (e is Map && e['eventAction'] == 'registration') {
        return DateTime.tryParse('${e['eventDate']}')?.toUtc();
      }
    }
  } on FormatException {
    return null;
  }
  return null;
}
