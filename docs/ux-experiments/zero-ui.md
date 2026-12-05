# UX experiment: "Set and forget" (zero UI)

Branch `ux/zero-ui`. A prototype, not the shipped app.

## The concept in 3 lines
1. Turn it on once: one big button, then three big step cards that tick off as Android grants each permission.
2. After that the person never needs to open the app. The warning notification *is* the app: Why?, I replied or paid, Read aloud and OK all work inside the notification.
3. A calm evening note says how many messages were checked. Home is just "Pausentry is checking your messages", one Pause/Resume button and today's numbers.

## The person's flow (taps)
| Moment | What they do | Taps |
|---|---|---|
| Set-up (once) | **Turn on Pausentry** → step 1 **Allow warnings** → Android's **Allow** → step 2 **Open Settings** → turn Pausentry on + **Allow** in Android → **Back** → step 3 **Allow big warnings** (toggle, Back) *or* **Skip** → **Done** | about 8 (Skip) to 10 |
| A normal day | Nothing. Optional evening note: read it, or swipe it away | **0** |
| A scam arrives | Heads-up warning pops up (STOP can fill the screen) with what to do | **0** to understand |
| Wants the reasons | **Why?**: same notification now lists every reason | 1 |
| Wants it read out | **Why?** then **Read aloud** | 2 |
| Already replied or paid | **I replied or paid**: same notification turns red with the recovery steps; **Read aloud** available | 1 (2 to hear it) |
| Done with it | **OK** (or swipe) | 1 |
| Pause for a while | **Pause** on the ongoing "Pausentry is checking your messages" notification (or in the app) | 1 |
| Stop the evening note | **Stop these summaries** on the note itself (or the switch on Home) | 1 |

Each warning button re-posts the **same** notification (same id) with new words. It doesn't buzz again (`setOnlyAlertOnce`).

### Button sequence (Android shows at most 3)
| Face | Shows | Buttons |
|---|---|---|
| WARN (first post) | STOP/CHECK title, first reason, "What to do" | **Why?** · **I replied or paid** · **OK** |
| WHY | Engine headline, every reason (bullets), what to do | **Read aloud** · **I replied or paid** · **OK** |
| ACTED (red) | "Act now…" headline, numbered recovery steps | **Read aloud** · **OK** |

Why this order: "I replied or paid" matters most if it's true, so it's on both of the first two faces. Read aloud sits with the full reasons so it reads the whole explanation, not just a title. Tapping the body of any face still opens the full verdict in the app. (The old "Paste for a full check" button is gone from the warning. Paste is under **More**.)

## What's real and what's simulated
- **Real:** every readable message from the chosen apps is checked by the real deterministic engine in a headless Dart engine. If that's unavailable, the demo phrase rules are used. No LLM, no network. Warnings show engine/template sentences only.
- **Real:** in-notification faces, TextToSpeech read-aloud, today's counts, evening summary (AlarmManager), Pause/Resume and Turn off from notifications, step ticks read from Android's real permission state.
- **Simulated / trial:** results are labelled "trial check" in notifications and "Trial version" on Home. More → "Show the evening summary now" posts tonight's note on demand for testing.
- **Kept from before:** the "couldn't read this message" reminder, full-screen STOP warnings over the lock screen, share/select-text "Check with Pausentry", paste check, call check, demo.

## What's stored, and why that's within AGENTS rule 4
`MessageCheckPrefs` (private SharedPreferences) now also stores **today's date and four whole numbers**: messages checked, STOP warnings, CHECK warnings and hidden (unreadable) messages. It also stores the evening-summary on/off switch. They are reset at the start of each new day. No message text, sender, link, app name, rule id or time of any single message is stored, so a count can't be traced back to a message. This is the same kind of data as "checks are on" or "paused".

De-duplication (so an app re-posting a notification isn't counted twice) uses hashes held **in memory only**. Alert sentences ride inside our own PendingIntents (in memory in the system, like before), never on disk. Rule 4's "no raw message, transcript or PII on disk/logs/analytics" holds: counts aren't raw messages or PII, and nothing is sent anywhere.

## Android APIs and permissions
- `NotificationListenerService` (existing, user-granted Notification access). No accessibility service, no `SYSTEM_ALERT_WINDOW`.
- `Notification.Builder` + `BigTextStyle`, `setOnlyAlertOnce`, re-`notify()` with the same id for in-place updates. Buttons go to a **non-exported** `AlertActionReceiver`.
- `android.speech.tts.TextToSpeech` from the receiver with `goAsync()` (≤ 9 s), en-AU voice if installed, otherwise English, rate 0.9. Manifest `<queries>` for `TTS_SERVICE` (Android 11+ package visibility).
- `AlarmManager.setInexactRepeating(RTC_WAKEUP, ~18:00, INTERVAL_DAY)`: no exact-alarm permission, no WorkManager dependency (one gentle daily note doesn't need guaranteed timing). A note delivered outside 5–10 pm is skipped so it never shows stale or after-midnight counts.
- New permission `RECEIVE_BOOT_COMPLETED` (normal, install-time) so the alarm is restored after a restart; also `MY_PACKAGE_REPLACED` after updates.
- Existing: `POST_NOTIFICATIONS` (step 1), `USE_FULL_SCREEN_INTENT` (optional step 3).
- No new Dart or Gradle dependencies.

## Spec conflicts and decisions
- **"OK" vs "Read aloud" on the first face (3-button limit).** The brief lists four actions. The first face has Why? / I replied / OK. Read aloud is one tap further (on WHY and ACTED faces). The phone's own Read aloud is the trade-off.
- **"Nothing else needed."** Taken from the brief, but on its own it could sound like an all-clear. It's always followed by "…unless you replied or paid. If you did, call your bank using the number on your card." This has no number, so rule 3 holds. Quiet days say "No strong scam signs. Still check before you pay anyone." Never "safe" (tested over every count combination).
- **Counting "warnings".** Home's "1 warning" counts STOP and CHECK together. The evening note splits them ("looked like a scam" / "worth checking first"). CHECK is not a scam verdict.
- **Status notification wording** changed from "Message checks are on" to "Pausentry is checking your messages" with today's line, so the ongoing notification doubles as Home.
- **Home turned into a router**: off → welcome; on but a required permission missing → the steps again (with ticks); set up → status page. If access is revoked later, the person lands back on the right step.
- The wording lives in `assets/data/templates/daily_summary.en-AU.json`, read by both Dart and Kotlin, so the in-app line and the notification can't drift apart.

## How to try it on the phone
Don't install while other experiments use the phone. When it's your turn:
```bash
flutter build apk --debug && adb install -r build/app/outputs/flutter-apk/app-debug.apk
# Open Pausentry → Turn on Pausentry → follow the 3 steps → Done.
# Debug builds accept notifications posted by the shell as a "Test" messaging app:
adb shell cmd notification post -S bigtext -t 'Bank' z1 'Linkt: Your toll account has an unpaid balance. Pay within 24 hours to avoid a late fee: https://linkt-au-pay.help/pay'
#  → STOP warning pops up. Try Why? → Read aloud → I replied or paid → OK. The app should not open.
adb shell cmd notification post -S bigtext -t 'Sam' z2 'Hi Nan, lunch at 12 on Sunday?'
#  → no warning; Home and the ongoing notification say "Today: 2 messages checked · 1 warning".
# Evening note now: Pausentry → More → "Show the evening summary now".
# Real alarm: check it's scheduled with
adb shell dumpsys alarm | grep -A3 au.pausentry
```
Also check: Pause on the ongoing notification stops warnings; a restart keeps the alarm (`dumpsys alarm` after reboot); with TalkBack on, step cards read "Step 2, Do this now".

## Open risks
- **Read aloud lifetime:** a receiver gets about 10 s. Long recovery steps may be cut off if Android kills the process after `goAsync` ends. If that happens on the phone, move speech to a short foreground service (`FOREGROUND_SERVICE_MEDIA_PLAYBACK`).
- **No offline voice installed** → TTS may fail or need network on some phones. It then fails silently (nothing is sent by us).
- **OEM action handling:** some skins collapse notification actions until expanded, or hide the 3rd button on the lock screen. Check on the Samsung test phone.
- **Inexact alarm drift:** Doze can delay the note. If it lands after 10 pm it's skipped for that day (by design).
- **Counts:** apps that re-post a whole conversation with each new message count once per new text. Apps that change their "3 new messages" placeholder count each change as a hidden message. Counts are information, not a score. There are no streaks or badges.
- **Midnight:** the ongoing notification keeps yesterday's line until the next message is checked or the state changes.
- **Zero UI means less teaching:** people who never open the app never see the teach-back tips. The evening note is the only regular touchpoint.
