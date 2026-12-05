// UX experiment "The Pause" (ux/takeover): full-screen STOP takeover,
// PROTECT steps and the calmer CHECK half-sheet.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/background_check.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/engine/models.dart';
import 'package:pausentry/ui/band_style.dart';
import 'package:pausentry/ui/message_checks/message_checks_api.dart';
import 'package:pausentry/ui/message_checks/simulated_verdict_screen.dart';
import 'package:pausentry/ui/takeover/alert_content.dart';
import 'package:pausentry/ui/takeover/pause_screens.dart';
import 'package:pausentry/ui/takeover/takeover_api.dart';

class FakeTakeoverApi implements TakeoverApi {
  final spoken = <String>[];
  var asks = 0;
  var stops = 0;

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stopSpeaking() async => stops++;

  @override
  Future<void> askSomeone() async => asks++;
}

void main() {
  final rules = DemoRuleBook.fromJson(
    File(DemoRuleBook.asset).readAsStringSync(),
  );

  const toll =
      'Linkt: Your toll account has an unpaid balance. Pay within 24 '
      'hours to avoid a late fee: https://linkt-au-pay.help/pay';

  AlertContent demo({String band = 'STOP', bool acted = false}) =>
      AlertContent.from(
        OpenPayload(
          open: 'alert',
          ruleIds: const ['DEMO_TOLL_PARCEL_LINK'],
          band: band,
          appLabel: 'Messages',
          acted: acted,
        ),
        rules,
      );

  String allText(WidgetTester t) => t
      .widgetList<Text>(find.byType(Text, skipOffstage: false))
      .map((w) => w.data ?? '')
      .join('\n');

  /// A real phone screen (about 411 x 891 dp), not an extra-tall test view.
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
  }

  void expectClean(String all) {
    expect(all.toLowerCase(), isNot(contains('safe')));
    expect(all, isNot(contains('http')));
    expect(all, isNot(contains('www.')));
    expect(all, isNot(contains('linkt-au-pay')));
    expect(all, isNot(contains('unpaid balance'))); // the message itself
  }

  group('AlertContent', () {
    test('STOP takes over; CHECK does not; acted always does', () {
      expect(demo().band, Band.stop);
      expect(demo().takesOver, isTrue);
      final check = AlertContent.from(
        const OpenPayload(open: 'alert', band: 'CHECK', headline: 'CHECK.'),
        rules,
      );
      expect(check.takesOver, isFalse);
      expect(
        AlertContent.from(
          const OpenPayload(
            open: 'alert',
            band: 'CHECK',
            headline: 'CHECK.',
            acted: true,
          ),
          rules,
        ).takesOver,
        isTrue,
      );
    });

    test('a demo rule never lowers the band; unknown band is CHECK', () {
      // Payload says CHECK, but the matched rule is STOP: STOP wins.
      expect(demo(band: 'CHECK').band, Band.stop);
      expect(
        AlertContent.from(
          const OpenPayload(open: 'alert', band: 'weird', headline: 'x'),
          rules,
        ).band,
        Band.check,
      );
    });

    test('"ask" is read only for alerts', () {
      expect(OpenPayload.fromMap({'open': 'alert', 'ask': true})!.ask, isTrue);
      expect(OpenPayload.fromMap({'open': 'paste', 'ask': true})!.ask, isFalse);
    });

    test('the "ask someone" text has no numbers, links or message', () {
      expect(RegExp(r'\d').hasMatch(kAskSomeoneText), isFalse);
      expect(kAskSomeoneText, isNot(contains('http')));
      expect(kAskSomeoneText.toLowerCase(), isNot(contains('safe')));
    });
  });

  group('STOP takeover', () {
    testWidgets('choices appear only after the breath', (t) async {
      phone(t);
      final api = FakeTakeoverApi();
      await t.pumpWidget(
        MaterialApp(
          home: PauseTakeoverScreen(content: demo(), api: api),
        ),
      );
      expect(find.text('STOP'), findsOneWidget);
      expect(find.text('Take a slow breath.'), findsOneWidget);
      expect(find.text("I won't reply"), findsNothing);
      expect(t.widget<PopScope>(find.byType(PopScope)).canPop, isFalse);

      await t.pump(const Duration(seconds: 3));
      expect(find.text("I won't reply"), findsNothing);

      await t.pump(const Duration(seconds: 2, milliseconds: 100));
      await t.pumpAndSettle();
      expect(find.text("I won't reply"), findsOneWidget);
      expect(find.text('Ask someone I trust'), findsOneWidget);
      expect(find.text('I already replied or paid'), findsOneWidget);
      expect(find.text('Take a slow breath.'), findsNothing);
      expect(t.widget<PopScope>(find.byType(PopScope)).canPop, isTrue);

      // On a normal phone at normal text size, the main choice is on the
      // first screen without scrolling. (The test font is about twice as
      // wide as real fonts, so on a phone all three fit; check there.)
      expect(
        t.getRect(find.text("I won't reply")).bottom,
        lessThan(891),
      );

      // Full-bleed band colour (STOP orange), never green.
      final bg = t.widget<Scaffold>(find.byType(Scaffold)).backgroundColor;
      expect(bg, BandStyle.of(Band.stop).border);

      // Huge tap targets.
      for (final label in [
        "I won't reply",
        'Ask someone I trust',
        'I already replied or paid',
      ]) {
        final size = t.getSize(
          find.ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          ),
        );
        expect(size.height, greaterThanOrEqualTo(88), reason: label);
      }

      final all = allText(t);
      expect(all, contains('SIMULATED CHECK'));
      expectClean(all);
      expect(RegExp(r'\d{4,}').hasMatch(all), isFalse);
    });

    testWidgets('"I won\'t reply" closes with that choice', (t) async {
      phone(t);
      final api = FakeTakeoverApi();
      final chosen = <PauseChoice>[];
      Object? result;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PauseTakeoverScreen(
                      content: demo(),
                      api: api,
                      pause: const Duration(seconds: 1),
                      onChoice: chosen.add,
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text("I won't reply"));
      await t.tap(find.text("I won't reply"));
      await t.pumpAndSettle();
      expect(chosen, [PauseChoice.wontReply]);
      expect(result, PauseChoice.wontReply);
      expect(find.text('STOP'), findsNothing);
      expect(api.stops, greaterThan(0)); // reading stops when it closes
    });

    testWidgets('"Ask someone I trust" opens the share sheet', (t) async {
      phone(t);
      final api = FakeTakeoverApi();
      final chosen = <PauseChoice>[];
      await t.pumpWidget(
        MaterialApp(
          home: PauseTakeoverScreen(
            content: demo(),
            api: api,
            pause: Duration.zero,
            onChoice: chosen.add,
          ),
        ),
      );
      await t.ensureVisible(find.text('Ask someone I trust'));
      await t.tap(find.text('Ask someone I trust'));
      await t.pump();
      expect(api.asks, 1);
      expect(chosen, [PauseChoice.askedSomeone]);
      expect(find.textContaining("don't reply to the message"), findsOneWidget);
    });

    testWidgets('opened from the notification\'s "Ask" button asks at once', (
      t,
    ) async {
      phone(t);
      final api = FakeTakeoverApi();
      await t.pumpWidget(
        MaterialApp(
          home: PauseTakeoverScreen(
            content: demo(),
            api: api,
            startAsking: true,
          ),
        ),
      );
      await t.pump();
      expect(api.asks, 1);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('read aloud speaks the screen sentences only', (t) async {
      phone(t);
      final api = FakeTakeoverApi();
      final c = demo();
      await t.pumpWidget(
        MaterialApp(
          home: PauseTakeoverScreen(content: c, api: api),
        ),
      );
      // Available during the breath too.
      await t.tap(find.text('Read aloud'));
      expect(api.spoken, hasLength(1));
      expect(api.spoken.single, startsWith('Stop. This Messages message'));
      expect(api.spoken.single, contains(c.reason));
      expectClean(api.spoken.single);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('"I already replied or paid" → PROTECT, Done closes both', (
      t,
    ) async {
      phone(t);
      final api = FakeTakeoverApi();
      Object? result;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PauseTakeoverScreen(
                      content: demo(),
                      api: api,
                      pause: Duration.zero,
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('I already replied or paid'));
      await t.tap(find.text('I already replied or paid'));
      await t.pumpAndSettle();
      expect(
        find.text('Act now. You can still protect yourself.'),
        findsOneWidget,
      );
      expect(find.text('1.'), findsOneWidget);
      await t.ensureVisible(find.text('Done'));
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      expect(result, PauseChoice.alreadyActed);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('large system text still fits (scrolls, no overflow)', (
      t,
    ) async {
      phone(t);
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(411, 891),
              textScaler: TextScaler.linear(2.0),
            ),
            child: PauseTakeoverScreen(
              content: demo(),
              api: FakeTakeoverApi(),
              pause: Duration.zero,
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      await t.scrollUntilVisible(find.text('I already replied or paid'), 200);
      expect(find.text('I already replied or paid'), findsOneWidget);
    });
  });

  group('PROTECT takeover', () {
    testWidgets('numbered steps, red, no "safe", no long digits', (t) async {
      phone(t);
      final api = FakeTakeoverApi();
      final chosen = <PauseChoice>[];
      await t.pumpWidget(
        MaterialApp(
          home: ProtectTakeoverScreen(
            content: demo(acted: true),
            api: api,
            onChoice: chosen.add,
          ),
        ),
      );
      final all = allText(t);
      expect(all, contains('Act now'));
      expect(all, contains('call your bank now'));
      expect(all, contains('not your fault'));
      expect(find.text('1.'), findsOneWidget);
      expect(find.text('2.'), findsOneWidget);
      expectClean(all);
      expect(RegExp(r'\d{4,}').hasMatch(all), isFalse);
      expect(
        t.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        BandStyle.of(Band.protect).border,
      );
      // No pause on PROTECT: help is available straight away.
      await t.ensureVisible(find.text('Ask someone I trust'));
      await t.tap(find.text('Ask someone I trust'));
      expect(api.asks, 1);
      expect(chosen, [PauseChoice.askedSomeone]);
    });

    testWidgets('engine PROTECT steps, never the message or its link', (
      t,
    ) async {
      phone(t);
      final engine = await t.runAsync(
        () => PausentryEngine.load((p) => File(p).readAsString()),
      );
      final m = await t.runAsync(
        () => checkForAlert(engine!, toll, Channel.sms),
      );
      final c = AlertContent.from(
        OpenPayload.fromMap({
          'open': 'alert',
          'appLabel': 'Messages',
          'acted': true,
          ...m!,
        })!,
        rules,
      );
      expect(c.fromEngine, isTrue);
      await t.pumpWidget(
        MaterialApp(
          home: ProtectTakeoverScreen(content: c, api: FakeTakeoverApi()),
        ),
      );
      final all = allText(t);
      expect(all, contains(m['actedHeadline']));
      expect(all, contains('PROTOTYPE · checked on this phone'));
      expect(find.text('1.'), findsOneWidget);
      expectClean(all);
    });
  });

  group('CHECK half-sheet', () {
    AlertContent check() => AlertContent.from(
      const OpenPayload(
        open: 'alert',
        band: 'CHECK',
        appLabel: 'WhatsApp',
        headline: 'CHECK before you act.',
        reasons: ['It asks you to pay.'],
        action: 'Check with the company using a number you already know.',
      ),
      rules,
    );

    testWidgets('calm sheet, amber, no STOP, no pause', (t) async {
      phone(t);
      final api = FakeTakeoverApi();
      final chosen = <PauseChoice>[];
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CheckSheet(content: check(), api: api, onChoice: chosen.add),
          ),
        ),
      );
      final all = allText(t);
      expect(all, contains('CHECK before you reply'));
      expect(all, contains('It asks you to pay.'));
      expect(all, isNot(contains('STOP')));
      expect(find.text('Take a slow breath.'), findsNothing);
      expect(find.text("OK. I'll check first"), findsOneWidget);
      expectClean(all);
      await t.tap(find.text('Read aloud'));
      expect(api.spoken.single, startsWith('CHECK before you reply'));
    });
  });
}
