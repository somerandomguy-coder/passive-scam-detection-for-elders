# Contract: directory-generated invariant rules (B → A)

**From:** nam (B) · **For:** viet (A), Task A2 rule engine
**Code:** `OfficialDirectory.generatedInvariantRules()` in `lib/engine/facts/directory.dart`

For every directory entity and every item in its `never_does` list, B generates one invariant rule, for example "CommBank + asks for a code → STOP". A's `RuleSet` should **append these to the YAML rules** at load time. The maps use the same shape as a YAML rule:

```yaml
- id: INV_DIR_COMMBANK_ASK_OTP
  type: invariant
  modality: [text, call]
  match:
    all:
      - claimed_brand: commbank          # Indicators.claimedBrand == "commbank"
      - asks_contains: otp               # Indicators.asks contains "otp"
  floor: STOP
  consequence: 4
  tactic: impersonation
  plain: "CommBank never asks you to tell them a code sent to your phone."
  action: HANG_UP_CALL_BACK
  entity: commbank                       # lets recommend.dart attach the official channel
  generated_from: "directory:commbank:ask_otp"
```

## Condition keys A's matcher needs to support
| Key | Meaning |
|---|---|
| `claimed_brand: <entity id>` | `Indicators.claimedBrand == id` |
| `asks_contains: <ask>` | `Indicators.asks.contains(ask)`. Asks used: `otp`, `credential_login`, `safe_account`, `remote_access`, `gift_card`, `crypto`, `payment` |
| `channel: sms` | `CheckInput.channel == Channel.sms` |
| `url_count_gt: 0` | `Indicators.urls.length > 0` |
| `any_phrase: [lex.threat_arrest]` | lexicon match. **A needs to create `lexicons/threat_arrest.txt`** |
| `all: [...]` | every condition true |
| `modality: [call]` (top-level) | rule only applies to that modality. `unsolicited_support_call` rules have only `claimed_brand` plus `modality: [call]` |

## Other things B provides for A
- `OfficialDirectory.findClaimedEntity(text)` → entity id. Use it to fill `Indicators.claimedBrand` (it reads the same aliases, so there's no need to duplicate the brand list in A's code).
- `OfficialDirectory.officialChannel(entityId)` → `OfficialChannel` for `recommend.dart`. The **phone is null until verified**. In that case, word the action as "Open the {app} yourself" or "use the number on your card".
- `BrandTokens.brandIn(registeredDomain)` → entity id of a brand hidden in a domain (for `UrlIndicator.brandTokenInDomain`).

If you want a different shape, tell nam. It's a small change on B's side.
