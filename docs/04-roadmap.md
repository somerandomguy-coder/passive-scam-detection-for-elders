# 04: Roadmap: from prototype to the architecture

This plan takes Pausentry from today's working prototype to the system described in
[`01-architecture.md`](01-architecture.md) and [`02-engine-deep-dive.md`](02-engine-deep-dive.md).
It starts from an honest audit of what exists (§1). Every phase has a reason for its place
in the order and a "done when" test (§3). Dates are left out on purpose: each phase ends
when its exit test passes, not on a calendar day.

Status as of **5 December 2026**, branch `main`.

---

## 1. Where we are: the architecture, part by part

Legend: ✅ built and tested · 🟡 built but not used, or partly built · ❌ not started

### Input adapters (docs/01 §2, §3, §4.3)
| Part | Status | Evidence / gap |
|---|---|---|
| Paste a message | ✅ | `lib/ui/paste_check_screen.dart` |
| Share sheet and "select text → Check with Pausentry" | ✅ | `ACTION_SEND` and `ACTION_PROCESS_TEXT` in `MainActivity.kt` |
| Screenshot OCR | ✅ | ML Kit on the phone, `InputTools.kt`. The user picks the picture each time |
| Describe a call by voice | ✅ | On-device `SpeechRecognizer` only; never call audio |
| Pause Script during a call | ✅ | `lib/ui/call_check_screen.dart` |
| Adaptive yes/no call questions | ❌ | Rules already reference `q_*` ids, but `assets/data/call_questions.yaml` and the tree logic don't exist |
| New-message checks (Notification access) | ✅ | `MessageCheckService.kt` + real engine in a headless Dart isolate. **Goes beyond the v1 spec** (see §4) |
| Pausentry voice line (dial-in) | ❌ | Stretch in v1 |
| Web demo in a browser | ✅ | `lib/web_demo/`: same screens and engine, made-up messages only. Android-only parts are stubbed; deployed by Vercel from GitHub (`vercel.json`, `tool/vercel_build.sh`) ([docs/00 §9](00-development.md#9-web-demo)) |

### T1: deterministic sieve
| Part | Status | Evidence / gap |
|---|---|---|
| Normalise, redact PII, extract indicators | ✅ | `lib/engine/{normalise,redact,extract}.dart`, every redaction pattern tested |
| Rules | ✅ | `assets/data/rules/au-2026-12.yaml`: 36 rules (7 invariant, 22 heuristic, 7 context) + 29 lexicons + invariants generated from the directory's `never_does` |
| Sender ID status ("Unverified" senders) | 🟡 | Lexicon only; no structured `sender_id_status` input |

### T2: ground-truth facts
| Part | Status | Evidence / gap |
|---|---|---|
| Official-Channel Directory | 🟡 | 20 entities, **0 numbers verified**, so the app shows no phone numbers at all and every action is generic ("a number you find yourself"). See [`directory-verification.md`](directory-verification.md) |
| Lookalike / punycode / brand-token domains | ✅ | `facts/lookalike.dart` |
| Phishing feed sets | 🟡 | Bundled snapshot (~300 URLs). `tool/refresh_feeds.dart` is manual; nothing updates on the phone |
| Phone number parsing (country, AU number types) | ✅ | `facts/phone.dart` |
| RDAP domain age | 🟡 | `facts/rdap.dart` is written and tested, but the engine runs with no network, so it never runs |

### T3: constrained LLM
| Part | Status | Evidence / gap |
|---|---|---|
| Chat interface, Ollama client, template fallback | 🟡 | `lib/chat/`, tested, **not connected to any screen** |
| Grounded prompt + output guard | 🟡 | Tested. The prompt still uses `basicRedact`, not the engine's full redactor |
| Model choice | 🟡 | `tool/bench_chat.dart` exists; no decision recorded. Laptop CPU takes ~20 s per answer |
| Call-fact extraction (speech → `call_facts`) | ❌ | Calls are scored by rules on the transcript today |
| On-device model | ❌ | |

### T4: decision and action
| Part | Status | Evidence / gap |
|---|---|---|
| Likelihood × consequence, invariant floors, bands | ✅ | `lib/engine/engine.dart`, matches docs/02 §4 |
| One primary action from templates | ✅ | Phone numbers never come from the message |
| Verdict card, never green, never "safe" | ✅ | `lib/ui/verdict_card.dart`, `band_style.dart` (tested) |
| STOP warnings: heads-up / full-screen | ✅ | `MessageCheckNotifications.kt` |
| Read-aloud on verdicts | 🟡 | Only on the UX experiment branches. AGENTS.md requires it everywhere |
| "Call {org}" button with a verified number | ❌ | Blocked by directory verification |
| Share Card ("Ask my person") | ❌ | |
| Scamwatch / ReportCyber export | ❌ | |
| Verdict JSON valid against `schema/verdict.schema.json` | 🟡 | `Verdict.toJson()` exists; no test validates it against the schema |
| Masked, hash-chained audit log | ❌ | |

### Quality, privacy, delivery
| Part | Status | Evidence / gap |
|---|---|---|
| Unit and widget tests | ✅ | ~290 tests, `flutter analyze` clean |
| **Eval set and `tool/eval.dart`** | ❌ | **The headline metric, false-low-risk rate, has never been measured.** Every threshold in the engine is untuned |
| Continuous integration | ❌ | Nothing runs on pull requests |
| Release build | ❌ | Only debug builds (~180 MB) have run; no signing, no size work |
| iOS | ❌ | Flutter scaffold only |
| Spec matches the code | 🟡 | Message checks, full-screen alerts and OCR are in the code but not in docs/01 (§4 below) |

**In one sentence:** the deterministic engine and the Android input paths are real; the
trust data, the measurement, the LLM and every "after the verdict" feature are not.

---

## 2. Principles for the order of work

1. **Measure before tuning.** Without an eval set, every rule change is a guess. Eval comes first.
2. **Trust data before features.** A "Call CommBank" button is worthless, and harmful, until the
   number is verified. Directory verification comes before any button that uses it.
3. **Finish the text path before the call path.** Text has more volume and better test data;
   calls reuse the same engine.
4. **The LLM is added last to each path.** Each feature must work with templates first
   (AGENTS.md rule 9). The LLM then improves wording, never the decision.
5. **Each phase leaves `main` shippable:** `flutter analyze`, `flutter test` and the eval gate pass.

---

## 3. Phases

### Phase 1: Measure and secure the foundation
*Why first:* everything later is judged by these numbers, and the directory gates every action.

| Work | Done when |
|---|---|
| **Eval set** in `eval/`: ~100 scam and ~50 legitimate AU texts, ~30 scripted call scenarios (docs/01 §8 item 7). Sources: Scamwatch alerts, bank warning pages, our own real legitimate messages, **with all personal details removed** | Files committed with a short `eval/README.md` on where each set came from and how it was de-identified |
| **`tool/eval.dart`**: runs the engine over the set and prints per-band confusion, false-low-risk rate (scam → NO_STRONG_SIGNS), false-alarm rate (legit → STOP) and the rules that fired | `dart run tool/eval.dart` prints the table; numbers go in this doc |
| **Tune** rule points and thresholds (docs/02 §4) on the eval set | False-low-risk rate = 0 on the set, false-alarm rate written down |
| **CI** (GitHub Actions): analyze, test, eval, with the build failing if false-low-risk rises above 0 | A PR that weakens a rule turns red |
| **Verify the directory**, starting with commbank, ato, linkt, auspost, mygov, scamwatch, idcare, lifeline | 8+ entities with `verified_at`; a test fails if any shown number lacks it |
| **Schema test**: `Verdict.toJson()` validated against `schema/verdict.schema.json` | Test in `test/engine/` |
| **Spec update**: write the changes in §4 into docs/01 | docs/01 §10 matches the code |

### Phase 2: Complete the text path (docs/01 §3, §2 T4)
*Why next:* it is the most common case, and all its inputs already work.

| Work | Done when |
|---|---|
| **Choose one interaction model** from the UX experiments ([`ux-experiments/`](ux-experiments/README.md)) by testing each with 3–5 older people, then merge it | Decision written in `ux-experiments/README.md`; branch merged; others archived |
| **Directory-verified actions**: "Call {org}" / "Open the {org} app" buttons, using only verified directory numbers | STOP on the CommBank example shows a verified CommBank number; unverified entities still show generic wording |
| **Read-aloud** on every verdict and chat answer (platform TTS, engine sentences only) | AGENTS.md UI rule met on every screen |
| **Chat screen** using `GuardedChatModel` → template fallback; use the engine's redactor in `PromptBuilder` | M3 in docs/03: "but they knew my name?" gets a grounded, guarded answer; works with the LLM off |
| **Share Card** ("Ask my person"): the redacted verdict card, never the raw message, through the Android share sheet | One tap from any CHECK/STOP verdict; test proves no message text is in it |
| **Scamwatch / ReportCyber export**: pre-filled, redacted summary the user can copy | Available from STOP and PROTECT |

### Phase 3: Complete the call path (docs/01 §4)
*Why here:* the engine, Pause Script and voice input exist; the adaptive questions are the missing core.

| Work | Done when |
|---|---|
| `assets/data/call_questions.yaml` + `lib/engine/call_tree.dart`: 4–6 adaptive yes/no questions over the invariant asks (docs/01 §4.2) | Pure Dart, tested; the rules' `q_*` ids resolve |
| Tap-question UI after the Pause Script, alongside "Talk" | M2 in docs/03: "safe account + AnyDesk" gives STOP by taps **and** by voice |
| Caller number check with the spoofing caveat (rule 7: a matching number never lowers risk) | Test: an official-looking caller ID never lowers the band |
| Call scenarios in the eval set pass with false-low-risk = 0 | Eval table includes calls |

### Phase 4: The LLM on the phone (T3)
*Why after 2 and 3:* the LLM only phrases and extracts; the screens and fallbacks it plugs into must exist first.

**Decision to make at the start of this phase, recorded in this doc:** run the model on the phone,
or in a cloud region in Australia on redacted text (docs/01 §0 chose cloud for the hackathon;
docs/03 used a laptop). Recommendation: **on the phone first**, because "nothing leaves your phone"
is Pausentry's strongest privacy promise; use cloud only if on-device quality fails the bar below.

| Work | Done when |
|---|---|
| Benchmark candidate small models with `tool/bench_chat.dart` (guard pass rate, reading grade, latency) | Results table here; one model chosen |
| On-device runtime behind the existing `ChatModel` interface (e.g. Google's LiteRT / MediaPipe LLM inference via a Flutter plugin; verify the package on pub.dev first) | Chat works in airplane mode on the test phone |
| Model download on first use (Wi-Fi only, resumable, can be deleted), never bundled in the APK | App install size unchanged |
| Bar for shipping: guard pass rate ≥ 90%, under 5 s to first words on a mid-range phone, template fallback after a timeout | Measured on the Samsung A26 |
| Call-fact extraction: speech transcript → `call_facts` as JSON checked against a schema, **can only add facts, never remove** | Eval calls described in free speech score the same as by taps |

### Phase 5: Live facts, opt-in (T2 online)
*Why late:* this is the first time anything leaves the phone, so redaction, consent and kill-switches must already be proven.

| Work | Done when |
|---|---|
| RDAP domain age, live, for the **domain only** (no message text), cached | "Website set up 3 days ago" appears on new domains; offline still works |
| Feed updates: signed, dated feed bundles downloaded on Wi-Fi | The phone's feed list is less than 7 days old |
| Reputation lookups (e.g. Google Web Risk) through a small proxy in an Australian region, with defanged URLs only | Privacy review done; timeouts fall back to T1 at CHECK or higher (docs/01 §2 kill switch) |

### Phase 6: Pilot readiness
| Work | Done when |
|---|---|
| **Store policy review** for Notification access, `USE_FULL_SCREEN_INTENT` (Google Play limits it for non-calling, non-alarm apps) and, if chosen, screen capture | Written justification per permission, or the feature is changed |
| **Legal review**: misleading-conduct risk of a "no strong signs" result (ACL s18), privacy notice (APP 5), and that the call features involve no interception | Advice received and reflected in the copy |
| Accessibility audit: TalkBack, 200% text, contrast, 56 dp targets | Checklist passes on two phones |
| Release build: signing, size (split per ABI, shrink), crash reporting **without** message content | Release APK installs and passes the eval on-device |
| App identity: a Pausentry launcher and notification icon (the launcher still uses Flutter's default), app name and store listing | No Flutter placeholder assets remain |
| Masked, hash-chained audit log (rules and model version per verdict, no content) | Matches docs/01 §7 |
| Small pilot with older users and their families | Plan and consent forms approved |

### Later
- Pausentry voice line (docs/01 §4.3 B), with a telephony provider and a legal check.
- iOS: paste, share extension and OCR. iOS has no equivalent of Notification access.
- Calibrated abstention (docs/01 §0), once the eval set is large enough.

---

## 4. Changes to the v1 spec that the code already made

These were built during the prototype phase and need to be accepted, changed or removed
in docs/01 (Phase 1):

| Change | Where | Why it fits the rules | Open risk |
|---|---|---|---|
| **New-message checks** through Android Notification access: every new notification from chosen messaging apps is checked on the phone | `MessageCheckService.kt`, `lib/background_check.dart` | User opts in; text stays in memory; no overlay, no accessibility service; real engine decides | Store policy; messages hidden by the sending app can't be read (the app nudges instead) |
| **Full-screen STOP warning** over the lock screen | `MessageCheckNotifications.kt` | Android's own full-screen notification, not "draw over other apps"; returns to the lock screen when closed | Store policy limits on full-screen intents |
| **Screenshot OCR** (docs/01 §8 listed it as optional) | `InputTools.kt` | On-device, one picture the user chooses | None beyond accuracy |
| **Data-driven fallback rules** when the background engine is slow | `assets/data/demo/message_check_rules.json` | Labelled "simulated"; never lower than the engine would be | Keep in sync with the main rules, or remove once the engine is always ready |

---

## 5. Risks to watch

| Risk | Effect | Mitigation |
|---|---|---|
| No eval set | Untuned thresholds; a missed scam is invisible | Phase 1 before any new rules |
| Directory goes stale | A wrong official number is the worst possible error | `verified_at` on every number, a re-check schedule, and a test that blocks unverified numbers |
| Android restricts Notification access or full-screen intents further | New-message checks stop working | Paste, share and OCR still work; keep them first-class |
| Alert fatigue from false STOPs | People turn checks off | Track false-alarm rate in eval; CHECK uses a quiet notification |
| LLM says something unsafe | Loss of trust | Output guard, can never change the band, template fallback, eval on guard pass rate |
