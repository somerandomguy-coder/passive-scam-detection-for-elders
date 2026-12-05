// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// The no-LLM chat. Always available, works offline, and is the fallback when
// the LLM is off or its answer fails the output guard (AGENTS.md rule 9).
import 'chat_model.dart';
import 'templates.dart';

class TemplateChatModel implements ChatModel {
  final Templates templates;

  const TemplateChatModel(this.templates);

  /// The full answer as one string.
  String answer(ChatContext ctx) =>
      templates.answer(ctx.userMessage, ctx.verdict);

  @override
  Stream<String> reply(ChatContext ctx) => chunkWords(answer(ctx));
}

/// Streams [text] a few words at a time so the UI shows it like typing.
Stream<String> chunkWords(String text, {int wordsPerChunk = 3}) async* {
  final words = text.split(' ');
  for (var i = 0; i < words.length; i += wordsPerChunk) {
    final end = (i + wordsPerChunk).clamp(0, words.length);
    yield '${words.sublist(i, end).join(' ')}${end < words.length ? ' ' : ''}';
  }
}
