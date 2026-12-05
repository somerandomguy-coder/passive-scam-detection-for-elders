// Owner: Builder B. Keep free of package:flutter so it is unit-testable.
import '../engine/models.dart';

class ChatTurn {
  final bool fromUser;
  final String text;
  const ChatTurn({required this.fromUser, required this.text});
}

class ChatContext {
  /// The decided verdict. The chat model explains it; it can never change it.
  final Verdict verdict;
  final List<ChatTurn> history;
  final String userMessage;

  const ChatContext({
    required this.verdict,
    this.history = const [],
    required this.userMessage,
  });
}

/// Tier 3: explanation and follow-up chat. Implementations:
/// - TemplateChatModel (no LLM, always available, the fallback)
/// - OllamaChatModel (local small LLM), wrapped by an output guard
abstract class ChatModel {
  Stream<String> reply(ChatContext context);
}
