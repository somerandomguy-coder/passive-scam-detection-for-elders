# Contract: Tier-2 fact checkers (B → A, C)

**From:** nam (B) · **For:** viet (A) engine/scoring, karlie (C) app start-up
**Code:** `lib/engine/facts/facts.dart` (import this one file)

## Wiring (C, at app start)
```dart
import 'package:pausentry/engine/facts/facts.dart';

final facts = buildFactChecker(
  directoryJson: await rootBundle.loadString('assets/data/directory/entities.json'),
  brandTokensJson: await rootBundle.loadString('assets/data/brands/brand_tokens.json'),
  feedTexts: [for (final p in feedAssetPaths) await rootBundle.loadString(p)],
  httpClient: http.Client(), // pass null for a fully offline build
);
final engine = PausentryEngine(factChecker: facts);
```
`buildFactChecker` returns the existing `CompositeFactChecker`: checkers run in parallel, and any that throws or times out is skipped (never lowers risk).

## Facts emitted
| id | points | floor | offsets | when |
|---|---|---|---|---|
| `F_URL_IS_OFFICIAL_DOMAIN` | 0 | – | `H_BRAND_LINK_SMS`, `H_BRAND_IN_UNOFFICIAL` | **every** link is on the claimed brand's official list (or, with no claimed brand, on some directory entity's list) and none is punycode |
| `F_LOOKALIKE_DOMAIN` | 3 | – | – | a link imitates a directory brand: homoglyph/punycode skeleton match, small typo, or brand name in an unofficial host (incl. subdomain stuffing) |
| `F_FEED_HIT` | 0 | **STOP** | – | link is on OpenPhish / URLhaus / demo list |
| `F_NEW_DOMAIN` | 3 | – | – | RDAP says the domain is < 30 days old (only network check) |
| `F_FOREIGN_SENDER_FOR_AU_BRAND` | 3 | – | `H_FOREIGN_SENDER_AU` | message claims a directory brand, sender number is overseas |
| `F_CALLER_NUMBER_MATCHES` | 0 | – | **none** | sender/caller number equals one the brand lists. Warning only: caller ID can be spoofed (AGENTS.md rule 7) |

`plain` sentences come from `FactCopy` (defaults in `fact_copy.dart`; B3 moves them to `templates/en-AU.yaml`).

## What A needs to do
1. **Offsets:** when scoring, drop any heuristic whose id is in a fact's `offsets`. Invariants are never offset.
2. **Caller number:** `Indicators` has no caller field, so for calls put `CheckInput.callerNumber` into `Indicators.senderRaw`.
   DECISION (nam): this avoids changing the shared `models.dart` contract.
3. **No double counting:**
   - Set `UrlIndicator.brandTokenInDomain` with `BrandTokens.brandIn(registeredDomain)`. When it is set, B does **not** add `F_LOOKALIKE_DOMAIN` for the plain brand-token case, because your `H_BRAND_IN_UNOFFICIAL` already counts it. B still adds it for homoglyphs, typos and subdomain stuffing, which your rule can't see.
   - `F_FOREIGN_SENDER_FOR_AU_BRAND` offsets `H_FOREIGN_SENDER_AU` with equal points, so the total stays 3 whether or not you write that rule.
4. Set `UrlIndicator.isPunycode` for `xn--` hosts. A lone punycode link with no brand match is left to your rules.

## Helpers you can reuse
- `parsePhone(raw)` → country (ISO alpha-2), `isInternational`, AU type (mobile / landline / 13 / 1300 / 1800 / 19xx). Use it to fill `senderCountry` / `senderIsAu`.
- `samePhone(a, b)` compares numbers in any format.
- `approxRegisteredDomain(host)` handles `com.au`-style two-level suffixes (no full Public Suffix List).
- `hostOf(urlIndicator)` gets the real host, defeating `https://commbank.com.au@evil.help/`.

## Known limits
- `.au` RDAP gives no registration date, so `.au` domains never get `F_NEW_DOMAIN`. TODO: crt.sh first-seen fallback.
- rdap.org plus the registry redirect took ~1.1 s in testing, and the composite timeout is 800 ms, so many cold lookups will time out (no hit, no harm). Cached results are instant for 24 h.
- URLhaus now needs a free abuse.ch Auth-Key (`URLHAUS_AUTH_KEY=... dart run tool/refresh_feeds.dart`). Without it only OpenPhish and the demo list are bundled.
