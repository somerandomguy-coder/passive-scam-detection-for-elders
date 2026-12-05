# 00: Getting Started (what to tell your AI, step by step)

Every builder follows this page from top to bottom. Each step has a **prompt you paste into your AI assistant** (Codex, Claude Code, Cursor, etc.) opened in the repo folder. You stay in charge: read what it plans to run, review the diff, and test on the phone.

> Rule of thumb: **one task per AI session, one branch per task, one PR per task.**

---

## Step 1: Get the code (you do this, 1 min)
```bash
git clone git@github.com:somerandomguy-coder/passive-scam-detection-for-elders.git
cd passive-scam-detection-for-elders
```
Open your AI tool **in this folder**. Codex reads `AGENTS.md` automatically; for other tools, the prompts below tell it to.

---

## Step 2: Set up your machine (paste to your AI)
```
Help me set up this repo for development. First read AGENTS.md and
docs/03-mobile-implementation.md §6. Then, one step at a time, and tell me before running
anything that installs software or needs sudo:
1. Check whether Flutter is installed (`flutter --version`) and run `flutter doctor`.
   If Flutter is missing, tell me the official install steps for my OS. Don't
   pipe random scripts into the shell.
2. Make sure the Android toolchain works: Android SDK, platform-tools (adb), accepted
   licences (`flutter doctor --android-licenses`). Skip iOS unless I'm on a Mac.
3. Run `flutter pub get`, `flutter analyze`, `flutter test` and show me the results.
   They should pass on a fresh clone.
4. Summarise what's working, what's missing, and the exact commands I still need to run.
```

## Step 3: Connect your Android phone (you + AI)
On the phone (you):
1. Settings → About phone → tap **Build number** 7 times.
2. Settings → Developer options → turn on **USB debugging**.
3. Plug in with USB-C, then tap **Allow** on the "Allow USB debugging?" prompt.

Then paste:
```
My Android phone is plugged in over USB-C with USB debugging on. Run `flutter devices`
and `adb devices`. If the phone isn't listed or shows "unauthorized", walk me through
fixing it (udev rules on Linux, re-accepting the RSA prompt, trying another cable, since some
USB-C cables are charge-only). When it's listed, run `flutter run` on it and tell me when the
Pausentry app is on screen.
```

## Step 4: Local LLM (Builder B and whoever demos; optional for A and C)
```
Set up the local LLM for chat, following docs/03-mobile-implementation.md §6.
1. Check whether Ollama is installed (`ollama --version`). If not, give me the official
   install command for my OS and wait for me to confirm.
2. Start it (`ollama serve`) and pull the model named in docs/04-model-choice.md. If that
   doc doesn't exist yet, suggest 2 small instruct models (1–4B parameters, 4-bit) and ask me which.
3. With the phone plugged in, run `adb reverse tcp:11434 tcp:11434` and verify with
   `curl http://127.0.0.1:11434/api/tags` on the laptop.
4. Tell me how to check that the app's chat screen reaches it.
```
Note: `adb reverse` resets when you unplug the phone. Re-run it after reconnecting.

---

## Step 5: Do a task (repeat for each task)

Your tasks are in `docs/codex/builder-<you>.md` (A = engine, B = facts + chat, C = app).

**5a. Start the task.** Replace `A2` with your task id:
```
Read AGENTS.md, docs/02-engine-deep-dive.md and docs/03-mobile-implementation.md.
Then read Task A2 in docs/codex/builder-a-engine.md.
1. `git checkout main && git pull`, then create branch `a/a2-rules`.
2. Before coding, give me a short plan: files you'll create or change, any new
   dependencies (verify them on pub.dev), and how you'll test.
3. Wait for my OK, then implement. Stay inside the files I own (see the task header).
4. Finish only when `flutter analyze` is clean and `flutter test` passes. Show me both.
```

**5b. Check it's correct (important for engine and chat work):**
```
Review your own change against the Non-negotiable rules in AGENTS.md and the Safety
checklist in docs/03-mobile-implementation.md §8. List each rule and whether this change
could break it. Add tests for any gap.
```

**5c. Try it on the phone (anything touching UI):**
```
Run the app on my phone with `flutter run`. Tell me exactly what to tap to test this
change, and what I should see.
```

**5d. Commit and open a PR:**
```
Commit this work with a clear message, push the branch, and open a PR into main with
`gh pr create`. In the PR description include: what changed, how it was tested, any new
dependencies, and any edits outside my owned files. Don't merge it.
```
If `gh` isn't logged in: run `gh auth login` yourself first, or push the branch and open the PR on github.com.

---

## Step 6: Everyday prompts

**Stay in sync (start of every session):**
```
Pull the latest main and rebase my current branch onto it. If there are conflicts, show
them to me and propose a resolution. Don't silently pick a side in files I don't own.
Then run `flutter pub get && flutter analyze && flutter test`.
```

**Tests are failing:**
```
`flutter test` is failing. Find the root cause and explain it before you change anything.
Don't delete or weaken tests to make them pass. If the failure is in another builder's
file, tell me who owns it instead of editing it.
```

**I need something from another builder's code:**
```
I need <describe> from <file owned by another builder>. Don't edit their file. Write a
short message I can send them describing the exact API change needed, and make my code
work against a temporary stub until they land it.
```

**Contract change (models.dart / verdict.schema.json):** agree with the team first, then:
```
We agreed to change the contract: <describe>. Update lib/engine/models.dart and
schema/verdict.schema.json together, fix every caller, and keep all tests passing.
Put "CONTRACT CHANGE" in the PR title.
```

**Run the detection metrics:**
```
Run `dart run tool/eval.dart` and summarise: the false-low-risk rate, the false-alarm rate,
and the top 5 misses with the rules that fired. Suggest rule or lexicon fixes, but don't
apply them until I agree.
```

**Reviewing a teammate's PR:**
```
Review PR #<n> with `gh pr diff <n>`. Check it against AGENTS.md (non-negotiables) and
docs/03 §8 (safety checklist), look for bugs and missing tests, and check that it only
touches the author's owned files. Give me a short list of comments; don't post them.
```

---

## Team rhythm
- **Kick-off (10 min):** everyone does Steps 1–3 and confirms the skeleton app runs on at least one phone.
- **Every 3–4 hours:** merge PRs to `main`, everyone pulls, and run the app once together on the demo phone.
- **Who merges:** the PR author, after one teammate approves and CI/tests pass.
- **Order:** A1→A2→A3 and B1→B2 unblock the real verdict. C builds against the stub and switches to the real engine after A3 merges.
