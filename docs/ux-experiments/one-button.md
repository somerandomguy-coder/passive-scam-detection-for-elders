# UX experiment: one button ("Shazam for scams")

Branch `ux/one-button`. PROTOTYPE.

## The concept in 3 lines
1. You're looking at a message you're not sure about. You don't copy, share or switch apps.
2. You tap one button ("Check my screen" in your notifications, or the "Is this a scam?" tile). Android asks "Start?". You tap Start.
3. Pausentry looks at your screen once, reads the words on the phone, runs the real engine, and shows the verdict full screen. Nothing runs in the background.

## The user's flow (count the taps)

**Once, to set up (in the app): 1 to 3 taps**
1. Open Pausentry. Home is one giant round button, "Is this a scam?", with a gentle pulse. Tap it.
2. A short "how to" screen shows 4 numbered steps. Tap **Set it up for me** (tap 1).
   - Android 13+ asks to allow notifications: **Allow** (tap 2, first time only).
   - Android 13+ then shows its own "Add tile?" prompt: **Add tile** (tap 3, optional).
3. **Got it, take me back** leaves Pausentry.

**Every check, from inside the messaging app: 1 swipe + 2 taps**
1. Swipe down from the top of the screen.
2. Tap **Check my screen** (the whole notification works too) (tap 1). Or, with the tile: swipe down a second time and tap **Is this a scam?**.
3. Android asks "Start recording or casting with Pausentry?". Tap **Start** (tap 2).
4. About one second later Pausentry opens with "Checking…" and then the verdict: band colour, headline, up to 3 reasons, one next step.
5. Optional: **Read it to me**, **I already replied or paid** (switches to the PROTECT steps), or **Done** (goes back to the message).

**Fallback:** "Paste a message instead" sits under the big button. Everything else (screenshot, phone call, message alerts, example) is in the small **More** menu.

### Why the in-app button doesn't check the screen itself
Inside Pausentry, the only thing on screen is Pausentry. Android gives no reliable way to see "the app you were just in" (it may be the home screen), and a countdown ("go to your message, we'll look in 10 seconds") puts time pressure on the user, which is exactly what scammers do. So the giant button **teaches the one-tap path and sets it up in one tap**: a quiet notification button (easy to find: it's where people already look) plus Android's own "Add tile?" prompt (no Quick Settings editing needed). After setup, the big button stays as the familiar "how does this work again?" entry point. "Check my last screenshot" was not chosen: taking a screenshot (power + volume) is itself hard for many older users, and the old screenshot picker is still in More.

## What's real and what's simulated
| Part | Status |
|---|---|
| Quick Settings tile, notification button, Android consent prompt | Real |
| One-frame capture (MediaProjection → VirtualDisplay → ImageReader), stopped at once | Real |
| On-device OCR (ML Kit bundled Latin model, already a dependency) | Real |
| Verdict | Real deterministic engine (`PausentryEngine.check`), no LLM, no network |
| Read aloud | Real (Android TextToSpeech, en-AU, engine sentences only) |
| Labels | Verdict card says "PROTOTYPE · read from your screen"; Home says PROTOTYPE |

No new dependencies (Flutter or Gradle).

## How it works (Android)
- `ScreenCheckTile.kt`: `TileService`. On tap: `startActivityAndCollapse` (PendingIntent version on Android 14+) so the shade closes first; `unlockAndRun` if locked.
- `ScreenCheckHelper.kt`: opt-in ongoing notification, `IMPORTANCE_LOW`, silent, with a "Check my screen" action. Both the action and the body start a check.
- `ScreenCheckActivity.kt`: transparent, draws nothing, so the message stays on screen. Calls `createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())` on Android 14+ (whole screen, skips the "pick an app" step). If the user says no, it just closes.
- `ScreenCaptureService.kt`: foreground service, type `mediaProjection` (required on Android 14+). Registers the projection callback, creates one VirtualDisplay into an ImageReader, waits 700 ms so Android's prompt has faded, takes the newest frame, then stops the display, the projection and the service. Status bar and navigation bar are cropped off.
- `ScreenReader.kt`: ML Kit reads the bitmap, which is then recycled. The words stay in memory until Dart takes them once. If nobody takes them within 60 s they are dropped.
- The transparent activity opens `MainActivity` with `open=screen` (no text in the intent), so there's no background-activity-launch problem. Dart asks `takeScreenText` once on `au.pausentry/screen_check`.
- `ScreenCheckBridge.kt`: setup state, notification button on/off, `StatusBarManager.requestAddTileService` (Android 13+), `leaveApp` (`moveTaskToBack`), and TTS.

**Permissions added:** `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PROJECTION`. Already present: `POST_NOTIFICATIONS`. The manifest also adds a `<queries>` entry for `TTS_SERVICE`. **Not used:** accessibility services, `SYSTEM_ALERT_WINDOW`, storage or media permissions, network.

**Dart:** `lib/ui/screen_check/` (`screen_check_api.dart`, `pulse_circle.dart`, `one_button_home.dart`, `how_to_check_screen.dart`, `screen_verdict_screen.dart`), `lib/main.dart` (Home + `isScreen` payload), and `OpenPayload.isScreen`. Tests: `test/ui/one_button_test.dart`.

## Privacy and safety rules
- Each check is a user action, and Android's own consent prompt appears **every** time (Android 14 made consent tokens single-use anyway).
- One frame only. The bitmap is never written to disk and is recycled after OCR. The words are never logged, saved, sent, put in an intent, or shown back. The only feedback is "We read about N words".
- The verdict shows only engine and template sentences. Tests check that no URL, phone number, 4+ digit run or the word "safe" from the screen appears, including in the read-aloud text.
- Channel is `unknown`, because the screen can be any app. The rules that apply to SMS and chat also apply to `unknown`.
- With no words (for example, banking apps with FLAG_SECURE show black) or a failed capture, the user gets a calm message, a "paste instead" option, and "If it asks for money, a code or your login, don't act until you've checked it." That message never says "no strong signs".

## Spec conflicts (proposed spec change)
- **docs/01 §8 "Explicitly out: screenshot ... modalities (beyond optional OCR)".** This experiment adds *live screen capture*. Proposed wording: *"On-demand screen check: allowed only as an explicit user action each time (tile or notification tap, then Android's consent prompt), one frame, OCR on device, held in RAM only, no background capture."* There is a `// DECISION:` comment at the capture code (`ScreenCaptureService.kt`).
- **docs/01 §7 (notice at capture, APP 5):** the how-to screen and the verdict say "It stays on this phone and is not saved". The short-lived foreground notification says the same.
- Read aloud is now on this verdict screen (AGENTS.md UI rule). The other screens still don't have it.

## How to try it on the phone
1. `flutter build apk --debug`, then install (`flutter install` or `adb install -r build/app/outputs/flutter-apk/app-debug.apk`) **when the shared phone is free**.
2. Open Pausentry → tap the big button → **Set it up for me** → Allow notifications → Add tile.
3. Send yourself a test scam SMS, for example: "Linkt: Your toll account has an unpaid balance. Pay within 24 hours to avoid a late fee: https://linkt-au-pay.help/pay". Open it in Messages.
4. Swipe down → **Check my screen** → **Start**. Expect STOP within about 2 s.
5. Repeat from the tile. Repeat with a normal message (expect grey or amber, never "safe"). Try a banking app (expect "We could not find any words").
6. Things to check: the shade fully collapses before capture; Android's prompt does **not** show up in the OCR (if the verdict looks odd, raise `SETTLE_MS`); the status-bar "sharing" chip is cropped; "Done" returns to Messages; deny at the prompt returns to Messages with nothing else.

## Open risks
- **Not tested on a device yet.** Timing (700 ms settle), OEM consent dialogs (Samsung One UI and others), and Android 15/16 screen-share protections all need checking on the phone.
- **The consent prompt's wording** ("recording or casting", "Pausentry will have access to all information visible on your screen") is scary and we can't change it. Older users may hesitate or be taught "never tap Start". That is good advice against remote-access scams, and here it conflicts with our own flow. This is the biggest UX and safety tension in the concept: we may be training a habit that scammers also exploit.
- **OCR reads the whole screen**: contact name, app chrome ("Type a message", "Report spam"), older messages in the thread. That can dilute the signal or add false CHECKs. We may need to crop to the most recent bubble, or weight the lower half of the screen.
- **The notification can be swiped away** (Android 14+ allows that for non-FGS ongoing notifications), and it isn't re-posted after a reboot. Home's how-to screen shows its state and offers to put it back.
- **A tile is still hard to discover** on Android 12 and below, where there's no add-tile prompt.
- **Google Play policy**: MediaProjection plus a foreground-service type declaration needs a justification video for a store release.
- iOS has no equivalent (no tile, no on-demand screen capture by third parties). The concept is Android-only. iOS would fall back to Share or paste.
