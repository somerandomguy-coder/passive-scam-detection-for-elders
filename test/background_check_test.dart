import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/background_check.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/engine/models.dart';
import 'package:pausentry/ui/message_checks/message_checks_api.dart';
import 'package:pausentry/ui/message_checks/simulated_verdict_screen.dart';
import 'package:pausentry/ui/paste_check_screen.dart';

void main() {
  late PausentryEngine engine;
  final rulesJson = File(DemoRuleBook.asset).readAsStringSync();
  setUpAll(() async {
    engine = await PausentryEngine.load((p) => File(p).readAsString());
  });

  const toll =
      'Linkt: Your toll account has an unpaid balance. Pay within 24 '
      'hours to avoid a late fee: https://linkt-au-pay.help/pay';

  group('background summary', () {
    test('scam → STOP, engine sentences, never the text or link', () async {
      final m = await checkForAlert(engine, toll, Channel.sms);
      expect(m['band'], 'STOP');
      expect(m['headline'], 'STOP. This looks like a scam.');
      expect((m['reasons'] as List), isNotEmpty);
      expect(m['action'], isA<String>());
      expect((m['actedSteps'] as List).length, inInclusiveRange(1, 3));
      final all = m.values.expand((v) => v is List ? v : [v]).join('\n');
      expect(all, isNot(contains('linkt-au-pay')));
      expect(all, isNot(contains('http')));
      expect(all, isNot(contains('unpaid balance')));
      expect(all.toLowerCase(), isNot(contains('safe')));
    });

    test('ordinary message → NO_STRONG_SIGNS (no warning posted)', () async {
      final m = await checkForAlert(
        engine,
        'Hi Nan, lunch on Sunday at 12? Love, Sam',
        Channel.chat,
      );
      expect(m['band'], 'NO_STRONG_SIGNS');
    });
  });

  group('OpenPayload', () {
    test(
      'engine sentences read for alerts, capped; shared text only for shared',
      () {
        final p = OpenPayload.fromMap({
          'open': 'alert',
          'band': 'STOP',
          'headline': 'STOP. This looks like a scam.',
          'reasons': ['a', 'b', 'c', 'd', 'e', 'f', 'g', 3],
          'action': 'Do not tap the link.',
          'sharedText': 'should be ignored',
        })!;
        expect(p.isAlert, isTrue);
        expect(p.fromEngine, isTrue);
        expect(p.reasons.length, 5);
        expect(p.sharedText, isNull);

        final s = OpenPayload.fromMap({
          'open': 'shared',
          'sharedText': 'Pay now',
          'headline': 'ignored',
        })!;
        expect(s.isShared, isTrue);
        expect(s.headline, isNull);
        expect(
          OpenPayload.fromMap({'open': 'shared', 'sharedText': '  '})!.isShared,
          isFalse,
        );
      },
    );
  });

  void phoneSize(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
  }

  String allText(WidgetTester t) =>
      t.widgetList<Text>(find.byType(Text)).map((w) => w.data ?? '').join('\n');

  testWidgets('warning screen shows the engine result, labelled', (t) async {
    phoneSize(t);
    final m = await t.runAsync(() => checkForAlert(engine, toll, Channel.sms));
    final p = OpenPayload.fromMap({
      'open': 'alert',
      'appLabel': 'Messenger',
      ...m!,
    })!;
    await t.pumpWidget(
      MaterialApp(
        home: SimulatedVerdictScreen(
          payload: p,
          rules: DemoRuleBook.fromJson(rulesJson),
        ),
      ),
    );
    final all = allText(t);
    expect(all, contains('PROTOTYPE · checked on this phone'));
    expect(all, contains('STOP. This looks like a scam.'));
    expect(all, contains((m['reasons'] as List).first));
    expect(all, isNot(contains('SIMULATED')));
  });

  testWidgets('"I already replied" uses the engine PROTECT steps', (t) async {
    phoneSize(t);
    final m = await t.runAsync(() => checkForAlert(engine, toll, Channel.sms));
    final p = OpenPayload.fromMap({
      'open': 'alert',
      'appLabel': 'Messenger',
      'acted': true,
      ...m!,
    })!;
    await t.pumpWidget(
      MaterialApp(
        home: SimulatedVerdictScreen(
          payload: p,
          rules: DemoRuleBook.fromJson(rulesJson),
        ),
      ),
    );
    final all = allText(t);
    expect(all, contains(m['actedHeadline']));
    expect(all, contains('1. '));
  });

  testWidgets('shared text is checked straight away', (t) async {
    phoneSize(t);
    await t.pumpWidget(
      MaterialApp(
        home: PasteCheckScreen(engine: Future.value(engine), initialText: toll),
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();
    expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
  });
}
