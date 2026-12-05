// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// Local small LLM through Ollama's /api/chat (streaming NDJSON).
// On a phone over USB: `adb reverse tcp:11434 tcp:11434`.
// Always wrap this in GuardedChatModel; never show its output directly.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'chat_model.dart';
import 'prompt_builder.dart';

class OllamaChatModel implements ChatModel {
  final http.Client client;
  final Uri baseUrl;
  final String model;
  final PromptBuilder prompts;
  final double temperature;
  final int maxTokens;

  /// Sent as Ollama's `think` flag when set. Use false for reasoning models
  /// (e.g. qwen3) so they answer straight away.
  final bool? think;

  OllamaChatModel(
    this.client, {
    Uri? baseUrl,
    this.model = 'qwen3.5:2b',
    this.prompts = const PromptBuilder(),
    this.temperature = 0.3,
    this.maxTokens = 150,
    this.think = false,
  }) : baseUrl = baseUrl ?? Uri.parse('http://127.0.0.1:11434/');

  Map<String, dynamic> requestBody(ChatContext ctx) => {
        'model': model,
        'stream': true,
        'think': ?think,
        'messages': [
          for (final m in prompts.build(ctx)) {'role': m.role, 'content': m.content},
        ],
        'options': {'temperature': temperature, 'num_predict': maxTokens},
      };

  @override
  Stream<String> reply(ChatContext ctx) async* {
    final req = http.Request('POST', baseUrl.resolve('api/chat'))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(requestBody(ctx));
    final res = await client.send(req);
    if (res.statusCode != 200) {
      final body = await res.stream.bytesToString();
      throw OllamaException('HTTP ${res.statusCode}: $body');
    }
    yield* parseNdjson(res.stream.transform(utf8.decoder));
  }

  /// Turns Ollama's NDJSON stream into content chunks.
  static Stream<String> parseNdjson(Stream<String> text) async* {
    final lines = text.transform(const LineSplitter());
    await for (final line in lines) {
      if (line.trim().isEmpty) continue;
      final j = jsonDecode(line) as Map<String, dynamic>;
      if (j['error'] != null) throw OllamaException('${j['error']}');
      final content = (j['message'] as Map?)?['content'] as String?;
      if (content != null && content.isNotEmpty) yield content;
      if (j['done'] == true) return;
    }
  }
}

class OllamaException implements Exception {
  final String message;
  OllamaException(this.message);
  @override
  String toString() => 'OllamaException: $message';
}
