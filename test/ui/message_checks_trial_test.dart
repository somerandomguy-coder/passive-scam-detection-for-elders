import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/ui/message_checks/message_checks_api.dart';
import 'package:pausentry/ui/message_checks/simulated_verdict_screen.dart';
import 'package:pausentry/ui/paste_check_screen.dart';

void main() {
  final rulesJson = File(DemoRuleBook.asset).readAsStringSync();

  String allText(WidgetTester t) =>
      t.widgetList<Text>(find.byType(Text)).map((w) => w.data ?? '').join('\n');

  void phoneSize(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
  }

  group('OpenPayload', () {
    test('reads acted and paste, ignores stray message text', () {
      final p = OpenPayload.fromMap({
        'open': 'alert',
        'ruleIds': ['DEMO_TOLL_PARCEL_LINK', 'bad id; drop'],
        'acted': true,
        'text': 'Pay now at evil.example',
      })!;
      expect(p.isAlert, isTrue);
      expect(p.acted, isTrue);
      expect(p.ruleIds, ['DEMO_TOLL_PARCEL_LINK']);
      expect(OpenPayload.fromMap({'open': 'paste'})!.isPaste, isTrue);
      expect(OpenPayload.fromMap({'open': 'alert'})!.acted, isFalse);
    });
  });

  group('unreadable patterns (data file)', () {
    final u = (jsonDecode(rulesJson) as Map)['unreadable'] as Map;
    final exact = {for (final e in u['exact'] as List) '$e'};
    final regex = [for (final r in u['regex'] as List) RegExp('^(?:$r)\$')];
    bool unreadable(String t) {
      final n = t.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim()
          .replaceAll(RegExp(r'[.!]+$'), '');
      return n.isEmpty ||
          exact.contains(n) ||
          regex.any((r) => r.hasMatch(n));
    }

    test('hidden / photo-only notifications count as unreadable', () {
      for (final t in [
        'Sensitive notification content hidden',
        '3 new messages',
        'Sam sent you a photo.',
        'sent an attachment',
      ]) {
        expect(unreadable(t), isTrue, reason: t);
      }
    });

    test('real message text is not unreadable', () {
      for (final t in [
        'Your Linkt toll is unpaid. Pay now at linkt-pay.com',
        'Hi Nan, lunch at 12?',
        'ok', // short replies are ignored quietly, not nudged
        'I sent you a photo of the dog yesterday, did you see it?',
      ]) {
        expect(unreadable(t), isFalse, reason: t);
      }
    });
  });

  testWidgets('"I already replied or paid" shows red PROTECT steps',
      (t) async {
    phoneSize(t);
    await t.pumpWidget(MaterialApp(
        home: SimulatedVerdictScreen(
      payload: const OpenPayload(
          open: 'alert',
          ruleIds: ['DEMO_TOLL_PARCEL_LINK'],
          band: 'STOP',
          appLabel: 'Messenger',
          acted: true),
      rules: DemoRuleBook.fromJson(rulesJson),
    )));
    final all = allText(t);
    expect(all, contains('Act now'));
    expect(all, contains('call your bank now'));
    expect(all, contains('not your fault'));
    expect(all.toLowerCase(), isNot(contains('safe')));
    expect(RegExp(r'\d{4,}').hasMatch(all), isFalse);
  });

  testWidgets('paste check runs the real engine, card shows no URL',
      (t) async {
    phoneSize(t);
    final engine = await t.runAsync(
        () => PausentryEngine.load((p) => File(p).readAsString()));
    await t.pumpWidget(MaterialApp(
        home: PasteCheckScreen(
            engine: Future.value(engine!), fromApp: 'Messenger')));
    expect(find.textContaining('could not read your new Messenger'),
        findsOneWidget);
    await t.enterText(find.byType(TextField),
        'Linkt: Your toll account has an unpaid balance. Pay within 24 hours '
        'to avoid a late fee: https://linkt-au-pay.help/pay');
    await t.pump();
    await t.tap(find.text('Check this message'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
    expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
    // Only the card's text (not the user's own typed text) must be clean.
    final card = t
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data ?? '')
        .where((s) => !s.contains('linkt-au-pay'))
        .join('\n');
    expect(card, isNot(contains('http')));
    expect(card.toLowerCase(), isNot(contains('safe')));
  });
}
