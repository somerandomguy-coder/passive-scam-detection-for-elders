// Bridge to the Android input tools (InputTools.kt): screenshot OCR,
// on-device speech for describing a call, and full-screen warning access.
// Everything runs on the phone. Text is returned to the screen that asked
// and is never stored, logged or sent.
import 'package:flutter/services.dart';

/// What speech recognition reports while the user talks.
sealed class SpeechEvent {
  const SpeechEvent();
}

class SpeechListening extends SpeechEvent {
  const SpeechListening();
}

class SpeechThinking extends SpeechEvent {
  const SpeechThinking();
}

class SpeechWords extends SpeechEvent {
  final String text;
  final bool done;
  const SpeechWords(this.text, {required this.done});
}

class SpeechFailed extends SpeechEvent {
  /// "no_words", "no_mic", "no_speech" or "failed".
  final String code;
  const SpeechFailed(this.code);
}

abstract class InputsApi {
  /// The user picks a screenshot; returns its text, or null if cancelled.
  /// Throws [PlatformException] if the picture can't be read.
  Future<String?> readScreenshot();

  /// On-device speech recognition exists on this phone.
  Future<bool> speechAvailable();
  Future<void> startListening(void Function(SpeechEvent) onEvent);
  Future<void> stopListening();
  Future<void> cancelListening();

  Future<bool> canFullScreen();
  Future<void> openFullScreenSettings();
}

class MethodChannelInputsApi implements InputsApi {
  static const _ch = MethodChannel('au.pausentry/inputs');
  void Function(SpeechEvent)? _onEvent;

  MethodChannelInputsApi() {
    _ch.setMethodCallHandler((call) async {
      final arg = call.arguments is String ? call.arguments as String : '';
      final e = switch (call.method) {
        'speechState' =>
          arg == 'listening' ? const SpeechListening() : const SpeechThinking(),
        'speechPartial' => SpeechWords(arg, done: false),
        'speechFinal' => SpeechWords(arg, done: true),
        'speechError' => SpeechFailed(arg),
        _ => null,
      };
      if (e != null) _onEvent?.call(e);
    });
  }

  @override
  Future<String?> readScreenshot() =>
      _ch.invokeMethod<String>('readScreenshot');

  @override
  Future<bool> speechAvailable() async {
    try {
      return await _ch.invokeMethod<bool>('speechAvailable') ?? false;
    } catch (_) {
      return false; // not Android (desktop, tests)
    }
  }

  @override
  Future<void> startListening(void Function(SpeechEvent) onEvent) async {
    _onEvent = onEvent;
    try {
      await _ch.invokeMethod('startListening');
    } on PlatformException catch (e) {
      onEvent(SpeechFailed(e.code));
    } on MissingPluginException {
      onEvent(const SpeechFailed('no_speech'));
    }
  }

  @override
  Future<void> stopListening() async {
    try {
      await _ch.invokeMethod('stopListening');
    } catch (_) {}
  }

  @override
  Future<void> cancelListening() async {
    _onEvent = null;
    try {
      await _ch.invokeMethod('cancelListening');
    } catch (_) {}
  }

  @override
  Future<bool> canFullScreen() async {
    try {
      return await _ch.invokeMethod<bool>('canFullScreen') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openFullScreenSettings() async {
    try {
      await _ch.invokeMethod('openFullScreenSettings');
    } catch (_) {}
  }
}
