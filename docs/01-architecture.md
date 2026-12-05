# Pausentry — Unified Technical Architecture (v1, Text + Call)

> Combines the 6 research sessions in `research/` into one design. Scope is narrowed to two modalities: **Text** (SMS, chat, email body, pasted links) and **Call** (phone calls, before, during or after).

---

## 0. What the research agreed on, and where it conflicted

Four of the decks each propose a "4-tier" pipeline, and the tiers are different in each one:

| Source deck | Tier 1 | Tier 2 | Tier 3 | Tier 4 |
|---|---|---|---|---|
| Technical Architecture | Regex rules | Hash-prefix allowlists | On-device INT4 SLM | UI friction |
| Framework | Rules (T0) | Calibrated SVM/XGBoost | MobileBERT / masked cloud | Out-of-band check |
| Threat Channel Mapping | Deterministic sieve (edge) | Threat-intel enrichment (API) | Constrained LLM synthesis | OOB + family loop |
| Decision report | Rules + parsers | Reputation lookups | LLM (classify + explain, never clear) | Official-channel OOB |

**Every deck agrees on these points, so they are fixed:**
- Rules come first, and the LLM is used for explanation and coverage, not as the judge.
- The system never says "safe".
- Every verdict ends in one concrete action (Stop. Check. Protect.).
- Personal details are redacted before anything goes to the cloud. Nothing is retained, and nothing is used for training.
- Family get involved only when the user chooses to share. No surveillance.
- There's no human review queue.

**How the conflicts are resolved for the MVP:**

| Conflict | Decision | Why |
|---|---|---|
| Trained classifier tier (SVM/XGBoost) | **Drop** | There's no labelled Australian data we can get in 48h. The Framework deck's own numbers show F1 falling from 0.96 to ~0.46 on LLM-written phishing. |
| On-device SLM vs cloud LLM | **Cloud LLM in an AU region, on redacted input only** | The Decision report says Google already owns on-device detection. Our edge is the explanation and the action routing, not where the model runs. On-device stays on the roadmap. |
| Conformal abstention | **Keep the behaviour, defer the maths** | "Uncertain → CHECK, never Safe" becomes a rule. Real conformal calibration needs a labelled calibration set, so it's post-pilot work. |
| Hash-prefix lists | **Defer** | Only matters at scale. For the MVP, query reputation feeds directly with defanged URLs. |
| Tier 4 = UI friction vs OOB vs family | **Merge into one "Decision & Action" tier** | These are all outputs of the same verdict. |

---

## 1. The design principles

1. **The verdict is the product.** One open JSON verdict feeds every surface: the app card, the family card, the Scamwatch export, and a mock bank screen.
2. **Ratchet.** Rules set a floor. The LLM can raise the risk or explain it, but it can never lower it.
3. **No "safe".** The lowest band is *"No strong scam signs — still check before paying."*
4. **Consequence beats probability.** Any request for money, a code or remote access gets at least **CHECK**, however clean the wording looks.
5. **Name the tactic and give one action.** For example: "They're rushing you. Real banks never… → Hang up and call the number on your card."
6. **Hearing a call means hearing the user, not tapping the call.** We never intercept, record or stream the call audio (see §4).

---

## 2. The unified 4-tier pipeline

```
           TEXT (paste / share-sheet)          CALL (guided check / voice line)
                     │                                   │
                     ▼                                   ▼
        ┌──────────────────────── INPUT ADAPTERS ─────────────────────────┐
        │ normalise text            │ user speech → STT, or tap answers   │
        │                           │ → structured call_facts             │
        └───────────────────────────┬──────────────────────────────────────┘
                                    ▼
 T1  DETERMINISTIC SIEVE  (client-side, <50 ms)
     • PII redaction (names, BSB/acct, phone, Medicare, card, addresses)
     • Indicator extraction: URLs, domains, phone numbers, PayID, wallets, amounts, app names
     • Invariant rules (versioned YAML): "safe account", remote-access app, OTP read-out,
       gift card/crypto, brand+link in SMS, homoglyph domain, urgency/secrecy/threat lexicon
     → rule_hits[], risk_floor
                                    ▼
 T2  GROUND-TRUTH ENRICHMENT  (server, AU region, <300 ms, parallel)
     • Domain: RDAP age, Web Risk / URLhaus / PhishTank / OpenPhish
     • Lookalike check vs ~40 official AU domains (allowlist)
     • Official-Channel Directory: is this the org's real number/domain? what's the right one?
     • Phone number: known-scam lists, number type (mobile vs 13/1300/1800), +country code
     → intel_hits[], official_channel
                                    ▼
 T3  CONSTRAINED LLM  (server, AU region, ~1–2 s)
     • Input: redacted text in delimiters + T1/T2 facts. Message = untrusted data.
     • Jobs: (a) classify scam type for unseen narratives, (b) write grade-6 explanation
       assembled FROM signals, (c) for calls: pick next clarifying question
     • Output validated against JSON schema; can_lower_risk = false
     → scam_type, plain_summary, teach_back
                                    ▼
 T4  DECISION & ACTION
     • Risk Rank = max(rule_floor, likelihood × consequence)   [ISO 31000 vocabulary]
     • Band → Stop/Check/Protect UI state + one primary action + official channel
     • Calibrated friction (pause, "say this" script), consented Share Card,
       Scamwatch/ReportCyber export, hash-chained masked audit log
```

**Fallback / kill switch:** if T2 or T3 time out or fail schema validation, return the T1 result at **CHECK** or higher, using templated text. The user always gets an answer within about 3 seconds.

---

## 3. Text modality (the straightforward one)

- **Inputs:** paste box, iOS/Android share sheet into the PWA (Web Share Target), forwarded SMS. Screenshot OCR is an optional input adapter if there's time; it feeds the same pipeline.
- **Rules that do the most work** (from the Threat Mapping and Decision decks):
  - Gov/bank brand + link in SMS (NASC/ATO/banks don't send login links)
  - Foreign country code (+63, etc.) claiming an AU brand
  - Lookalike/punycode domain, domain under 30 days old, `.com.au` missing for an AU brand
  - Toll/parcel "unpaid fee" pattern
  - "Hi Mum, new number" pattern
  - Changed bank details on an invoice
  - Guaranteed/high investment returns
  - Sender shows "Unverified" (SMS Sender ID Register, since July 2026)
- **Do-not-guess boundary:** we can't know if the user really owes a toll, so the action is "open the Linkt app yourself", not "this is fake".

---

## 4. Call modality (where the innovation is)

### 4.1 Hard constraints (from the research)
- **No call audio access.** iOS gives third parties nothing. Android 16/17 blocks accessibility services and sideloading during calls, and Google already runs on-device scam-call detection. Recording or streaming the other party also runs into interception and surveillance-device law (Commonwealth plus state laws, which differ). **We don't touch call audio.** Get legal advice before any variant that does.
- **Caller ID can be spoofed.** A matching "official" number **never** lowers risk. The fix is always to hang up and call back on a number you find yourself.
- **Call scams convert fastest for 60+:** remote access 31.5%, phone impersonation 24.2%, and 80+ have the highest compliance with authority calls (Threat Mapping deck). Of all inputs, calls give the user the least time to think.

### 4.2 The insight: call scams have very few invariant asks
Text scams vary endlessly. Call scams almost always land on one of a small set of **asks that no legitimate organisation makes**:

| Ask | Rule | Band |
|---|---|---|
| Move money to a "safe/secure/holding" account | INV_SAFE_ACCOUNT | STOP |
| Install AnyDesk/TeamViewer/QuickSupport, or "share your screen" | INV_REMOTE_ACCESS | STOP |
| Read out a code sent to your phone | INV_OTP_READOUT | STOP |
| Pay by gift card, crypto, or Bitcoin ATM | INV_IRREVERSIBLE_RAIL | STOP |
| "Don't tell the bank staff or your family" | TAC_SECRECY | STOP (combined with any money ask) |
| Arrest, warrant, deportation or tax-debt threat | TAC_AUTHORITY_THREAT | STOP |
| Family emergency from a new or unknown number (incl. possible AI voice clone) | TAC_FAMILY_EMERGENCY | CHECK → call back on saved number |
| Unsolicited caller claims bank/gov/telco/tech support | CTX_IMPERSONATION | CHECK minimum |
| User already paid, gave codes, or installed an app | STATE_ALREADY_ACTED | PROTECT |

This means the call pipeline can be **mostly deterministic and highly precise**. The LLM is only needed to turn the user's rambling description into these facts and to explain the result kindly.

### 4.3 Three entry points, one engine

**A. "A phone call" guided check (in app)**
- The user picks *Before / During / After a call*.
- **During:** a full-screen **Pause Script** appears first: *"Say: 'I need to check this. I'll call you back.' Then hang up."* This is T4 friction delivered before any analysis.
- Then 4–6 large yes/no tap questions, chosen adaptively. This is the decision tree over the invariant asks above. Example: "Did they ask you to move money?" → "To a new account they called safe?"
- The user can also hold a mic button and **describe the call in their own words**. STT turns that into a transcript, then T1 rules run, then T3 extracts `call_facts`.
- Optional: enter or paste the number that called. T2 checks it against the directory and scam lists, and the result is always shown with the spoofing caveat.

**B. Pausentry voice line (dial-in; strongest innovation and accessibility win)**
- An AU phone number the user rings **after hanging up**. This needs no app, which suits the least tech-confident users. The model is the UK's "159" line.
- A voice agent asks the same adaptive questions conversationally. The pipeline is STT → T1–T3 → TTS of the verdict.
- It finishes by **offering to connect the user to the official number** of the organisation the caller claimed to be, taken from the directory. That makes the out-of-band check one step.
- Only the user's own voice is processed. A notice plays at the start, nothing is recorded, and transcripts are purged after the verdict.

**C. Pre-call (stretch)**
- "Someone said they'll call me back from the ATO" → advice to expect it and to verify by calling 13 numbers yourself.

### 4.4 Call verdict example
```
STOP — this is a scam.
• They asked you to move money to a "safe account". Real banks never do this.
• They asked you to install AnyDesk. That lets them control your phone.
→ [ Call CommBank on the number on your card ]   (directory-verified)
→ [ Ask my person ]        → [ Report to Scamwatch ]
If you already moved money: [ I already paid ] → PROTECT steps
```

---

## 5. Risk Rank (one scale for both modalities)

| Band | UI state | Trigger | Primary action |
|---|---|---|---|
| **NO STRONG SIGNS** (grey, never green) | — | No rule/intel hits, no money/credential ask | "Still check with a number you find yourself before paying." |
| **CHECK** (amber) | CHECK | Any money/code/login ask, impersonation context, LLM uncertain, or a tier failed | Directory-verified official channel |
| **STOP** (orange) | STOP | Invariant rule hit, intel hit, or high LLM likelihood + irreversible rail | Pause, name the tactic, Share Card |
| **PROTECT** (red) | PROTECT | User already sent money, codes or access | Call bank now, ReportCyber, Scamwatch, IDCARE; Lifeline 13 11 14 |

Likelihood and consequence are kept as separate fields (ISO 31000 5-point scales), so a polite message that asks for crypto still lands at ≥ CHECK.

---

## 6. Verdict schema (v0.1, trimmed from the Decision report, with call fields added)

```json
{
  "schema": "second-opinion-verdict/0.1",
  "verdict_id": "sov_…", "issued_at": "…", "expires_at": "…",
  "subject": {
    "modality": "text | call",
    "channel": "sms | chat | email | phone_inbound | voice_line",
    "call_phase": "before | during | after | null",
    "claimed_sender": "CommBank",
    "sender_id_status": "unverified | registered | phone_number | unknown",
    "caller_number_check": { "in_directory": false, "spoofable": true },
    "call_facts": ["asked_safe_account", "asked_remote_access", "secrecy"],
    "redacted_excerpt": "…", "indicators": [ … ]
  },
  "risk": {
    "band": "NO_STRONG_SIGNS | CHECK | STOP | PROTECT",
    "likelihood": { "level": 5, "scale": "ISO31000-5pt" },
    "consequence": { "level": 4, "at_stake": ["money", "device_control"] },
    "rule_floor": "STOP",
    "confidence": { "level": "high", "basis": "2 invariant rules" }
  },
  "signals": [ { "id": "INV_SAFE_ACCOUNT", "source": "rule", "plain": "…" } ],
  "recommended_actions": [ { "code": "HANG_UP_CALL_BACK", "priority": 1, "plain": "…",
                             "official_channel": { "entity": "CBA", "verified_at": "…" } } ],
  "explanation": { "stop_check_protect": "STOP", "summary": "…", "teach_back": "…",
                   "reading_level_target": "grade_6" },
  "provenance": { "engine_version": "…", "rules_version": "…",
                  "llm": { "used_for": ["fact_extraction", "explanation"], "can_lower_risk": false },
                  "human_review": false },
  "sharing": { "trusted_contact_shared": false, "pii_redacted": true },
  "limitations": "This is a second opinion, not a guarantee…"
}
```

---

## 7. Privacy & consent (from the Privacy & Legal deck)

- **Redaction on the client first (T1)**, before any network call. After that, only redacted text and indicators leave the device.
- **Stateless inference.** Raw text and transcripts live in RAM only and are purged after the verdict (APP 11). There's no training on user content.
- **AU-region hosting** for the API, LLM and STT (APP 8). Check each vendor's region and retention terms before choosing.
- **Notice at capture** (APP 5): a one-line plain-English notice in the app, and a spoken notice on the voice line.
- **Consent tiers:** private check by default → user-initiated redacted Share Card → one-tap revoke. The trusted contact gets the verdict card, never the raw message.
- **Anti-impersonation:** verdicts can only be checked by ID inside the app. Publish the line "Pausentry will never call or text you first."
- **Audit log:** masked, hash-chained, and tagged with rules/model version. Say "aligned with ISO 31000/27001/42001 and NIST AI RMF", **never "certified"**.

---

## 8. Hackathon build plan (v1, historical)

*Superseded by [`04-roadmap.md`](04-roadmap.md), which tracks what is built. §10 lists the changes the prototype made to this plan.*

**Stack:** superseded by [`03-mobile-implementation.md`](03-mobile-implementation.md): a Flutter app (Android first) with an on-device Dart engine and a small local LLM served by Ollama for the demo.

**Must-have**
1. Schema v0.1 (JSON Schema file) and a one-page spec
2. T1: ~25 text rules + ~10 call invariant rules, plus redaction
3. T2: RDAP, one reputation feed, a 20-entity Official-Channel Directory, and a lookalike checker
4. T3: an LLM prompt for explanation and call-fact extraction, with the ratchet enforced in code
5. Text check flow and call guided check (tap + speak), both producing the same verdict card
6. Share Card ("Ask my person") and a Scamwatch export
7. Eval set: ~100 scam / ~50 legit texts and ~30 scripted call scenarios. Headline metric: **false-low-risk rate**

**Should-have (the "wow")**
- Pausentry voice line with warm transfer to the official number

**Explicitly out**
- Call audio capture
- Accessibility overlays
- Trained classifiers
- On-device SLM
- Gamification
- Human queues
- Screenshot/email/document modalities (beyond optional OCR)

**3-minute demo:** a fake toll SMS gets shared to Pausentry → STOP. Then an "ATO/bank" call: the user sees the Pause Script mid-call, hangs up, and describes the call by voice → STOP with "safe account + AnyDesk" named → taps "Call CommBank" (directory number) → sends the Share Card to their daughter. Then the same scenario through the dial-in voice line, with no app needed. Closing line: *"One verdict, every surface."*

---

## 9. Open questions for the team
1. Is the voice line must-have or stretch? It's the most innovative piece, but it adds a telephony provider and STT/TTS latency work.
2. Do we include an Android-only "call context" signal (active call + recently installed remote-access app)? It's a strong signal, but Google is closing these APIs and Play policy restricts package queries. The current recommendation is to skip it.
3. Who curates and keeps the Official-Channel Directory current (numbers and domains, `verified_at` date)? It's the single most trusted data in the product.
4. Legal check before the pilot: false "no strong signs" liability (ACL s18), and confirm the voice-line design doesn't count as interception.

---

## 10. Changes since v1 (December 2026)

The prototype made these changes to the plan above. Each keeps the fixed points in §0
(rules decide, never "safe", redact first, no surveillance, no call audio).

1. **New-message checks (opt-in).** With the user's permission, Android Notification access
   lets Pausentry check each new notification from the messaging apps they choose, on the
   phone, with the full engine. Message text stays in memory and is never stored. This
   replaces "the user must remember to check" with "the user is warned", without an
   accessibility service or drawing over other apps.
2. **STOP warnings can take the full screen**, using Android's full-screen notification
   (the same mechanism as alarm clocks), including over the lock screen. Leaving the warning
   returns to the lock screen.
3. **Screenshot OCR is in scope** as an input adapter: on the phone, one picture the user
   picks each time.
4. **Where the LLM runs:** §0 chose a cloud LLM for the hackathon and docs/03 used a laptop.
   The target is now **on the phone**, so that no message content leaves the device. Cloud
   in an Australian region on redacted text is the fallback if on-device quality isn't enough.
   The decision is made in [roadmap](04-roadmap.md) Phase 4.
5. **Interaction model is being tested** across four experiments
   ([`ux-experiments/`](ux-experiments/README.md)), from fully passive to one-button.

Open risks these add: store policy for Notification access and full-screen intents, and
alert fatigue from false STOPs. See [roadmap](04-roadmap.md) §4 and §5.
