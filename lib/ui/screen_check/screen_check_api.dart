// Bridge to "Check my screen" on Android (ScreenCheckBridge.kt).
// The words read from the screen come here ONCE, in memory, for the engine.
// They are never stored, logged or sent, and never shown back to the user.
import 'package:flutter/services.dart';

/// How "Check my screen" is set up on this phone. No message text.
class ScreenSetup {
  /// False off Android (desktop, tests without a fake).
  final bool supported;

  /// The quiet "Check my screen" notification is in the shade.
  final bool helperOn;

  /// Android 13+ can add the Quick Settings tile with one prompt.
  final bool canAddTile;
  final bool tileAdded;

  const ScreenSetup({
    this.supported = false,
    this.helperOn = false,
    this.canAddTile = false,
    this.tileAdded = false,
  });

  /// The user has at least one way to start a check from another app.
  bool get ready => helperOn || tileAdded;

  factory ScreenSetup.fromMap(Map<Object?, Object?> m) => ScreenSetup(
    supported: m['supported'] == true,
    helperOn: m['helperOn'] == true,
    canAddTile: m['canAddTile'] == true,
    tileAdded: m['tileAdded'] == true,
  );
}

/// Why there are no words to check.
enum ScreenProblem {
  /// The picture had no words (or the app hides its screen, like banking).
  noWords,

  /// Android stopped the picture being taken.
  noCapture,

  /// No check was waiting (opened some other way, or too long ago).
  nothing,
}

/// The result of one screen read: words, or a problem. Never both.
class ScreenRead {
  final String? text;
  final ScreenProblem? problem;
  const ScreenRead.words(String this.text) : problem = null;
  const ScreenRead.problem(ScreenProblem this.problem) : text = null;

  /// Longest text passed to the engine (a whole screen is rarely more).
  static const maxChars = 5000;

  static ScreenRead fromMap(Object? raw) {
    if (raw is Map) {
      final t = raw['text'];
      if (t is String && t.trim().isNotEmpty) {
        final s = t.trim();
        return ScreenRead.words(
          s.length > maxChars ? s.substring(0, maxChars) : s,
        );
      }
      return ScreenRead.problem(switch (raw['problem']) {
        'no_capture' => ScreenProblem.noCapture,
        'nothing' => ScreenProblem.nothing,
        _ => ScreenProblem.noWords,
      });
    }
    return const ScreenRead.problem(ScreenProblem.nothing);
  }
}

abstract class ScreenCheckApi {
  Future<ScreenSetup> getSetup();

  /// Puts the "Check my screen" button in the notification shade (asks to
  /// show notifications first), or takes it away.
  Future<ScreenSetup> setHelper(bool on);

  /// Android's own "Add tile?" prompt. Returns "added", "already",
  /// "not_added", "unsupported" or "failed".
  Future<String> addTile();

  /// The words from the last "Check my screen", once. Waits while reading.
  Future<ScreenRead> takeScreenText();

  /// Goes back to the app the user was in (Pausentry moves to the back).
  Future<void> leaveApp();

  /// Reads engine sentences aloud with the phone's own voice.
  Future<void> speak(String text);
  Future<void> stopSpeaking();
}

class MethodChannelScreenCheckApi implements ScreenCheckApi {
  static const _ch = MethodChannel('au.pausentry/screen_check');

  Future<ScreenSetup> _setup(String method, [Object? args]) async {
    try {
      final m = await _ch.invokeMapMethod<Object?, Object?>(method, args);
      return ScreenSetup.fromMap(m ?? const {});
    } catch (_) {
      return const ScreenSetup(); // not Android
    }
  }

  @override
  Future<ScreenSetup> getSetup() => _setup('getSetup');

  @override
  Future<ScreenSetup> setHelper(bool on) => _setup('setHelper', on);

  @override
  Future<String> addTile() async {
    try {
      return await _ch.invokeMethod<String>('addTile') ?? 'failed';
    } catch (_) {
      return 'unsupported';
    }
  }

  @override
  Future<ScreenRead> takeScreenText() async {
    try {
      return ScreenRead.fromMap(
        await _ch.invokeMethod<Object?>('takeScreenText'),
      );
    } catch (_) {
      return const ScreenRead.problem(ScreenProblem.nothing);
    }
  }

  Future<void> _quiet(String method, [Object? args]) async {
    try {
      await _ch.invokeMethod(method, args);
    } catch (_) {}
  }

  @override
  Future<void> leaveApp() => _quiet('leaveApp');

  @override
  Future<void> speak(String text) => _quiet('speak', text);

  @override
  Future<void> stopSpeaking() => _quiet('stopSpeaking');
}
