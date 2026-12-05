// UX experiment "A friend in a bubble". Talks to BubbleActivity.kt, the
// small panel that opens when the user taps Pausentry's bubble. Carries
// engine sentences only (checked with the secret token on the Android side),
// never message text.
import 'package:flutter/services.dart';

import '../message_checks/message_checks_api.dart';

/// What the bubble shows: a real warning, or the "Show me" practice.
class BubbleContent {
  /// The warning from the real engine. Null for the practice bubble.
  final OpenPayload? alert;
  final bool practice;

  const BubbleContent.warning(OpenPayload this.alert) : practice = false;
  const BubbleContent.practice() : alert = null, practice = true;

  /// Null unless it's our practice bubble or a real engine warning.
  static BubbleContent? fromMap(Object? raw) {
    if (raw is! Map) return null;
    if (raw['practice'] == true) return const BubbleContent.practice();
    final p = OpenPayload.fromMap(raw);
    if (p == null || !p.isAlert || !p.fromEngine) return null;
    return BubbleContent.warning(p);
  }
}

abstract class BubbleApi {
  Future<BubbleContent?> getContent();

  /// Reads [text] aloud with the phone's own text-to-speech.
  Future<void> speak(String text);
  Future<void> stopSpeaking();

  /// Opens the full warning in the main app.
  Future<void> openFullCheck({required bool acted});

  /// "Got it": removes the bubble.
  Future<void> done();

  void setHandlers({
    required void Function(BubbleContent? content) onContent,
    required void Function() onSpeechDone,
  });
}

class MethodChannelBubbleApi implements BubbleApi {
  static const _ch = MethodChannel('au.pausentry/bubble');

  @override
  Future<BubbleContent?> getContent() async =>
      BubbleContent.fromMap(await _ch.invokeMethod<Object?>('getPayload'));

  @override
  Future<void> speak(String text) => _ch.invokeMethod('speak', text);

  @override
  Future<void> stopSpeaking() => _ch.invokeMethod('stopSpeaking');

  @override
  Future<void> openFullCheck({required bool acted}) =>
      _ch.invokeMethod('openFullCheck', acted);

  @override
  Future<void> done() => _ch.invokeMethod('done');

  @override
  void setHandlers({
    required void Function(BubbleContent? content) onContent,
    required void Function() onSpeechDone,
  }) {
    _ch.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'payloadChanged':
          onContent(BubbleContent.fromMap(call.arguments));
        case 'speechDone':
          onSpeechDone();
      }
    });
  }
}
