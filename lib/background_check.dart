// Background checking for message checks (Android).
//
// The notification listener (MessageCheckService.kt) starts a headless
// Flutter engine that runs [runBackgroundChecker]. For each new message it
// sends the text here, in memory, over a method channel inside the app's own
// process. We run the REAL deterministic engine (rules + offline fact checks,
// no LLM, no network) and send back only engine/template sentences: band,
// headline, reasons, one action, and the "already acted" steps. The message
// text is never stored, logged or sent anywhere, and never sent back.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'engine/engine.dart';
import 'engine/models.dart';

const backgroundChannel = MethodChannel('au.pausentry/background');

Future<void> runBackgroundChecker() async {
  WidgetsFlutterBinding.ensureInitialized();
  final engine = await PausentryEngine.load(rootBundle.loadString);
  backgroundChannel.setMethodCallHandler((call) async {
    if (call.method != 'check') return null;
    final args = call.arguments;
    if (args is! Map) return null;
    final text = args['text'];
    if (text is! String || text.trim().isEmpty) return null;
    final channel = args['channel'] == 'sms' ? Channel.sms : Channel.chat;
    return checkForAlert(engine, text, channel);
  });
  await backgroundChannel.invokeMethod('ready');
}

/// Checks [text] and returns what the warning needs. Never includes [text].
Future<Map<String, Object?>> checkForAlert(
  PausentryEngine engine,
  String text,
  Channel channel,
) async {
  CheckInput input({bool acted = false}) => CheckInput(
    modality: Modality.text,
    channel: channel,
    text: text,
    userAlreadyActed: acted,
  );
  final v = await engine.check(input());
  // Worked out now, so "I already replied or paid" needs no message text later.
  final acted = await engine.check(input(acted: true));
  return summarise(v, acted);
}

/// The alert summary: engine/template sentences only.
Map<String, Object?> summarise(Verdict v, Verdict acted) {
  List<RecommendedAction> sorted(Verdict x) =>
      [...x.actions]..sort((a, b) => a.priority.compareTo(b.priority));
  final actions = sorted(v);
  return {
    'band': v.band.wire,
    'headline': v.headline,
    'reasons': v.reasons.take(3).toList(),
    'action': actions.isEmpty ? null : actions.first.plain,
    'teachBack': v.teachBack,
    'actedHeadline': acted.headline,
    'actedSteps': [for (final a in sorted(acted).take(3)) a.plain],
  };
}
