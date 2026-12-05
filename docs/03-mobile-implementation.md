# 03: Mobile Implementation Plan (Flutter, Android first)

This is the build plan. [`01-architecture.md`](01-architecture.md) explains **what** the system is and why, and [`02-engine-deep-dive.md`](02-engine-deep-dive.md) explains **how the engine decides**. This doc explains **how we build it in Flutter with 3 people working in parallel**.

---

## 1. Key decisions

| Decision | Choice | Why |
|---|---|---|
| Framework | **Flutter**, one codebase | One engine and one UI for Android and iOS. We can demo on a real Android phone over USB-C today. |
| First platform | **Android** | No Mac needed, easy USB debugging, and the share sheet into the app is straightforward. iOS comes later and needs a Mac. |
| Where detection runs | **On the phone, in pure Dart** (`lib/engine/`) | Redaction happens before anything leaves the device. It's fast (<50 ms), works offline, and is testable with `flutter test` without a phone. |
| Fact checks | On the phone: bundled directory + feed lists + live RDAP (cached) | Mostly in-memory lookups (see deep-dive §3). |
| LLM chat | **Small local model served by Ollama on a laptop**, reached over USB with `adb reverse` | It's the fastest reliable path for a demo. A `ChatModel` interface means we can swap in an on-device model later without touching the UI. |
| LLM fallback | Templates | The app must work fully with the LLM off. |
| Modalities | **Text** (paste + Android share sheet) and **Call** (guided tap questions + speak-to-describe) | Agreed scope. |
| Out of scope | Call audio capture, accessibility overlays, trained classifiers, gamification, screenshot OCR, voice dial-in line (stretch only) | See architecture §8. |

---

## 2. Repo layout

```
.
├── AGENTS.md                      # instructions for Codex / AI agents (read first)
├── README.md
├── docs/
│   ├── 01-architecture.md
│   ├── 02-engine-deep-dive.md
│   ├── 03-mobile-implementation.md   # this file
│   └── codex/                        # copy-paste task prompts per builder
├── schema/verdict.schema.json        # the open verdict format (contract)
├── pubspec.yaml                      # Flutter app (created at repo root)
├── lib/
│   ├── main.dart
│   ├── engine/                    # PURE DART: no `package:flutter` imports allowed
│   │   ├── models.dart            # CONTRACT: Verdict, Band, Indicators, RuleHit… (frozen early)
│   │   ├── engine.dart            # PausentryEngine facade (checkText / checkCall)
│   │   ├── normalise.dart         # Builder A
│   │   ├── redact.dart            # Builder A
│   │   ├── extract.dart           # Builder A
│   │   ├── rules.dart             # Builder A: YAML rule engine + lexicon matcher
│   │   ├── score.dart             # Builder A: likelihood × consequence → band
│   │   ├── recommend.dart         # Builder A: actions from rules + directory
│   │   ├── call_tree.dart         # Builder A: adaptive question tree logic
│   │   └── facts/                 # Builder B
│   │       ├── fact_checker.dart  # interface + composite
│   │       ├── directory.dart     # official-channel directory
│   │       ├── lookalike.dart     # punycode, confusables skeleton, Levenshtein, brand-token
│   │       ├── feeds.dart         # phishing feed sets
│   │       ├── rdap.dart          # domain age (cached)
│   │       └── phone.dart         # number parsing, country, AU number types
│   ├── chat/                      # Builder B
│   │   ├── chat_model.dart        # interface
│   │   ├── ollama_chat_model.dart
│   │   ├── template_chat_model.dart  # fallback, no LLM
│   │   ├── prompt_builder.dart
│   │   └── output_guard.dart
│   └── ui/                        # Builder C
│       ├── home_screen.dart
│       ├── text_check_screen.dart
│       ├── call_check_screen.dart
│       ├── verdict_card.dart
│       ├── chat_screen.dart
│       ├── share_card.dart
│       └── theme.dart             # large type, high contrast
├── assets/data/                   # bundled data (owned as marked)
│   ├── rules/au-2026-12.yaml      # A
│   ├── lexicons/*.txt             # A
│   ├── call_questions.yaml        # A (content), C renders it
│   ├── directory/entities.json    # B
│   ├── brands/brand_tokens.json   # B
│   ├── feeds/*.txt                # B (snapshot; refreshed by tool/)
│   └── templates/en-AU.yaml       # B (sentences), A references ids
├── test/
│   ├── engine/                    # A + B unit tests
│   └── chat/                      # B guard tests
├── tool/
│   ├── eval.dart                  # A: runs eval set, prints metrics
│   └── refresh_feeds.dart         # B
└── eval/
    ├── texts_scam.jsonl           # A
    ├── texts_legit.jsonl          # A
    └── calls_scenarios.jsonl      # A
```

**Ownership rule:** each file has one owner. If you need a change in someone else's file, ask them or open a small PR. `lib/engine/models.dart` and `schema/verdict.schema.json` are **shared contracts**: change them only after agreeing as a team.

---

## 3. Contracts (freeze these first)

`lib/engine/models.dart` (abridged; the real file is the source of truth):

```dart
enum Band { noStrongSigns, check, stop, protect }
enum Modality { text, call }
enum Channel { sms, chat, email, phoneInbound, unknown }
enum CallPhase { before, during, after }
enum RuleType { invariant, heuristic, context }

class CheckInput { Modality modality; Channel channel; String? text; CallPhase? callPhase;
                   Map<String, Answer> callAnswers; String? callerNumber; }
class Indicators { String? senderRaw; String? senderCountry; bool senderIsAu; String? claimedBrand;
                   List<UrlIndicator> urls; List<String> phones; Set<String> asks; bool hasDeadline; }
class RuleHit  { String id; RuleType type; int points; Band? floor; int consequence;
                 String tactic; String plain; String? action; }
class FactHit  { String id; int points; Band? floor; List<String> offsets; String plain; }
class RecommendedAction { String code; int priority; String plain; OfficialChannel? channel; }
class Verdict  { String verdictId; DateTime issuedAt; Band band; int likelihood; int consequence;
                 List<RuleHit> ruleHits; List<FactHit> factHits; List<String> tactics;
                 List<RecommendedAction> actions; String headline; List<String> reasons;
                 String? teachBack; String redactedExcerpt; Provenance provenance;
                 Map<String, dynamic> toJson(); }   // must validate against schema/verdict.schema.json
```

Interfaces:
```dart
abstract class FactChecker { Future<List<FactHit>> check(Indicators ind); }
abstract class ChatModel   { Stream<String> reply(ChatContext ctx); }   // ctx = verdict + history + user msg
class PausentryEngine      { Future<Verdict> check(CheckInput input); }
```

**The stub-first rule:** `PausentryEngine.check()` ships on day 0 as a stub that returns a hard-coded CHECK verdict, so Builder C can build every screen immediately. Builder A replaces the internals without changing the signature.

---

## 4. Team split (3 builders)

### Builder A: Detection Engine ("the brain"), **viet**
Owns: `lib/engine/{normalise,redact,extract,rules,score,recommend,call_tree,engine}.dart`, `assets/data/{rules,lexicons,call_questions.yaml}`, `eval/`, `tool/eval.dart`, `test/engine/` (except facts).
Deliverables:
1. Normalise (NFKC, zero-width strip, de-leet), redact (account/BSB/card with Luhn/Medicare/phone/name/address), extract indicators.
2. YAML rule engine with invariant/heuristic/context rules, lexicon matching, and `offset_by` support.
3. ~25 text rules and ~10 call rules with lexicons ([deep-dive §2.4](02-engine-deep-dive.md)).
4. Scoring and band matrix ([deep-dive §4](02-engine-deep-dive.md)), plus recommendation.
5. Call question tree: `call_questions.yaml` + `call_tree.dart` (next question given answers; stops on an invariant; "Not sure" counts as yes).
6. Eval set: 100 scam + 50 legit texts and 30 call scenarios, with `dart run tool/eval.dart` printing the **false-low-risk rate** (must be ~0) and the false-alarm rate.

### Builder B: Facts + Chat ("the ground truth and the voice"), **nam**
Owns: `lib/engine/facts/`, `lib/chat/`, `assets/data/{directory,brands,feeds,templates}`, `tool/refresh_feeds.dart`, `test/chat/`, facts tests.
Deliverables:
1. Official-Channel Directory: ~20 AU organisations, each **verified against the official website** with `verified_at` and `source`. `never_does` entries auto-generate invariant rules (coordinate with A).
2. Lookalike detector (punycode, confusables skeleton, Levenshtein ≤2, brand token in an unofficial domain).
3. Feed sets (OpenPhish/URLhaus snapshot + refresh tool), RDAP domain age with a 24 h cache and timeout, phone parsing (country, AU mobile/13/1300/1800).
4. `templates/en-AU.yaml`: the plain sentences for headlines, reasons, actions and teach-backs by band. These must make sense **without the LLM**.
5. Chat: `OllamaChatModel` (streaming), `TemplateChatModel` (fallback), prompt builder ([deep-dive §6.2](02-engine-deep-dive.md)), output guard ([deep-dive §6.3](02-engine-deep-dive.md)).
6. Benchmark 2–3 small Ollama models (1–4B, 4-bit) on 20 follow-up questions. Pick one and record the result in `docs/04-model-choice.md`.

### Builder C: App & Elder UX ("the face"), **karlie**
Owns: `lib/main.dart`, `lib/ui/`, `pubspec.yaml` (coordinate deps), Android config, and the demo.
Deliverables:
1. Home: two giant buttons, **"Check a message"** and **"Check a phone call"**.
2. Text check: paste box plus **Android share-sheet target** (share an SMS into Pausentry).
3. Call check: Before/During/After picker. **During** shows the full-screen Pause Script first. Then tap questions driven by `call_tree` (Yes/No/Not sure), a hold-to-speak mic (speech-to-text), and an optional caller-number field.
4. Verdict card: band colour (never green), headline, ≤3 reasons, one primary action button (`tel:` link to the directory number), secondary actions, and "I already did it" → PROTECT.
5. Chat screen: suggested-reply chips, streaming text, read-aloud (TTS) on every message.
6. Share Card ("Ask my person"): consent screen, then share the redacted verdict card via the system share sheet.
7. Accessibility: base text ≥ 20sp, honours system font scaling, contrast at WCAG AA or better, tap targets ≥ 56dp, no time limits, no jargon.
8. Demo script and screen recording.

---

## 5. Milestones (adjust to the hackathon clock)

| # | Goal | Done when |
|---|---|---|
| **M0** | Contracts and skeleton | App runs on a phone; stub engine returns a verdict; `models.dart` agreed |
| **M1** | Text path end-to-end | Pasting or sharing the CommBank SMS example gives STOP with real reasons (rules + facts), shown on the card |
| **M2** | Call path end-to-end | The "safe account + AnyDesk" call by taps **and** by voice gives STOP; Pause Script works |
| **M3** | Chat | Follow-up "but they knew my name?" gets a grounded, guarded answer from the local LLM; the template fallback works with Ollama off |
| **M4** | Eval and polish | Eval numbers on a slide, Share Card, read-aloud, demo rehearsed twice |

Integration rhythm: merge to `main` at least every 3–4 hours. Every merge must pass `flutter analyze && flutter test`.

---

## 6. Dev setup

### Flutter version (pinned)
Use **Flutter 3.47.x stable** (tested with **3.47.9**, Dart 3.13.7). `pubspec.yaml` enforces this, so `flutter pub get` fails on any other version.
- Why: Flutter 3.48+ deprecates `package:flutter/material.dart`, so `flutter analyze` fails on our code. Flutter 3.44 and older ship a Dart that's too old for our `sdk: ^3.13.2`.
- Install: download `flutter_linux_3.47.9-stable.tar.xz` (or the Windows/macOS 3.47.9 build) from https://docs.flutter.dev/release/archive, check its SHA-256 against that page, and extract it. Don't run `flutter upgrade`, because that moves you off 3.47.
- Moving to a newer Flutter is a team decision: one PR that bumps the range in `pubspec.yaml`, migrates the deprecated imports, and updates this section.

### Flutter on an Android phone over USB-C
1. On the phone: Settings → About → tap **Build number** 7 times → Developer options → enable **USB debugging**.
2. Plug in, then accept the "Allow USB debugging" prompt on the phone.
3. Run `flutter devices` (the phone should be listed), then `flutter run`.
4. If the phone isn't listed on Linux: `adb kill-server && adb start-server`, and check the cable carries data (some USB-C cables are charge-only).

### Local LLM (Ollama) reachable from the phone over the same USB cable
```bash
ollama serve                       # on the laptop
ollama pull <small-model>          # e.g. a 1–4B instruct model; see docs/04-model-choice.md
adb reverse tcp:11434 tcp:11434    # phone's localhost:11434 → laptop's Ollama
```
The app calls `http://127.0.0.1:11434/api/chat`. Android blocks plain HTTP by default, so allow cleartext for `127.0.0.1` in the debug build via a network security config. Never enable it for release.

### Commands
```bash
flutter pub get
flutter analyze
flutter test                 # engine + chat tests, no phone needed
dart run tool/eval.dart      # detection metrics
flutter run                  # on the phone
```

---

## 7. Package suggestions (verify each on pub.dev before adding)
- `yaml`: load rules and templates
- `http`: RDAP and Ollama
- `receive_sharing_intent` (or similar): Android share-sheet target
- `speech_to_text`: speak-to-describe. Note: on many Android devices this uses Google's recogniser, which may be cloud-based; check for an on-device option and say so in the privacy notice
- `flutter_tts`: read-aloud
- `url_launcher`: `tel:` links to official numbers
- `share_plus`: Share Card
- a pure-Dart phone number parser (e.g. `phone_numbers_parser`) and `punycode`

Write our own small Levenshtein, confusables map and registered-domain extraction (with a bundled public-suffix subset) rather than pulling in heavy packages.

---

## 8. Safety checklist (every PR touching engine/chat)
- [ ] No code path outputs the word "safe" as a verdict, and there's no green band.
- [ ] The LLM can't change `band` or `actions` (enforced in code, not only in the prompt).
- [ ] Phone numbers and URLs shown to the user come only from `directory/entities.json`.
- [ ] Redaction runs before any network call. Tests cover BSB, account, card, Medicare, phone, name.
- [ ] No raw message or transcript is written to disk or logs.
- [ ] Any money/code/login ask results in at least CHECK.
- [ ] A matching caller ID never lowers risk.
