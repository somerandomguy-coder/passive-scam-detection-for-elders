# UX experiment: "A friend in a bubble"

Branch `ux/bubble`. **Prototype.** The bubble panel is labelled "Trial · checked on this phone".

## The concept in 3 lines
1. Background message checks work as before (real engine, on the phone, nothing kept).
2. A warning reaches you as a small round Pausentry chat head, like Messenger's. It is Android's own Bubbles feature, not a heads-up banner.
3. Tap it and a calm friend says one headline, one reason and one thing to do. Big reply chips answer "Why?", "Could it be real?" and "I already replied or paid", and a button reads it aloud.

## The user's flow (taps)
One-time setup, on the Message checks screen (checks already on):
- **Allow bubbles** (1 tap) opens Android's bubble setting for Pausentry. Choose "All conversations" (1 to 2 taps), then Back.
- Optional: **Show me a practice bubble** (1 tap). A practice bubble appears. It gives no verdict and has no reply chips.

When a scam-like message arrives:
| Step | Taps |
|---|---|
| Bubble appears at the screen edge, with a preview line (headline + action) | 0 |
| Tap the bubble: the panel opens with the headline, one reason and what to do | **1** |
| "Why?" / "Could it be real?" / "I already replied or paid" (optional) | +1 each |
| "Read aloud" (optional) | +1 |
| "Got it" removes the bubble | **+1** |

So the shortest full path is **2 taps**: open, then "Got it". "Open Pausentry" opens the full warning screen in the app and passes on "already acted" if the user tapped it.

## What's real vs simulated
- **Real:** the background check (`BackgroundChecker.kt`, then `checkForAlert` in Dart, the real deterministic engine), the bubble (`Notification.BubbleMetadata`), the conversation shortcut, the panel, text-to-speech, and the bubble-permission check.
- **From data, deterministic:** every sentence. The opening is engine sentences (`headline`, `reasons[0]`, `action`). Chip answers fill the chat templates in `assets/data/templates/en-AU.yaml` (`why_scam`, `could_be_real`, `already_did_it`) with the engine's reasons, action and "already acted" steps. No LLM, no network.
- **Not bubbled:** demo-rule alerts (used when the engine isn't ready in time). They have no engine sentences, so they keep the old heads-up path.
- **Practice bubble:** fixed teaching text, no band and no verdict.

## Android APIs and permissions
- **No new permissions.** No `SYSTEM_ALERT_WINDOW`, no accessibility service, and no new packages or Gradle dependencies.
- `Notification.BubbleMetadata.Builder(PendingIntent, Icon)` (API 30). The desired height is 640dp. The bubble `PendingIntent` is `FLAG_MUTABLE`, as Android 12+ requires. It's an explicit intent to a non-exported activity. Existing extras win over fill-ins, and the token check still applies.
- `Notification.MessagingStyle` with a `Person` named "Pausentry" (bot, important) and `CATEGORY_MESSAGE`. The notification also uses `setShortcutId` and `setLocusId`.
- A long-lived dynamic shortcut `pausentry_friend` (`ShortcutManager.pushDynamicShortcut`, `setLongLived`, `setPerson`).
- Channel `pausentry_friend` (IMPORTANCE_HIGH, `setAllowBubbles(true)`). CHECK bubbles make no sound: they use the group-alert-summary trick, the same one `NotificationCompat.setSilent` uses.
- `BubbleActivity` is a second `FlutterActivity` running the Dart entrypoint `bubbleMain`. It is declared `resizeableActivity="true"`, `allowEmbedded="true"`, `documentLaunchMode="always"` and `exported="false"`.
  - **Why a separate activity:** `MainActivity` is the launcher, a singleTop share target and the full-screen STOP screen over the lock screen. `documentLaunchMode="always"` would break those. The cost is a cold Flutter engine for each bubble open (about 0.5 to 1 s).
- Read aloud uses `android.speech.tts.TextToSpeech` (en-AU, then en-GB, then the default; rate 0.9). It runs on the phone. A `<queries>` entry for `TTS_SERVICE` was added for Android 11+ package visibility.
- **Checking permission** (`PausentryBubble.allowed`):
  - Android 12+: `areBubblesEnabled()` is on, and `bubblePreference` is ALL, or SELECTED with our conversation channel's `canBubble()` true.
  - Android 11: `areBubblesAllowed()`, or the conversation `canBubble()`.
  - Below 11: no bubbles.
- **One-tap setting:** `Settings.ACTION_APP_NOTIFICATION_BUBBLE_SETTINGS` with `EXTRA_APP_PACKAGE`. If that fails, `ACTION_APP_NOTIFICATION_SETTINGS`.
- **Status:** `getStatus` now returns `bubblesSupported` and `bubblesAllowed`. It refreshes in `onResume`, so the screen updates after the user comes back from Settings.

### How bubble, heads-up and full-screen coexist (`PausentryBubble.shouldBubble`)
| Situation | What the user gets |
|---|---|
| Bubbles allowed, phone unlocked (any band) | Bubble (no heads-up, no full-screen) |
| Bubbles allowed, phone **locked**, CHECK | Bubble notification (shows as a normal notification on the lock screen, bubble after unlock) |
| Bubbles allowed, phone **locked**, STOP/PROTECT, full-screen allowed | **Full-screen STOP** (old path). `// DECISION:` a bubble can't show over the lock screen, so the more visible option wins for STOP. |
| Bubbles not allowed / Android < 11 / demo-rule alert | Old heads-up (STOP) or quiet (CHECK) alert, full-screen when locked |

There is one friend and one bubble: notification id 2500. A newer warning replaces the older one. If the panel is open, it switches to the new warning (`payloadChanged`).

## Rules kept
- **No message text:** the bubble, notification preview, panel and speech use only engine or template sentences. `BubbleActivity` returns nothing unless the secret token matches (`MessageCheckNotifications.hasValidToken`). The Dart side then shows only "Open Pausentry to see this warning."
- **No "safe", no green:** the colours come from `BandStyle`. The practice bubble uses calm blue, not a band colour. Tests cover both.
- **The band only goes up:** "I already replied or paid" raises it to PROTECT with `maxBand`. An unknown band is read as CHECK.
- **Phone numbers and links** appear only inside engine actions, which come from the directory. A test with a real scam text (link + 0400 number) checks that neither reaches the bubble.
- **Works offline and with no LLM.**

## Spec conflicts / tensions
- **Rule 9, "works with LLM off":** this experiment never uses the LLM. Chips are template-only, so there is no free-text chat in the bubble. "Open Pausentry" leads to the full app.
- **SELECTED bubble preference (Android 12+):** with "Selected conversations", our warnings can't bubble until the user picks the Pausentry conversation. Until then they fall back to heads-up. The practice bubble is a conversation notification, so it gives the user a place to tap the bubble icon. The on-screen copy asks for "All conversations" because that's simpler.
- **A bubble is quieter than a heads-up:** for STOP while the phone is in use, a bubble pops up with a preview, but it's less loud than the old heads-up. We chose this because it's the experiment's premise. Watch whether people notice it.
- **The CHECK band now makes no sound** in the bubble path, the same as before (the CHECK channel had no pop-up). STOP still sounds and vibrates.

## How to try it on the phone (debug build)
1. `flutter run` (or install `build/app/outputs/flutter-apk/app-debug.apk`), then turn on Message checks and grant Notification access.
2. Message checks screen, then **Allow bubbles**, then "All conversations". Samsung: Settings → Notifications → Advanced settings → **Floating notifications** → **Bubbles**, then allow Pausentry.
3. Tap **Show me a practice bubble**. Check that the round shield appears. Tap it, check the panel, then "Got it".
4. Send a test scam. `com.android.shell` counts as a messaging app in debug builds:
   ```bash
   adb shell cmd notification post -S bigtext -t "Linkt" scamtest \
     "Your toll account has an unpaid balance. Pay within 24 hours to avoid a late fee: https://linkt-au-pay.help/pay"
   ```
   Expect a STOP bubble. Tap it, then try each chip, Read aloud and Open Pausentry.
5. **Locked STOP:** lock the phone and post again. Expect the full-screen STOP (if full-screen is allowed), not a bubble.
6. **Fallback:** set bubbles to "None" and post again. Expect the old heads-up with "See why" etc.
7. **CHECK band:** post something milder, e.g. `"Hi it's your bank, please confirm your details by replying"`. The bubble should arrive silently.

## Open risks (verify on the phone)
- **Samsung One UI:** "Floating notifications" can be set to *Smart pop-up view* instead of *Bubbles*. Smart pop-up ignores `BubbleMetadata`. We can't detect that mode, and `areBubblesEnabled()` may still be true. The deep link may land on the general notification page rather than the bubble page.
- **Bubbles suppressed:** Android won't bubble when the shortcut was rate-limited, on low-RAM devices, or when the user dismissed the bubble ("Don't bubble conversation"). We then post a normal notification, but no heads-up and no full-screen, so it is easier to miss. A follow-up could detect `Notification.FLAG_BUBBLE` after posting and repost as a heads-up.
- **Cold start:** the panel starts its own Flutter engine, so the first open shows a short spinner. A pre-warmed `FlutterEngineCache` could fix this, but `documentLaunchMode="always"` can create several activities at once.
- **Text-to-speech** needs an installed TTS voice. If there's none, the button resets silently.
- **Older warnings are replaced** by newer ones (one bubble). The old notification-shade actions are not on the bubble notification. The panel buttons replace them.
- **Untested here:** no device or emulator was used in this branch (the phone is shared). All bubble behaviour above still needs checking on the phone.
