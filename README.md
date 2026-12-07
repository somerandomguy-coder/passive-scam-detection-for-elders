<div align="center">

# Pausentry

**A calm second opinion before money moves.**

An Android app that helps older Australians check a suspicious text message or phone call,
and tells them, in plain English, how likely it is to be a scam and the one thing to do next.

![Flutter 3.47](https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter&logoColor=white)
![Android](https://img.shields.io/badge/platform-Android-3DDC84?logo=android&logoColor=white)
![Status: prototype](https://img.shields.io/badge/status-prototype-orange)
![Runs on the phone](https://img.shields.io/badge/detection-on--device-0F4C5C)
[![License: Apache 2.0](https://img.shields.io/badge/license-Apache%202.0-blue)](LICENSE)

</div>

<p align="center">
  <img src="docs/screenshots/home.png" width="190" alt="Home screen: message checks are on, with Check a message and Check a phone call">
  &nbsp;
  <img src="docs/screenshots/alert-notification.png" width="190" alt="A new scam text triggers a STOP warning notification with See why, I already replied or paid, and Paste for a full check">
  &nbsp;
  <img src="docs/screenshots/alert-fullscreen.png" width="190" alt="A full-screen STOP warning over the lock screen for a new message">
  &nbsp;
  <img src="docs/screenshots/protect.png" width="190" alt="After tapping I already replied or paid: numbered steps to protect yourself">
</p>
<p align="center"><sub>Home · a warning for a new message · the full-screen STOP when the phone is locked · steps after "I already replied or paid".<br>Real screenshots from a Samsung Galaxy A26, using made-up test messages.</sub></p>

---

## Why

Scams aimed at older people work by rushing them: *your account is locked, pay now,
don't tell anyone.* Most people already know the one thing that would stop the scam,
which is to pause and ask someone. But at that moment there is often no one to ask.

Pausentry is that someone. It gives a second opinion in seconds, explains it in short,
kind sentences, and always ends with **one concrete action**, such as *"Don't tap the link.
Open the CommBank app yourself to check."*

## What it does

| | |
|---|---|
| **Check a message** | Paste it, share it from any app, select text and tap *Check with Pausentry*, or pick a screenshot (read on the phone) |
| **Check a phone call** | A *Pause Script* to end the call safely, then describe the call in your own words, by voice or typing. Pausentry never listens to calls |
| **Warn about new messages** | Opt in, and Pausentry checks new notifications from messaging apps you choose, **on the phone**. A likely scam gets a warning, full-screen if the phone is locked |
| **Help after the fact** | *"I already replied or paid"* switches to numbered recovery steps, without blame |

<p align="center">
  <img src="docs/screenshots/message-stop.png" width="190" alt="A bank message shared into Pausentry: STOP, with three reasons and one next step">
  &nbsp;
  <img src="docs/screenshots/call-check.png" width="190" alt="Check a phone call: the Pause Script, then describe the call by voice">
</p>
<p align="center"><sub>Checking a shared message · checking a phone call</sub></p>

Every result is one of four bands. **There is no "safe" result, and nothing is ever green.**

| Band | Meaning |
|---|---|
| ⬜ **No strong signs** | Nothing obvious, but still check before paying anyone |
| 🟨 **Check** | Something is being asked for (money, a code, a login). Check first, using a number you find yourself |
| 🟧 **Stop** | This looks like a scam. Don't reply, don't tap, don't pay |
| 🟥 **Protect** | You already acted. Here is what to do now, in order |

## How it works

> **Cheap, deterministic code decides. The small language model only talks.**

```mermaid
flowchart LR
    A["Message or call description"] --> T1
    subgraph Phone["Runs on the phone"]
        T1["<b>T1 Sieve</b><br/>normalise · remove personal details<br/>extract links, numbers, asks<br/>36 YAML rules + 29 word lists"]
        T2["<b>T2 Facts</b><br/>official-channel directory<br/>lookalike domains · phishing lists<br/>phone number checks"]
        S["<b>Decide</b><br/>likelihood × consequence<br/>+ floors that nothing lowers"]
        V["<b>Verdict card</b><br/>band · 3 reasons · 1 action<br/>(templates, instant)"]
        T1 --> T2 --> S --> V
    end
    V -. "explain, never decide" .-> L["<b>T3 Chat</b><br/>small LLM behind an output guard<br/>(in progress)"]
```

- **Rules come in three kinds.** *Invariant* rules catch things no real organisation does
  (asking for a "safe account", a one-time code, remote access, gift cards); they set a floor.
  *Heuristics* add points and can only be cancelled by verified facts. *Context* rules raise
  the stakes.
- **Consequence beats wording.** A polite message that asks for money or a code is at least *Check*.
- **The language model can't change anything that matters.** Band, reasons and actions are
  fixed before it runs. Every answer is checked by a guard that rejects "safe", any phone
  number not in the official directory, blame, and anything that contradicts the verdict.
  A rejected or slow answer is replaced by a template, and the app works fully with the model off.

Full design: [architecture](docs/01-architecture.md) · [engine deep dive](docs/02-engine-deep-dive.md).

## Privacy and safety

- **Checks run on the phone.** Detection needs no network connection.
- **Nothing is kept.** Message text, call descriptions and the words read from a screenshot
  stay in memory only, and are never written to disk, logs or analytics.
- **Phone numbers and links shown to you come only from the built-in official directory,**
  never from the message and never from the language model.
- **No call recording, no screen overlays, no accessibility service,** and no human reads your messages.
- **Caller ID never lowers risk**, because it can be faked.
- The design is aligned with ISO 31000 risk language and the NIST AI RMF. It is **not certified**.

These rules are enforced in code and tests; see [`AGENTS.md`](AGENTS.md).

## Status

Pausentry is a **working prototype**, tested on a Samsung Galaxy A26.

| Works today | In progress | Planned |
|---|---|---|
| On-device engine: rules, facts, scoring | Chat (built and tested, not yet on screen) | Eval set and false-low-risk metric |
| Paste, share, select-text, screenshot OCR | Choosing an interaction model ([4 experiments](docs/ux-experiments/README.md)) | Verified official numbers and "Call {org}" buttons |
| Call check with Pause Script and voice | | Adaptive call questions |
| New-message warnings, full-screen STOP | | On-device language model |
| Recovery steps when you've already acted | | Share Card, Scamwatch report |

The full gap analysis and the phased plan to reach the architecture are in the
**[roadmap](docs/04-roadmap.md)**.

## Getting started

You need **Flutter 3.47.x** (pinned) and the Android SDK.

```bash
git clone https://github.com/somerandomguy-coder/passive-scam-detection-for-elders.git
cd passive-scam-detection-for-elders
flutter pub get
flutter analyze && flutter test     # no phone needed
flutter run                         # Android phone with USB debugging on
```

**Try it without a real scam.** Debug builds accept test messages over USB:

```bash
tool/send_test_message.sh stop      # a fake bank scam → STOP warning
tool/send_test_message.sh normal    # an ordinary message → no warning
```

No phone? `flutter run -d chrome` runs the web demo, with buttons that pretend those
messages arrived.

Everything else, including the local LLM, the web demo and the UX experiment builds, is in the
[development guide](docs/00-development.md).

## Project layout

```
lib/engine/        Pure-Dart detection engine (no Flutter imports): rules, facts, scoring
lib/chat/          Chat model interface, Ollama client, template fallback, output guard
lib/ui/            Check screens, verdict card, message-check settings
lib/web_demo/      Browser demo only: demo panel, pretend notifications, Android stubs
android/…/kotlin/  Notification listener, warnings, OCR, speech, share intake
assets/data/       Rules, word lists, official directory, phishing lists, all wording
schema/            The open "second-opinion verdict" JSON format
test/              Engine, chat and UI tests
tool/              Feed refresh, chat benchmark, phone test helpers
```

## Documentation

| Doc | Contents |
|---|---|
| [00 Development](docs/00-development.md) | Setup, phone testing, test messages, data updates |
| [01 Architecture](docs/01-architecture.md) | The 4-tier pipeline, text and call scope, risk bands, privacy |
| [02 Engine deep dive](docs/02-engine-deep-dive.md) | Rules, fact checks, data formats, scoring, LLM constraints |
| [03 Mobile implementation](docs/03-mobile-implementation.md) | Flutter decisions, repo layout, contracts |
| [04 Roadmap](docs/04-roadmap.md) | What's built, what isn't, and the plan |
| [UX experiments](docs/ux-experiments/README.md) | Four interaction models, from passive to one-button |
| [`AGENTS.md`](AGENTS.md) | Non-negotiable rules for every contributor, human or AI |
| [`schema/verdict.schema.json`](schema/verdict.schema.json) | The verdict format |

## Contributing

Read [`AGENTS.md`](AGENTS.md) first: its ten rules (never "safe", the LLM never decides, numbers
only from the directory, redact before any network call, …) are non-negotiable. Pick work from
the [roadmap](docs/04-roadmap.md) in phase order, branch from `main`, and open a pull request
with `flutter analyze` and `flutter test` passing.

## Team

| | Role and focus |
|---|---|
| **Cecilia (Xinlin) Zhu** | Team lead · business, research and product direction |
| **Nam Le** | Tech lead · official-channel directory, fact checks, templates, chat and output guard, Android app, message checks |
| **Nguyen Trong Viet** | Technical · text cleanup, personal-detail redaction, indicator extraction, the YAML rule engine and rules |
| **Karlie Zhang** | Technical · app and older-user experience |

Pausentry started as a hackathon project in December 2026. The original team material is in
[`docs/archive/`](docs/archive/hackathon/README.md).

## License

Licensed under the [Apache License, Version 2.0](LICENSE). See [`NOTICE`](NOTICE).
The licence does not grant use of the Pausentry name.
