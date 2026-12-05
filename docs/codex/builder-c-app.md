# Builder C: App & Elder UX (Codex prompts), assigned to **karlie** (macOS)

You own: `lib/main.dart`, `lib/ui/**`, `android/` + `ios/` config, `pubspec.yaml` dependency coordination, and the demo.
You don't own: `lib/engine/**` or `lib/chat/**` (call their public APIs only). If you need an API change, ask A/B.

The engine is a stub that already returns a verdict, so you can build every screen now. Paste the preamble from `docs/codex/README.md` first, then one task.

Design rules for every screen (from AGENTS.md):
- Base text ≥ 20sp; honour system text scaling; tap targets ≥ 56dp; WCAG AA contrast or better.
- One main action per screen. Short words. No jargon. No blame. No timers or countdowns.
- Never green, never the word "safe". Band colours: grey (noStrongSigns), amber (check), orange (stop), red (protect), each with an icon + word (not colour alone).
- Every verdict and chat message has a 🔊 read-aloud button.

---

## Task C1: Theme, navigation, home
```
Create lib/ui/theme.dart (large type, high contrast, band colours + icons as above) and
lib/ui/home_screen.dart with two giant buttons: "Check a message" and "Check a phone call",
plus a small "Ask my person" settings entry (nominate a trusted contact: name + phone,
stored locally with shared_preferences; verify the package on pub.dev).
Replace the M0 skeleton in lib/main.dart with this navigation. Create one PausentryEngine
instance at app start and pass it down (simple constructor injection or an InheritedWidget;
no heavy state-management package needed).
Add a widget test: home shows both buttons and they are ≥56dp tall.
```

## Task C2: Text check + Android share target
```
1. lib/ui/text_check_screen.dart: big paste box ("Paste the message here"), a Paste button that
   reads the clipboard, optional "Who sent it?" field, and a big "Check it" button → calls
   engine.check(CheckInput(modality: text, channel: sms, text: ..., )) → VerdictCard screen.
   Show a one-line privacy notice: "We check this on your phone. We don't keep your message."
2. Android share-sheet target: when the user shares text from Messages into Pausentry, open
   text_check_screen pre-filled and auto-run the check. Use a maintained package
   (e.g. receive_sharing_intent; verify on pub.dev) and the needed intent-filter
   (ACTION_SEND, text/plain) in android/app/src/main/AndroidManifest.xml.
3. Never log or persist the message text.
```

## Task C3: Verdict card
```
lib/ui/verdict_card.dart taking a Verdict:
- Top: band icon + headline (from verdict.headline), coloured band strip.
- Up to 3 reasons as large bullet sentences.
- Primary action button (verdict.actions[0]): if it has official_channel.phone → tel: link via
  url_launcher showing "Call {entity} on {phone}"; if app → "Open the {app} yourself".
- Secondary buttons: "Ask my person", "Report it" (opens scamwatch.gov.au report page via
  url_launcher), "I already did it" → re-run engine with userAlreadyActed: true → PROTECT card.
- "Why? Ask me anything" → chat screen.
- Footer: Verdict.limitations in small (but ≥16sp) text.
- 🔊 reads headline + reasons + primary action via flutter_tts (en-AU voice if available, rate 0.45).
Widget tests: STOP verdict shows orange + "STOP"; there's no green anywhere; the primary
action uses only the phone in official_channel.
```

## Task C4: Call check flow
```
lib/ui/call_check_screen.dart implementing docs/01-architecture.md §4.3 A:
1. "When is this call?" → [I'm on the call now] [I just hung up] [Someone said they'll call].
2. "On the call now" → full-screen PAUSE SCRIPT first: very large text
   "Say: 'I need to check this. I'll call you back.' Then hang up." + 🔊 + [I've hung up].
3. Questions: ask Builder A's CallTree for the next question; show the question in huge text
   with three buttons [Yes] [No] [Not sure]; progress shown as "Question 2" (no countdown).
4. "Tell me what happened" hold-to-speak mic using speech_to_text (check for an on-device
   recognition option; show "Your words are turned into text to check them. We don't keep
   them."). The transcript goes into CheckInput.text with modality: call; the call tree then
   confirms the hits instead of re-asking.
5. Optional "What number called you?" field → CheckInput.callerNumber.
6. Result → VerdictCard. Until A4 lands, use a local hard-coded 4-question list behind the
   same interface so the flow is demoable.
Add RECORD_AUDIO permission handling with a plain-English explanation screen.
```

## Task C5: Chat screen
```
lib/ui/chat_screen.dart for a given Verdict using Builder B's ChatModel (GuardedChatModel
around OllamaChatModel, falling back to TemplateChatModel when Ollama is unreachable;
detect this with a quick health check to http://127.0.0.1:11434/api/tags).
- Big suggested-reply chips: [Why is it a scam?] [What should I do?] [Could it be real?]
  [They knew my name] [I already did it]. Typing is optional (big text field).
- Messages in large bubbles; a typing indicator while the guard runs; 🔊 on every reply.
- Phone numbers in replies become tap-to-call only if they match the verdict's official channels.
- Debug builds only: allow cleartext HTTP to 127.0.0.1 via a network security config
  (android/app/src/debug/...), never in release. Document `adb reverse tcp:11434 tcp:11434`.
```

## Task C6: Ask my person (Share Card)
```
lib/ui/share_card.dart: from the verdict card, "Ask my person" → consent screen:
"We'll send {name} this summary, not your message. OK?" [Send] [Not now].
Generate a short text: band word + headline + reasons + "Can you call me before I do anything?"
(no raw message, no PII), and share via share_plus, or an sms: link to the nominated
contact. Provide "Stop sharing" in settings (clears the nominated contact).
```

## Task C7: Demo polish
```
Seed a hidden "Demo" menu (long-press the app title) with the 3 demo inputs: the toll SMS,
the CommBank SMS (docs/02 §1), and the "safe account + AnyDesk" call answers, so the live
demo doesn't depend on typing. Check the app with TalkBack once and fix unlabeled buttons.
```
