# Contract: chat (B → C)

**From:** nam (B) · **Code:** `lib/chat/`

```dart
final templates = Templates.fromYaml(await rootBundle.loadString('assets/data/templates/en-AU.yaml'));
final fallback = TemplateChatModel(templates);
final ChatModel chat = llmEnabled
    ? GuardedChatModel(OllamaChatModel(http.Client(), model: 'qwen3.5:2b'), fallback)
    : fallback;

// On the chat screen:
chat.reply(ChatContext(verdict: verdict, history: turns, userMessage: text))
    .listen((chunk) => /* append to the bubble */);
```

- **Never call `OllamaChatModel` directly from the UI.** Always wrap it in `GuardedChatModel`. The guard buffers the whole LLM reply, checks it (no "safe", no promises, no blame, no numbers or links outside the directory, no contradicting the band or the recommended channel, ≤ 80 words, reading grade ≤ 7), retries once, then falls back to the template.
- Nothing streams until the guard passes, so show a typing indicator while waiting. On this team's CPU-only laptop a 2B model takes **~20 s** per answer. The verdict card is already on screen, so this is OK, but keep the indicator calm ("Thinking about your question…").
- Chips: `templates.chips` (label + id). Tapping one sends `chip.label` as the user message; the template model maps it back by keywords.
- On the phone over USB: `adb reverse tcp:11434 tcp:11434`, then the default `http://127.0.0.1:11434/` works.
- Model choice and timings: [`docs/04-roadmap.md`](../04-roadmap.md) Phase 4 (benchmark: `tool/bench_chat.dart`).
