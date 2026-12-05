// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// Lookalike-domain checker (docs/02-engine-deep-dive.md §2.5).
//
// Emits:
//   F_URL_IS_OFFICIAL_DOMAIN  points 0, offsets H_BRAND_LINK_SMS and
//                             H_BRAND_IN_UNOFFICIAL. Only when EVERY link in
//                             the message is on the claimed brand's official
//                             list (one real link must not hide a fake one).
//   F_LOOKALIKE_DOMAIN        points 3. A link disguised as a directory
//                             brand: homoglyphs/punycode, edit distance, or a
//                             brand name stuffed into an unofficial domain.
import '../models.dart';
import 'directory.dart';
import 'fact_checker.dart';
import 'fact_copy.dart';
import 'text_tricks.dart';
import 'url_host.dart';

class LookalikeChecker implements FactChecker {
  final OfficialDirectory directory;
  final BrandTokens brandTokens;
  final FactCopy copy;

  /// Pre-computed skeletons of every official domain.
  final List<({String entityId, String skeleton, String label})> _officials;

  LookalikeChecker(this.directory, this.brandTokens,
      {this.copy = FactCopy.defaults})
      : _officials = [
          for (final e in directory.entities)
            for (final d in e.officialDomains)
              (entityId: e.id, skeleton: skeleton(d), label: d.split('.').first),
        ];

  @override
  Future<List<FactHit>> check(Indicators indicators) async =>
      checkSync(indicators);

  List<FactHit> checkSync(Indicators ind) {
    if (ind.urls.isEmpty) return const [];
    final claimed = ind.claimedBrand;

    var allOfficial = true;
    String? officialOwner;
    String? lookalikeOf;
    var lookalikeHit = false;

    for (final u in ind.urls) {
      final host = hostOf(u);
      if (host.isEmpty || isIpHost(host)) {
        allOfficial = false;
        continue;
      }
      final punycode = u.isPunycode || hasPunycode(host);
      final owner = directory.ownerOfDomain(host);
      final officialForClaim = claimed == null
          ? owner != null
          : directory.isOfficialDomain(claimed, host);

      if (officialForClaim && !punycode) {
        officialOwner ??= claimed ?? owner;
        continue;
      }
      allOfficial = false;

      // A real domain of a *different* directory organisation is not a
      // lookalike (rules handle "says CommBank, links to auspost.com.au").
      if (owner != null && !punycode) continue;

      final hit = _lookalikeEntity(u, host, claimed);
      if (hit.$1) {
        lookalikeHit = true;
        // Prefer naming the brand the message claims to be.
        if (lookalikeOf == null || hit.$2 == claimed) lookalikeOf = hit.$2;
      }
    }

    final hits = <FactHit>[];
    if (allOfficial && officialOwner != null) {
      hits.add(FactHit(
        id: 'F_URL_IS_OFFICIAL_DOMAIN',
        points: 0,
        offsets: const ['H_BRAND_LINK_SMS', 'H_BRAND_IN_UNOFFICIAL'],
        plain: copy.get('F_URL_IS_OFFICIAL_DOMAIN', {'name': _name(officialOwner)}),
      ));
    }
    if (lookalikeHit) {
      hits.add(FactHit(
        id: 'F_LOOKALIKE_DOMAIN',
        points: 3,
        plain: lookalikeOf == null
            ? copy.get('F_LOOKALIKE_DOMAIN_GENERIC')
            : copy.get('F_LOOKALIKE_DOMAIN', {'name': _name(lookalikeOf)}),
      ));
    }
    return hits;
  }

  /// (isLookalike, entityId or null)
  (bool, String?) _lookalikeEntity(UrlIndicator u, String host, String? claimed) {
    final decodedHost = decodeHost(host);
    final skHost = skeleton(decodedHost);
    final skReg = skeleton(approxRegisteredDomain(decodedHost));

    String? found;
    void consider(String id) {
      if (found == null || id == claimed) found = id;
    }

    for (final o in _officials) {
      // 1. Same skeleton as a real domain, but different letters:
      //    cοmmbank.com.au (Greek ο), c0mmbank.com.au, cornmbank.com.au.
      if (skReg == o.skeleton) {
        consider(o.entityId);
        continue;
      }
      // 2. Small typo. Short names (nab, anz, apple) only count at distance 1
      //    and only when the message claims that brand, to avoid hitting
      //    ordinary sites like ample.com.
      final long = o.label.length >= 6;
      final max = long ? 2 : 1;
      if (levenshtein(skReg, o.skeleton, max: max) <= max &&
          (long || claimed == o.entityId)) {
        consider(o.entityId);
      }
    }

    // 3. Brand name inside an unofficial host, including subdomain stuffing
    //    like commbank.com.au.verify-login.help. Skip it when the extractor
    //    already flagged the brand token: Builder A's H_BRAND_IN_UNOFFICIAL
    //    counts that case, so we don't add points twice.
    if (u.brandTokenInDomain == null) {
      final t = brandTokens.brandIn(skHost);
      if (t != null) consider(t);
    }

    // Punycode with no brand match: A's rules see UrlIndicator.isPunycode.
    return (found != null, found);
  }

  String _name(String entityId) =>
      directory.byId(entityId)?.displayName ?? entityId;
}

/// Approximate registered domain (eTLD+1) without the full Public Suffix
/// List: handles the two-level suffixes we see in AU scams.
String approxRegisteredDomain(String host) {
  final labels = host.split('.');
  if (labels.length <= 2) return host;
  final lastTwo = labels.sublist(labels.length - 2).join('.');
  final take = _twoLevelSuffixes.contains(lastTwo) ? 3 : 2;
  return labels.sublist(labels.length - take).join('.');
}

const Set<String> _twoLevelSuffixes = {
  'com.au', 'net.au', 'org.au', 'gov.au', 'edu.au', 'asn.au', 'id.au',
  'co.uk', 'org.uk', 'gov.uk', 'co.nz', 'org.nz', 'govt.nz',
  'com.ph', 'com.sg', 'com.my', 'com.cn', 'com.hk', 'co.in', 'co.jp',
  'com.br', 'co.za', 'com.ng', 'com.vn', 'co.id',
};
