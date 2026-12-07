import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/main.dart';
import 'package:pausentry/web_demo/demo_messages.dart';

void main() {
  late PausentryEngine engine;
  late WebDemoData data;
  late UnreadableCheck unreadable;

  setUpAll(() async {
    engine = await PausentryEngine.load((p) => File(p).readAsString());
    data = WebDemoData.fromJson(File(WebDemoData.asset).readAsStringSync());
    unreadable = UnreadableCheck.fromJson(
      File(UnreadableCheck.asset).readAsStringSync(),
    );
  });

  WebDemoMessage msg(String id) => data.messages.firstWhere((m) => m.id == id);

  Future<DemoOutcome> arrive(String id) =>
      simulateArrival(engine, unreadable, msg(id), appLabel: data.app);

  group('demo data', () {
    test('made-up messages only, same texts as send_test_message.sh', () {
      final script = File('tool/send_test_message.sh').readAsStringSync();
      for (final id in ['stop', 'check', 'normal', 'hidden']) {
        expect(script, contains(msg(id).text), reason: id);
      }
      for (final m in data.messages) {
        expect('${m.label} ${m.expect}'.toLowerCase(), isNot(contains('safe')));
        // No phone numbers in the made-up messages.
        expect(m.text, isNot(matches(RegExp(r'\d{6,}'))), reason: m.id);
      }
    });

    test('links are shown as [link], never as the address', () {
      expect(msg('stop').displayText, isNot(contains('commbank-secure')));
      expect(msg('stop').displayText, contains('[link]'));
      expect(msg('toll_paid').displayText, isNot(contains('http')));
    });
  });

  group('simulated arrival (same steps as the Android listener)', () {
    test('CommBank scam → STOP warning with engine sentences only', () async {
      final o = await arrive('stop');
      expect(o, isA<Warning>());
      final w = o as Warning;
      expect(w.payload.band, 'STOP');
      expect(w.isStop, isTrue);
      expect(w.payload.fromEngine, isTrue);
      final all = [
        w.payload.headline,
        ...w.payload.reasons,
        w.payload.action,
        w.payload.actedHeadline,
        ...w.payload.actedSteps,
      ].join('\n');
      expect(all, isNot(contains('commbank-secure-login')));
      expect(all, isNot(contains('unusual activity')));
      expect(all.toLowerCase(), isNot(contains('safe')));
    });

    test('ANZ login request → STOP', () async {
      final o = await arrive('anz_login');
      expect((o as Warning).payload.band, 'STOP');
    });

    test('toll scam → warning with "already acted" steps ready', () async {
      final o = await arrive('toll_paid') as Warning;
      expect(msg('toll_paid').thenActed, isTrue);
      expect(o.isStop, isTrue);
      expect(o.payload.actedSteps, isNotEmpty);
    });

    test('"Hi Mum" money ask → at least CHECK', () async {
      final o = await arrive('check');
      expect(o, isA<Warning>());
      expect(['CHECK', 'STOP'], contains((o as Warning).payload.band));
    });

    test('ordinary message → no warning', () async {
      expect(await arrive('normal'), isA<NoWarning>());
    });

    test('photo message → "couldn\'t read it" reminder, no verdict', () async {
      final o = await arrive('hidden');
      expect(o, isA<UnreadableReminder>());
      expect((o as UnreadableReminder).appLabel, data.app);
    });

    test('unreadable check mirrors DemoRules.kt', () {
      expect(unreadable.isUnreadable('2 new messages'), isTrue);
      expect(unreadable.isUnreadable('Contents hidden'), isTrue);
      expect(unreadable.isUnreadable('Sam sent you a photo.'), isTrue);
      expect(unreadable.isUnreadable('Hi Nan, lunch on Sunday?'), isFalse);
      expect(unreadable.isTooShort('ok'), isTrue);
      expect(unreadable.isTooShort('Hi Nan, lunch?'), isFalse);
    });
  });

  group('web demo app', () {
    // rootBundle caches loads across tests; a cached future from an earlier
    // test never completes in the next test's fake-async zone.
    setUp(rootBundle.clear);

    void tall(WidgetTester t) {
      t.view.physicalSize = const Size(1200, 5000);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
    }

    Future<void> settle(WidgetTester t) async {
      // Real asset loading and engine checks need real time; wait until no
      // spinner is left, then let page transitions finish.
      for (var i = 0; i < 50; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await t.pump();
        if (i >= 2 &&
            find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      await t.pumpAndSettle();
    }

    Future<void> send(WidgetTester t, String label) async {
      await t.tap(find.text(label));
      await settle(t);
    }

    testWidgets('banner and panel; CommBank → notification → STOP screen', (
      t,
    ) async {
      tall(t);
      await t.pumpWidget(const PausentryApp(webDemo: true));
      await settle(t);
      expect(find.textContaining('This is a web demo.'), findsOneWidget);
      expect(find.text('Check new message alerts'), findsNothing);

      await send(t, 'Fake CommBank scam text');
      expect(
        find.text('STOP. This Messages message looks like a scam'),
        findsOneWidget,
      );
      expect(find.textContaining('commbank-secure-login'), findsNothing);

      await t.tap(find.text('See why'));
      await settle(t);
      expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
      expect(find.text('PROTOTYPE · checked on this device'), findsOneWidget);
    });

    testWidgets('toll → "I already replied or paid" → protect steps', (
      t,
    ) async {
      tall(t);
      await t.pumpWidget(const PausentryApp(webDemo: true));
      await settle(t);
      await send(t, 'Fake toll text, then "I already paid"');
      await t.tap(find.text('I already replied or paid'));
      await settle(t);
      expect(find.textContaining('1. '), findsWidgets);
      expect(find.text('What to do'), findsOneWidget);
    });

    testWidgets('ordinary message → Pausentry stays quiet', (t) async {
      tall(t);
      await t.pumpWidget(const PausentryApp(webDemo: true));
      await settle(t);
      await send(t, 'Ordinary message');
      expect(find.text('No warning'), findsOneWidget);
      expect(find.textContaining('STOP.'), findsNothing);
    });

    testWidgets('wide screen: panel beside the phone, works from any screen', (
      t,
    ) async {
      t.view.physicalSize = const Size(2800, 1800); // 1400 × 900 logical
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(const PausentryApp(webDemo: true));
      await settle(t);
      // Banner and buttons once each: beside the phone, not on its home.
      expect(find.textContaining('This is a web demo.'), findsOneWidget);
      expect(find.text('Fake CommBank scam text'), findsOneWidget);
      final phone = t.getRect(find.text('A second opinion before you act.'));
      final button = t.getRect(find.text('Fake CommBank scam text'));
      expect(button.right, lessThan(phone.left));

      // From another screen: the app returns home and the warning shows.
      await t.tap(find.text('Check a phone call'));
      await settle(t);
      await send(t, 'Fake CommBank scam text');
      expect(
        find.text('STOP. This Messages message looks like a scam'),
        findsOneWidget,
      );
      await t.tap(find.text('See why'));
      await settle(t);
      expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
    });

    testWidgets('Android build shows no demo parts', (t) async {
      tall(t);
      await t.pumpWidget(const PausentryApp(webDemo: false));
      await settle(t);
      expect(find.textContaining('This is a web demo.'), findsNothing);
      expect(find.text('Fake CommBank scam text'), findsNothing);
      expect(find.text('Check new message alerts'), findsOneWidget);
    });
  });
}
