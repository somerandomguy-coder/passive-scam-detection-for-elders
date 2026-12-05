# AGENTS.md: instructions for Codex and other AI coding agents

Read this file fully before writing code. Then read the doc for your task:
- `docs/01-architecture.md`: what Pausentry is and why (the 4-tier pipeline, Text + Call scope)
- `docs/02-engine-deep-dive.md`: rules, fact checks, data formats, scoring, the chat prompt and guard
- `docs/03-mobile-implementation.md`: Flutter layout, contracts, setup
- `docs/04-roadmap.md`: what's built, what's not, and the order of work
- `docs/00-development.md`: build, test, and try it on a phone

## What we're building
**Pausentry** is a phone app that gives older Australians (60+) a calm, plain-English **second opinion** on a suspicious **text message** or **phone call** before money or credentials move. It tells them how likely a scam is, what's at stake, and **one concrete thing to do next**. Then it lets them chat about it in simple language.

Selling point: **trustworthy recommendations plus elder-friendly explanation and chat.**
Core design: **cheap deterministic code decides; the small local LLM only talks.**

## Architecture in one screen
```
input (text | call answers/transcript)
 → T1 on-device: normalise → redact PII → extract indicators → YAML rules (invariant / heuristic / context)
 → T2 facts:     official-channel directory, lookalike domains, phishing feed sets, RDAP domain age, phone parsing
 → score:        likelihood (points) × consequence (what's asked) + invariant floors → Band
 → recommend:    actions from rules + directory (phone numbers ONLY from directory)
 → VERDICT CARD  (templates, instant, works with no LLM)
 → T3 chat:      local small LLM (Ollama) rephrases verdict + answers follow-ups, behind an output guard
```
Bands: `noStrongSigns` (grey, never green, never "safe") · `check` (amber) · `stop` (orange) · `protect` (red: user already acted).

## Non-negotiable rules (a PR that breaks these will be rejected)
1. **Never output "safe".** There's no safe band and no green colour. The lowest wording is "No strong scam signs, but still check before paying."
2. **The LLM never decides.** It can't change `band`, `actions`, `likelihood` or `consequence`. Enforce this in code.
3. **Phone numbers and URLs shown to users come only from `assets/data/directory/entities.json`.** Never take them from the message, and never from LLM output. The output guard strips any others.
4. **Redact before any network call.** No raw message, transcript or PII is written to disk, logs or analytics.
5. **Consequence beats wording.** Any money, code, login or remote-access ask gives at least `check`.
6. **Invariant rules set a floor that nothing lowers.** Heuristics can be offset only by verified facts (`offset_by`).
7. **A caller ID that matches an official number never lowers risk** (caller ID can be spoofed).
8. **No call-audio capture**, no accessibility-service overlays, no gamification, no human review queue.
9. **The app must work fully with the LLM off** (template fallback).
10. Say "aligned with" standards (ISO 31000/27001/42001, NIST AI RMF), never "certified".

## Code conventions
- Flutter app at the repo root. `lib/engine/**` is **pure Dart**: never import `package:flutter` there (it must run under `dart test`/`flutter test` and `dart run tool/eval.dart`).
- `lib/engine/models.dart` and `schema/verdict.schema.json` are shared contracts. Don't change field names or signatures unless your task explicitly says so. If you must, update both files and every caller in the same PR.
- Data lives in `assets/data/` (YAML/JSON/TXT), not hard-coded in Dart. Rule sentences shown to users live in YAML (`plain:` / templates).
- Every rule needs at least one positive and one negative test. Every redaction pattern needs a test.
- User-facing copy: grade-6 reading level, short sentences, second person, no jargon, no blame. Australian English.
- UI: base text ≥ 20sp, honour system text scaling, tap targets ≥ 56dp, WCAG AA contrast or better, a read-aloud button on verdicts and chat.
- Keep dependencies few. Verify a package on pub.dev before adding it, and mention it in the PR.

## Commands
```bash
flutter pub get
flutter analyze            # must be clean
flutter test               # must pass
dart run tool/eval.dart    # (planned, roadmap Phase 1) detection metrics; false-low-risk rate must stay ~0
flutter run                # on a USB-connected Android phone
adb reverse tcp:11434 tcp:11434   # lets the phone reach Ollama on the laptop
```

## Workflow
- Branch per task: `feat/…`, `fix/…`, `docs/…`, `chore/…`. Make small PRs into `main`. `ux/*` branches are experiments; don't merge them without a decision (docs/ux-experiments).
- Before finishing a task: run `flutter analyze` and `flutter test`, and update docs if behaviour changed.
- Pick work from `docs/04-roadmap.md` in phase order, and update its status table when you finish.
- If a requirement is ambiguous, follow docs/02, then docs/01. If they still don't answer it, pick the safer option (higher band, fewer claims) and leave a `// DECISION:` comment.
