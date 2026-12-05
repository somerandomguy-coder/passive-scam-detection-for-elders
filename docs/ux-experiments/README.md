# UX experiments: four ways to interact with Pausentry

The detection engine is the same in every experiment. What changes is **how the person meets
it**: from "do nothing and get warned" to "press one button to check what's on screen".
Each lives on its own branch, built on the same base, with a write-up in
`docs/ux-experiments/<name>.md` on that branch.

The aim for all of them: the technology can be complex, but for the person it must be
dead simple.

| Branch | Idea | Taps when a scam arrives | Strength | Main concern |
|---|---|---|---|---|
| [`ux/zero-ui`](https://github.com/somerandomguy-coder/passive-scam-detection-for-elders/tree/ux/zero-ui) **Set and forget** | The notification is the app. *Why? · I replied or paid · OK* work inside it. An evening summary arrives around 6 pm | 0 to see it | Nothing to learn; helps people who never open the app | A notification is easy to swipe away unread |
| [`ux/takeover`](https://github.com/somerandomguy-coder/passive-scam-detection-for-elders/tree/ux/takeover) **The Pause** | STOP takes over the whole screen: a 5-second breath, then *I won't reply / Ask someone I trust / I already replied or paid* | 1 | Hardest to miss; breaks the "act now" pressure | While the phone is in use it can only be a pop-up that keeps buzzing; loud if wrong |
| [`ux/bubble`](https://github.com/somerandomguy-coder/passive-scam-detection-for-elders/tree/ux/bubble) **A friend in a bubble** | A Messenger-style chat head; tap it for a short chat panel with *Why?* and *Read aloud* | 2 | Friendliest; like someone tapping your shoulder | Some phones quietly turn bubbles into normal notifications |
| [`ux/one-button`](https://github.com/somerandomguy-coder/passive-scam-detection-for-elders/tree/ux/one-button) **Shazam for scams** | Swipe down, tap *Check my screen*, tap Android's *Start*: it reads what's on screen | 2 + swipe | Works with any app, even ones that hide message text | Android's "Start recording or casting…" prompt teaches people to tap Start on a screen-sharing prompt, close to a remote-access scam |

## Rules all four keep
- The engine decides; no LLM decides anything. Never "safe", never green.
- Only engine or template sentences are shown or spoken, never the message text, links or numbers from it.
- No "display over other apps", no accessibility service, no call audio.
- No message content is stored. (zero-ui stores four daily counts only.)

## Tried on a real phone (Samsung Galaxy A26, Android 17)
| Branch | Result |
|---|---|
| takeover | ✅ Locked phone woke to the full-screen STOP; breath ring, then three choices; *I already replied or paid* → PROTECT steps; Back → lock screen. One bug found and fixed: the screen timed out mid-pause (commit `0b747af`) |
| zero-ui | Installed; flow not yet tested |
| bubble | Not yet tested |
| one-button | Not yet tested |

## How to try one
With the phone plugged in and unlocked, from the main repo folder:
```bash
tool/install_ux.sh takeover          # or zero-ui, bubble, one-button, base
tool/send_test_message.sh stop       # or toll, check, normal, hidden
```
Each experiment's write-up lists the steps to test on the phone.

## Choosing one
This is Phase 2 in the [roadmap](../04-roadmap.md). The current recommendation is
**zero-ui as the base**, **takeover for STOP** when the phone is locked or idle, and
**one-button as an extra** (not the main flow) because of the screen-sharing prompt.
Confirm it with 3–5 older users before merging.
