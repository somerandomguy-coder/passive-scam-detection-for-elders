// UX experiment "The Pause": Android helpers for the warning screens
// (TakeoverTools.kt). Read aloud uses Android's own TextToSpeech, on the
// phone. "Ask someone I trust" opens Android's share sheet with a fixed
// sentence: never the message, its links or its numbers.
import 'package:flutter/services.dart';

/// The only text "Ask someone I trust" ever shares. No message content.
const kAskSomeoneText =
    'Pausentry warned me about a message that may be a scam. '
    'Can you help me check it?';

abstract class TakeoverApi {
  /// Reads [text] aloud. [text] must be screen sentences only.
  Future<void> speak(String text);
  Future<void> stopSpeaking();

  /// Opens the share sheet with [kAskSomeoneText]. The user picks who.
  /// Android (TakeoverTools.kt) always sends its own copy of that fixed
  /// sentence and takes no text from the app, so nothing else can leak.
  Future<void> askSomeone();
}

class MethodChannelTakeoverApi implements TakeoverApi {
  static const _ch = MethodChannel('au.pausentry/takeover');

  Future<void> _call(String method, [Object? args]) async {
    try {
      await _ch.invokeMethod(method, args);
    } catch (_) {
      // Not Android (tests, desktop): do nothing.
    }
  }

  @override
  Future<void> speak(String text) => _call('speak', text);

  @override
  Future<void> stopSpeaking() => _call('stopSpeaking');

  @override
  Future<void> askSomeone() => _call('askSomeone');
}
