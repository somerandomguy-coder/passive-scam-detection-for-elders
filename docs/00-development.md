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
| Chrome (optional) | Any | Only for the web demo (§9) |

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

## 9. Web demo
A browser build lets anyone try Pausentry from a link, with made-up messages only. It is a
demo, not a second product: the real app is Android.

**What's different on the web** (all keyed on `PausentryApp.webDemo`, which is `kIsWeb`;
Android builds never take these paths):
- A banner says it's a demo with made-up messages, and that the real app runs on Android.
- On a wide screen (a laptop) the app sits in a phone frame, with the banner and the demo
  panel beside it. On a phone the app fills the screen and both sit on the home screen.
- A **demo panel** replaces "Check new message alerts". Each button pretends a made-up
  message arrived, like `tool/send_test_message.sh` does over USB. The message goes through
  the same steps as `MessageCheckService.kt`: too short → nothing; hidden content →
  "couldn't read it" reminder; otherwise the real engine via `lib/background_check.dart`.
  A pretend notification then shows the same wording and buttons as the Android one, and
  "See why" or "I already replied or paid" opens the usual STOP / CHECK / PROTECT screen.
- The messages are in `assets/data/demo/web_demo_messages.json`, copied from
  `send_test_message.sh` and `examples.json`. Add new ones there, made-up only (invented web
  addresses, no real names or numbers). Links show as `[link]`.
- Notification access, full-screen warnings, screenshot OCR, speech and share intake are
  Kotlin, so `lib/web_demo/web_stubs.dart` reports them as unavailable. Screens fall back to
  typing, the same as on a phone without the feature.
- The engine, rules and YAML/JSON data load from the bundled assets as they do on Android.
  Chat isn't connected to any screen yet, so nothing calls Ollama on the web.

**Run it locally**
```bash
flutter run -d chrome            # hot reload while you work
flutter build web --release      # the files Vercel serves, in build/web
```
`build/web` is plain static files; any static server works for a quick look.

**Deploy (Vercel).** Vercel can't build Flutter, so `.github/workflows/web-demo.yml` builds
on GitHub Actions and uploads `build/web` with the Vercel CLI:
- every pull request: `analyze`, `test` and a web build (no deploy);
- every push to `main`: the same, then a production deploy.

One-time setup (the repo owner does this; it needs their Vercel login):
1. `npm i -g vercel`, then `vercel login`.
2. In the repo folder, `vercel link` and create a new project (for example `pausentry`).
   This writes `.vercel/project.json` (git-ignored) with `orgId` and `projectId`.
3. Create a token at <https://vercel.com/account/tokens>.
4. In GitHub: **Settings → Secrets and variables → Actions → New repository secret**, add
   `VERCEL_TOKEN` (step 3), `VERCEL_ORG_ID` (`orgId`) and `VERCEL_PROJECT_ID` (`projectId`).
5. Run the **Web demo** workflow (Actions tab → Run workflow) or push to `main`. The URL is
   in the Vercel dashboard, usually `https://<project>.vercel.app`.

Until the secrets exist, the deploy step is skipped and the workflow still passes.

Manual deploy, without Actions: `flutter build web --release`, then
`vercel deploy build/web --prod`.
