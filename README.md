# Pausentry: a calm second opinion before money moves

A Flutter app (Android first) that helps older Australians check a suspicious **text message** or **phone call**. In plain English, it says how likely a scam is, what's at stake, and the one thing to do next. Then it lets them ask questions in a simple chat.

- **Cheap, deterministic engine decides** (rules + official-channel directory + phishing lists), on the device, in milliseconds.
- **A small local LLM only explains and chats.** It can never change the verdict or invent a phone number.
- **No "safe" verdict, ever.** No call recording. No surveillance. Family are involved only when the user taps "Ask my person".

## Docs
| Doc | What's in it |
|---|---|
| [`docs/CONTEXT-FOR-AI.md`](docs/CONTEXT-FOR-AI.md) | **Non-technical / business members:** one self-contained file to paste into any AI for full project context |
| [`docs/00-getting-started.md`](docs/00-getting-started.md) | **Start here.** Setup and everyday prompts to paste into your AI assistant |
| [`docs/01-architecture.md`](docs/01-architecture.md) | The combined architecture from our research: 4-tier pipeline, Text + Call scope, risk bands, privacy |
| [`docs/02-engine-deep-dive.md`](docs/02-engine-deep-dive.md) | The rules, why fact checks exist, what the data looks like, scoring, and how the LLM is constrained |
| [`docs/03-mobile-implementation.md`](docs/03-mobile-implementation.md) | Flutter plan, repo layout, contracts, **team split**, milestones, phone + Ollama setup |
| [`docs/codex/`](docs/codex/) | Ready-to-paste task prompts for Codex, one per builder |
| [`AGENTS.md`](AGENTS.md) | Rules every AI coding agent (and human) must follow |
| [`schema/verdict.schema.json`](schema/verdict.schema.json) | The open "second-opinion verdict" format |

## Team
| Builder | Who (machine) | Area | Branch prefix | Prompt |
|---|---|---|---|---|
| A | **viet** (Windows) | Detection engine: rules, redaction, scoring, call question tree, eval | `a/` | [`docs/codex/builder-a-engine.md`](docs/codex/builder-a-engine.md) |
| B | **nam** (Linux) | Facts + chat: directory, lookalikes, feeds, RDAP, templates, local LLM + guard | `b/` | [`docs/codex/builder-b-facts-chat.md`](docs/codex/builder-b-facts-chat.md) |
| C | **karlie** (macOS) | App & elder UX: screens, share sheet, call flow, voice, verdict card, chat UI | `c/` | [`docs/codex/builder-c-app.md`](docs/codex/builder-c-app.md) |

**Just cloned?** Follow [`docs/00-getting-started.md`](docs/00-getting-started.md). It has a 30-minute checklist for each of you.

## Quick start
```bash
flutter pub get
flutter test
flutter run            # Android phone on USB-C with USB debugging on
```
Phone + local LLM setup: see [docs/03 §6](docs/03-mobile-implementation.md#6-dev-setup).
