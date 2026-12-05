# Codex task prompts

First-time setup and everyday prompts (sync, PRs, failing tests, reviews) are in [`../00-getting-started.md`](../00-getting-started.md).

How to use these:
1. Pull `main`, then create your branch (`a/...`, `b/...`, `c/...`).
2. Open Codex in the repo root. It reads `AGENTS.md` automatically.
3. Paste **one task block at a time** from your builder file (each task is about one PR), not the whole file.
4. Review the diff yourself and run `flutter analyze && flutter test` (and `flutter run` on the phone for UI). Then open a PR.

| File | Builder |
|---|---|
| [`builder-a-engine.md`](builder-a-engine.md) | A: detection engine |
| [`builder-b-facts-chat.md`](builder-b-facts-chat.md) | B: facts + chat |
| [`builder-c-app.md`](builder-c-app.md) | C: app & elder UX |

M0 (skeleton, contracts, stub engine, schema) is already done. Every builder can start at their Task 1 right away.

Each prompt starts with the same preamble so Codex has the context even in a fresh session:

> You are working in the Pausentry repo (Flutter, Android first). Read `AGENTS.md` and follow its non-negotiable rules. Read `docs/02-engine-deep-dive.md` and `docs/03-mobile-implementation.md`. Shared contracts are `lib/engine/models.dart` and `schema/verdict.schema.json`: don't change them unless the task says so. Keep `lib/engine/**` pure Dart (no `package:flutter`). Finish only when `flutter analyze` is clean and `flutter test` passes.
