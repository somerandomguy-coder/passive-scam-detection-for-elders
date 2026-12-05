# 00: Development guide

How to build, test and run Pausentry, and how to try it on a real phone without anyone
sending you a scam.

## 1. Prerequisites
| Tool | Version | Notes |
|---|---|---|
| Flutter | **3.47.x stable** (pinned in `pubspec.yaml`) | 3.48+ deprecates `package:flutter/material.dart`; see [docs/03 §6](03-mobile-implementation.md#6-dev-setup). Don't run `flutter upgrade` |
| Android SDK + platform-tools | Current | `flutter doctor --android-licenses` |
| An Android phone | Android 10+ (13+ for every feature) | Developed on a Samsung Galaxy A26 |
| Ollama (optional) | Any | Only for the chat work in `lib/chat/` |

## 2. Build and test
```bash
flutter pub get
flutter analyze            # must be clean
flutter test               # engine, chat and UI tests; no phone needed
flutter run                # on the plugged-in phone
```
`lib/engine/**` is pure Dart, so the engine tests need no device or emulator.

## 3. Connect the phone
1. Settings → About phone → tap **Build number** 7 times.
2. Settings → Developer options → turn on **USB debugging**.
3. Plug in over USB-C and tap **Allow** on the phone.
4. `adb devices` should list it. If not: `adb kill-server && adb start-server`, unlock the
   phone, and check the cable carries data.

The debug APK is large (~180 MB) and installs can drop on a loose cable.
`tool/install_ux.sh` retries on its own.

## 4. Try it without real scam messages
Debug builds accept notifications posted over USB as if they came from a messaging app.
Release builds don't.

1. In the app, turn on **message checks** and allow Notification access.
2. From the repo folder:
   ```bash
   tool/send_test_message.sh stop     # bank login scam  → STOP
   tool/send_test_message.sh toll     # toll fee scam    → STOP
   tool/send_test_message.sh check    # "Hi Mum" money   → CHECK
   tool/send_test_message.sh normal   # lunch plans      → nothing
   tool/send_test_message.sh hidden   # "sent a photo"   → "couldn't read it" reminder
   ```
3. To see the full-screen STOP, lock the phone first and wait for the screen to go dark.

For a real SMS, schedule a text to your own number and leave the Messages app before it
arrives. If the conversation is open, Messages shows no notification, so there's nothing
to check.

All test messages are made up, and their web addresses are invented.

## 5. UX experiment branches
The four interaction experiments live in sibling worktrees:
```bash
git worktree add ../pausentry-ux-takeover ux/takeover   # once per branch
tool/install_ux.sh takeover                             # build if needed, install, open
```
See [`ux-experiments/README.md`](ux-experiments/README.md).

## 6. Local LLM for chat (optional)
```bash
ollama serve
ollama pull <small-model>                    # 1–4B instruct model, 4-bit
adb reverse tcp:11434 tcp:11434              # phone's localhost:11434 → laptop
dart run tool/bench_chat.dart <model> ...    # guard pass rate, reading grade, latency
```
`adb reverse` resets when the phone is unplugged. On a laptop without a GPU, expect
~20 s per answer. The app must work fully with the LLM off (AGENTS.md rule 9).

## 7. Updating data
| Data | File | How |
|---|---|---|
| Rules | `assets/data/rules/au-2026-12.yaml` | Each rule needs a positive and a negative test in `test/engine/rules_test.dart` |
| Word lists | `assets/data/lexicons/*.txt` | One phrase per line, lowercase |
| Official numbers and domains | `assets/data/directory/entities.json` | Follow [`directory-verification.md`](directory-verification.md). Unverified numbers are never shown |
| Phishing feeds | `assets/data/feeds/*.txt` | `dart run tool/refresh_feeds.dart` |
| Wording | `assets/data/templates/en-AU.yaml` | Grade-6 English, second person, no blame, never "safe" |

## 8. Branches and commits
- `main` is always green: analyze, test, and (once it exists) the eval gate.
- Work on a short-lived branch (`feat/…`, `fix/…`, `docs/…`, `chore/…`) and open a pull request into `main`.
- `ux/*` branches are long-lived experiments. Don't merge them until one is chosen (roadmap Phase 2).
- Tags mark demos: `demo-2026-12-05`, `live-checks-trial-2026-12-05`.
