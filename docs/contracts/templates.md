# Contract: plain-English templates (B → A, C)

**From:** nam (B) · **Data:** `assets/data/templates/en-AU.yaml` · **Code:** `lib/chat/templates.dart`

```dart
final templates = Templates.fromYaml(
    await rootBundle.loadString('assets/data/templates/en-AU.yaml'));
```

## For A (recommend.dart and the verdict text)
| Call | Use it for |
|---|---|
| `templates.headline(band)` | `Verdict.headline` (built-in defaults if a key is missing) |
| `templates.action(code, channel: officialChannel, entityName: displayName)` | `RecommendedAction.plain`. Picks `with_app`, then `with_phone`, then `generic`, depending on what the channel has. An unverified phone is null, so wording falls back to "the number on your card". |
| `templates.teachBack(verdict.tactics)` | `Verdict.teachBack` |
| `templates.factCopy` | pass to `buildFactChecker(copy: …)` so fact sentences come from the YAML |

Action codes covered: `DO_NOT_TAP`, `HANG_UP_CALL_BACK`, `CONTACT_OFFICIAL`, `REPORT`, `CALL_BANK_NOW`, `ASK_MY_PERSON`, `IDCARE`, `LIFELINE`, `CHANGE_PASSWORD`, `REMOVE_REMOTE_APP`. An unknown code gets a careful generic sentence. Ask nam to add more.

Teach-back tactics: `impersonation`, `urgency`, `secrecy`, `threat`, `too_good_to_be_true`, `remote_access`, `family_emergency`, `payment_method`, plus a `default`.

## For C (verdict card and chat screen)
- `templates.bandIntro(band)`: one calm line under the headline.
- `templates.chips`: suggested-reply buttons (`label`, `id`), in order.
- `templates.chipAnswer(chipId, verdict)` / `templates.answer(typedText, verdict)`: the no-LLM chat reply. B4's `TemplateChatModel` wraps these.

## Rules the tests enforce
No "safe", "100%" or "guaranteed"; no phone numbers or web addresses in the file (numbers only arrive via `{phone}` from the directory); every sentence ≤ 25 words.
