// Web demo only: what happens when a made-up message "arrives".
//
// On Android, the notification listener (MessageCheckService.kt) reads a new
// message, runs the REAL engine in the background (lib/background_check.dart)
// and posts a warning notification. A browser has no notification listener,
// so the web demo feeds the same made-up messages that
// tool/send_test_message.sh sends over USB through the same steps:
//   too short → nothing · hidden content → "couldn't read it" reminder ·
//   otherwise the real engine → no warning (NO_STRONG_SIGNS) or a warning.
// The warning carries only engine/template sentences, exactly like Android.
import 'dart:convert';

import '../background_check.dart';
import '../engine/engine.dart';
import '../engine/models.dart';
import '../ui/demo_check_screen.dart' show DemoExample;
import '../ui/message_checks/message_checks_api.dart';

class WebDemoMessage {
  final String id;
  final String label;

  /// Short hint on the button ("STOP warning"). Never "safe".
  final String expect;
  final String sender;
  final String text;

  /// The demo also taps "I already replied or paid" on the warning.
  final bool thenActed;

  const WebDemoMessage({
    required this.id,
    required this.label,
    required this.expect,
    required this.sender,
    required this.text,
    this.thenActed = false,
  });

  /// The message as shown in the fake "new message" preview. Links become
  /// [link]: no message-supplied URL is ever displayed (AGENTS.md rule 3).
  String get displayText => DemoExample('', '', sender, text).displayText;
}

class WebDemoData {
  /// The messaging app the made-up messages "arrive" in.
  final String app;
  final List<WebDemoMessage> messages;
  const WebDemoData(this.app, this.messages);

  static const asset = 'assets/data/demo/web_demo_messages.json';

  factory WebDemoData.fromJson(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    return WebDemoData('${j['app'] ?? 'Messages'}', [
      for (final m in (j['messages'] as List).cast<Map<String, dynamic>>())
        WebDemoMessage(
          id: '${m['id']}',
          label: '${m['label']}',
          expect: '${m['expect'] ?? ''}',
          sender: '${m['sender']}',
          text: '${m['text']}',
          thenActed: m['then'] == 'acted',
        ),
    ]);
  }
}

/// Mirror of DemoRules.kt isUnreadable / isTooShort, read from the same
/// data file (assets/data/demo/message_check_rules.json, "unreadable").
class UnreadableCheck {
  final Set<String> exact;
  final List<RegExp> patterns;
  final int minLength;
  const UnreadableCheck(this.exact, this.patterns, this.minLength);

  static const asset = 'assets/data/demo/message_check_rules.json';

  factory UnreadableCheck.fromJson(String source) {
    final u =
        (jsonDecode(source) as Map<String, dynamic>)['unreadable']
            as Map<String, dynamic>?;
    return UnreadableCheck(
      {for (final s in (u?['exact'] as List?) ?? const []) '$s'},
      [for (final r in (u?['regex'] as List?) ?? const []) RegExp('^(?:$r)\$')],
      (u?['min_length'] as int?) ?? 4,
    );
  }

  static String _normalise(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'[.!]+$'), '');

  /// "ok", "👍": too short to hold a scam. Ignored quietly, no reminder.
  bool isTooShort(String text) => _normalise(text).length < minLength;

  /// The app hid the message ("sent you a photo", "2 new messages").
  bool isUnreadable(String text) {
    final t = _normalise(text);
    if (t.isEmpty || exact.contains(t)) return true;
    return patterns.any((p) => p.hasMatch(t)); // full match, as Kotlin
  }
}

/// What Pausentry does when a message arrives.
sealed class DemoOutcome {
  const DemoOutcome();
}

/// Ordinary message: Pausentry stays quiet, as on Android.
class NoWarning extends DemoOutcome {
  const NoWarning();
}

/// The words were hidden: a gentle "check it yourself" reminder, no verdict.
class UnreadableReminder extends DemoOutcome {
  final String appLabel;
  const UnreadableReminder(this.appLabel);
}

/// A STOP or CHECK warning. [payload] holds engine sentences only.
class Warning extends DemoOutcome {
  final OpenPayload payload;
  const Warning(this.payload);

  bool get isStop => payload.band == 'STOP' || payload.band == 'PROTECT';
}

/// Runs a made-up message through the same steps as the Android listener.
Future<DemoOutcome> simulateArrival(
  PausentryEngine engine,
  UnreadableCheck unreadable,
  WebDemoMessage message, {
  required String appLabel,
}) async {
  final text = message.text;
  if (unreadable.isTooShort(text) && !unreadable.isUnreadable(text)) {
    return const NoWarning();
  }
  if (unreadable.isUnreadable(text)) return UnreadableReminder(appLabel);
  final summary = await checkForAlert(engine, text, Channel.sms);
  if (summary['band'] == Band.noStrongSigns.wire) return const NoWarning();
  final payload = OpenPayload.fromMap({
    ...summary,
    'open': 'alert',
    'appLabel': appLabel,
  });
  return payload == null ? const NoWarning() : Warning(payload);
}
