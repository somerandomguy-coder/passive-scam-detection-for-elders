# UX experiment: "The Pause" (full-screen takeover)

Branch `ux/takeover`. **Prototype.** Every warning screen says "PROTOTYPE · checked
on this phone" (real engine) or "SIMULATED CHECK · demo rules" (fallback).

## The concept in 3 lines
1. When a STOP-level message arrives, the whole screen becomes the warning: a huge
   **STOP**, one short reason, and nothing else to read.
2. A short breath comes first: a white ring fills for 5 seconds ("Take a slow
   breath. There is no rush."). This slows down the scammer's "act now". It is not a game.
3. Then there are exactly three huge choices: **I won't reply** · **Ask someone I trust** ·
   **I already replied or paid**. The last one leads straight to red PROTECT steps.

CHECK-level messages never take over. They get a quieter notification and, when
opened, a calm amber half-sheet.

## The user's flow (taps)

| Situation | What happens | Taps |
|---|---|---|
| Phone locked or screen off, STOP | Screen wakes and the takeover shows over the lock screen. It buzzes until opened. Breath, then **I won't reply**, which returns to the lock screen. | **1** |
| Phone in use, STOP | A large heads-up stays on screen and keeps buzzing. It shows the same three choices as buttons. **I won't reply** on the heads-up clears it. | **1** |
| Phone in use, wants to read it first | Tap the heads-up, then the takeover opens. Breath, then a choice. "I won't reply" goes back to the app they were in. | **2** |
| Already replied or paid | Tap **I already replied or paid** on the heads-up (1), or on the takeover (2). Numbered PROTECT steps show at once, with no pause. **Done** closes. | **2–3** |
| Ask someone | Tap **Ask someone I trust** (1), then Android's share sheet. They pick a person (+1) and press send in that app (+1). | **~3** |
| CHECK | A quiet notification. Tap it (1) and the amber half-sheet opens. **OK. I'll check first** (2) goes back to where they were. | **2** |

Read aloud: a **Read aloud** button sits at the top of every warning screen. It works
during the breath too.
`// DECISION:` we offer it but don't start it on its own. Speech that starts by itself
on top of the alert sound could startle the user, and it could be heard by someone the
user is sitting with.

Back button: it does nothing during the 5-second breath. After that it leaves the
warning without a choice, and a quiet "STOP warning: choose what to do" reminder stays
in the notification shade until a choice is made.

## What's real vs simulated
- **Real:** the deterministic engine runs in the background on every message from the
  apps the user chose (no LLM, no network). The band, reason, next step and PROTECT
  steps are the engine's own sentences. The notification behaviour, the full-screen
  intent, the lock-screen display, TextToSpeech and the share sheet are all real
  Android.
- **Fallback (labelled SIMULATED):** if the engine isn't ready in time, the demo
  phrase rules in `assets/data/demo/message_check_rules.json` decide.
- **Not built:** the call side ("Pause Script" during a call, docs/01 §4.3). This
  experiment covers messages only.

## Safety rules kept
- No "safe" and no green. STOP is the band orange `#B34700` and PROTECT is the band red
  `#B00020`, both from `band_style.dart`. White text on them is about 5.5:1 and 7.3:1
  (WCAG AA).
- The message text is never shown, spoken or shared. Screens get only engine or
  data-file sentences. Android passes engine sentences only when the secret token
  matches (`MainActivity.payloadOf`), as before.
- "Ask someone I trust" shares one fixed sentence: *"Pausentry warned me about a
  message that may be a scam. Can you help me check it?"*. `TakeoverTools.kt` ignores
  anything the app sends and always uses its own copy, so message text, links and
  numbers can't leak this way. The user picks the person, and nothing is sent unless
  they choose to.
- Phone numbers and URLs: none come from the message. PROTECT steps are engine
  actions, so any number in them comes from the directory.
- No LLM, no SYSTEM_ALERT_WINDOW, no accessibility service, no call audio, no new
  package dependency.

## Android APIs and permissions
No new permissions. The app already had `POST_NOTIFICATIONS` and `USE_FULL_SCREEN_INTENT`.
- `Notification.Builder.setFullScreenIntent(pi, true)` for STOP (only if
  `NotificationManager.canUseFullScreenIntent()` on Android 14+).
- STOP channel `scam_takeover_v3`: IMPORTANCE_HIGH, three long buzzes, lights,
  public on the lock screen. Older alert channels are deleted.
- `Notification.FLAG_INSISTENT` on STOP: the sound and vibration repeat until the
  user opens the warning, pulls down the shade or chooses. Toggle:
  `MessageCheckNotifications.INSISTENT`.
- `setOngoing(true)` and no auto-cancel on STOP. The three choices are notification
  actions. "I won't reply" is a broadcast (`StatusActionReceiver.DISMISS_WARNING`) that
  only clears the warning and opens no UI. The other two open the app (an activity
  PendingIntent, which is not a trampoline).
- When the takeover opens, the loud notification is cancelled, which stops the
  repeating alert. A silent ongoing reminder takes its place (channel
  `scam_warning_open`, CATEGORY_REMINDER). Any choice clears it (`alertResolved`).
- `Activity.setShowWhenLocked/setTurnScreenOn` while the warning is up. They are undone
  on close and in `onStop`, so Pausentry is never left usable over the keyguard.
  "I won't reply" also calls `moveTaskToBack(true)` when the warning interrupted the
  user, to return them to their app, home screen or lock screen.
- `android.speech.tts.TextToSpeech`: en-AU, 0.85 speed, on the phone. It stops when the
  user leaves.
- `Intent.ACTION_SEND` + `Intent.createChooser` for "Ask someone I trust".

## What Android allows when the phone is in use
In short: **a third-party app cannot take over the screen while someone is using the
phone** unless it has SYSTEM_ALERT_WINDOW or similar powers, and those are banned here.
The strongest legitimate option is a persistent, insistent heads-up with the three
choices on it.

- Full-screen intents launch the activity only when the device is locked or the screen
  is off. *"If the user's device is unlocked, the notification appears in an expanded
  form that includes options for handling or dismissing the notification."* See
  [Show an urgent message](https://developer.android.com/develop/ui/views/notifications/build-notification#urgent-message).
- Background activity launches (Android 10+) are allowed only in listed cases: a
  visible window, the IME, *"a PendingIntent that was sent by the system (for example,
  from a notification tap)"*, SYSTEM_ALERT_WINDOW, START_ACTIVITIES_FROM_BACKGROUND
  (privileged), being bound by a service granted that right, launcher launches, and
  core OS parts. See [Restrictions on starting activities from the background](https://developer.android.com/guide/components/activities/background-starts).
  - A NotificationListenerService is **not** an exemption. Older versions of that page
    listed the system-bound services that may start UI (accessibility, autofill,
    call redirection, HCE, InCallService, tile, voice interaction, VR), and the
    notification listener was never one of them. So `startActivity()` from
    `MessageCheckService` would be blocked silently ("Background activity launch
    blocked!" in logcat).
  - Android 14 (target 34+) and Android 15 (target 35+) also require an explicit
    opt-in before a PendingIntent's sender or creator privileges can be used for a
    background launch
    ([Android 14 changes](https://developer.android.com/about/versions/14/behavior-changes-14)).
    That doesn't help here: our own process has no visible window.
- Android 14+: `USE_FULL_SCREEN_INTENT` is granted by default only to calling and
  alarm apps on Google Play. Other apps need the user to allow it in Settings
  (`ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT`, already linked from the Message checks
  screen). Without it, STOP falls back to the heads-up. See [Secure full-screen intent notifications](https://developer.android.com/about/versions/14/behavior-changes-14).
- Android 14+: `setOngoing(true)` notifications can be dismissed by the user, but
  *not* while the phone is locked, and not with "Clear all". See [Android 14 changes for all apps](https://developer.android.com/about/versions/14/behavior-changes-all).
  CallStyle stays non-dismissable, but this isn't a call, so using it would mislead.
- Heads-up persistence: in AOSP SystemUI, a heads-up that carries a full-screen intent
  is "sticky", so it doesn't slide away after a few seconds. **This comes from AOSP
  behaviour and still needs checking on Samsung One UI** (see below).
- CATEGORY_ALARM was kept from the previous build. It affects Do Not Disturb ranking.
  We don't call `setBypassDnd` (the user controls that in channel settings).

## Spec conflicts and tensions
- **"Calm" vs. "loud and insistent".** The repeating buzz and the full takeover are
  deliberately strong. They fit only because STOP is reserved for invariant or strong
  signals. A false STOP will be loud. Mitigations: CHECK never takes over, the alert
  stops as soon as the warning opens, and there is one switch (`INSISTENT`).
- **Friction vs. help when already scammed.** The breath applies only to the STOP
  takeover. PROTECT has no delay. "I already replied or paid" on the notification
  skips the breath completely, because a person who already paid must act quickly.
- **Fewer buttons.** The old "Paste for a full check" notification action and screen
  button are gone from STOP (Android allows three actions, and we used them for the
  three choices). Paste is still on CHECK notifications and the home screen.
- **"One concrete thing to do" (AGENTS.md).** The engine's next step is shown as "Next
  step: …" under the three choices, so the choices fit on the first screen.
- **Back during the breath is blocked (5 s).** This is a small loss of control, kept as
  the point of the pause. `// DECISION:` comment in `pause_screens.dart`.

## How to try it on the phone
Debug build only. Notifications posted by `com.android.shell` count as a test
messaging app.

1. `flutter run` (or install the debug APK). In Pausentry, go to **Check new message
   alerts**, turn checks on, grant Notification access, and allow full-screen
   warnings if asked (Android 14+).
2. **Locked (full takeover):** lock the phone, wait for the screen to go off, then:
   ```
   adb shell cmd notification post -S bigtext -t 'Bank' t1 'CommBank: your account is locked due to unusual activity. Verify now at commbank-secure-login.help'
   ```
   You should see:
   - The screen wakes, the STOP takeover shows over the lock screen and the alert
     stops buzzing.
   - Ring, 5 s, then the three choices.
   - **I won't reply** brings back the lock screen.
3. **In use:** unlock and open another app, then post again with a new tag (`t2`).
   You should see:
   - A heads-up with the three buttons that keeps buzzing until touched.
   - Tapping it opens the takeover. **I won't reply** returns to that app.
4. **Ask:** choose **Ask someone I trust**. The share sheet should show only the fixed
   sentence.
5. **Already acted:** choose **I already replied or paid**. You should see red
   numbered steps.
6. **CHECK:** post a milder message, such as `'Hi, it is Sam. Can you transfer 200 for
   the bill today?'`. Expect a quiet notification and, when tapped, the amber half-sheet.
7. **Reminder:** open a STOP warning and press Home without choosing. A silent "STOP
   warning: choose what to do" stays in the shade, and tapping it reopens the warning.

## Still to verify on the phone (Samsung A26, One UI)
- Does the heads-up stay pinned (sticky) while in use, or does One UI shrink it to a
  pill or brief pop-up? One UI may show heads-ups as "brief" by default (Settings →
  Notifications → Notification pop-up style). Note what you see.
- Does FLAG_INSISTENT repeat on One UI, and does it stop when the takeover opens?
- `moveTaskToBack` after "I won't reply": does it return to the previous app or the
  lock screen as expected, in both the cold-start and warm cases?
- TextToSpeech: is an en-AU voice installed? It falls back to English.
- Is the reminder notification readable on the lock screen without showing message
  text? It should show only the app name.

## Open risks
- Insistent alerts on false positives could annoy users or lead them to turn checks
  off. We need real-message false-STOP rates before shipping.
- Play policy: `USE_FULL_SCREEN_INTENT` for a non-call, non-alarm app needs the user's
  grant on Android 14+ and may need a Play declaration.
- The "interrupted" tracking is in memory. If Android kills the process while the
  warning is open, the reminder still works, but "back to where I was" may fall back
  to Pausentry's home screen.
- In widget tests the three choices don't all fit on one screen (the test font is about
  twice as wide). On a real phone, check that all three fit above the fold at default
  text size. At 200% text the screen scrolls, which was tested with no overflow.
