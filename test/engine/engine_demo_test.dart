import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/engine/models.dart';

const demoText = 'ANZ: We noticed a sign-in from a new device. Reply with your '
    'login ID and password within 30 minutes or your account will be closed.';

void main() {
  test('demo message: real deterministic result, cautious, nothing from the message', () async {
    final engine = await PausentryEngine.load((p) => File(p).readAsString());
    final v = await engine.check(const CheckInput(
        modality: Modality.text, channel: Channel.sms, text: demoText));
    expect(v.band.severity, greaterThanOrEqualTo(Band.check.severity));
    expect(v.ruleHits, isNotEmpty);
    expect(v.reasons, isNotEmpty);
    expect(v.actions, isNotEmpty);
    final shown = [v.headline, ...v.reasons, ...v.actions.map((a) => a.plain)].join('\n');
    expect(shown.toLowerCase(), isNot(contains('safe')));
    expect(shown, isNot(contains('http')));
    expect(RegExp(r'\d{4,}').hasMatch(shown), isFalse);
    // ignore: avoid_print
    print('${v.band.wire} | ${v.headline}\n${v.reasons.join('\n')}\n-> ${v.actions.first.plain}');
  });

  test('ordinary message stays low, never "safe"', () async {
    final engine = await PausentryEngine.load((p) => File(p).readAsString());
    final v = await engine.check(const CheckInput(
        modality: Modality.text, text: 'Hi Nan, lunch at 12 tomorrow?'));
    expect(v.band, Band.noStrongSigns);
    expect(v.headline.toLowerCase(), isNot(contains('safe')));
  });
}
