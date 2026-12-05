// One-button experiment ("Shazam for scams"): Home, the how-to/setup
// screen, and the verdict after "Check my screen". The Android side is
// faked; the engine is the REAL one.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/ui/message_checks/message_checks_api.dart';
import 'package:pausentry/ui/screen_check/how_to_check_screen.dart';
import 'package:pausentry/ui/screen_check/one_button_home.dart';
import 'package:pausentry/ui/screen_check/screen_check_api.dart';
import 'package:pausentry/ui/screen_check/screen_verdict_screen.dart';

/// Stands in for Android: [read] is what "Check my screen" saw.
class FakeScreenApi implements ScreenCheckApi {
  ScreenRead read;
  ScreenSetup setup;
  String tileAnswer;
  final calls = <String>[];
  final spoken = <String>[];

  FakeScreenApi({
    this.read = const ScreenRead.problem(ScreenProblem.nothing),
    this.setup = const ScreenSetup(supported: true, canAddTile: true),
    this.tileAnswer = 'added',
  });

  @override
  Future<ScreenSetup> getSetup() async => setup;

  @override
  Future<ScreenSetup> setHelper(bool on) async {
    calls.add('setHelper:$on');
    return setup = ScreenSetup(
      supported: true,
      helperOn: on,
      canAddTile: setup.canAddTile,
      tileAdded: setup.tileAdded,
    );
  }

  @override
  Future<String> addTile() async {
    calls.add('addTile');
    if (tileAnswer == 'added') {
      setup = ScreenSetup(
        supported: true,
        helperOn: setup.helperOn,
        canAddTile: true,
        tileAdded: true,
      );
    }
    return tileAnswer;
  }

  @override
  Future<ScreenRead> takeScreenText() async {
    calls.add('take');
    return read;
  }

  @override
  Future<void> leaveApp() async => calls.add('leave');

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stopSpeaking() async {}
}

void main() {
  late PausentryEngine engine;
  setUpAll(() async {
    engine = await PausentryEngine.load((p) => File(p).readAsString());
  });

  void phoneSize(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 8000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
  }

  String allText(WidgetTester t) =>
      t.widgetList<Text>(find.byType(Text)).map((w) => w.data ?? '').join('\n');

  Future<void> settle(WidgetTester t) async {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();
  }

  group('home', () {
    testWidgets('one giant button, one small link, everything else in More', (
      t,
    ) async {
      phoneSize(t);
      var big = 0, paste = 0, call = 0;
      await t.pumpWidget(
        MaterialApp(
          home: OneButtonHome(
            animate: false,
            onBigButton: () => big++,
            onPaste: () => paste++,
            more: [MoreItem(Icons.phone, 'Check a phone call', () => call++)],
          ),
        ),
      );
      expect(find.text('Is this a scam?'), findsOneWidget);
      expect(find.text('Check a phone call'), findsNothing); // tucked away
      final button = t.getSize(find.byType(ElevatedButton));
      expect(button.width, greaterThanOrEqualTo(200));
      expect(
        t.getSize(find.text('Paste a message instead')).height,
        greaterThanOrEqualTo(20),
      );

      await t.tap(find.text('Is this a scam?'));
      await t.tap(find.text('Paste a message instead'));
      expect((big, paste), (1, 1));

      await t.tap(find.text('More'));
      await t.pumpAndSettle();
      await t.tap(find.text('Check a phone call'));
      await t.pumpAndSettle();
      expect(call, 1);
      expect(allText(t).toLowerCase(), isNot(contains('safe')));
    });

    testWidgets('the pulse runs, and stops when the phone reduces motion', (
      t,
    ) async {
      await t.pumpWidget(
        MaterialApp(
          home: OneButtonHome(onBigButton: () {}, onPaste: () {}),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      expect(t.hasRunningAnimations, isTrue);

      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: OneButtonHome(onBigButton: () {}, onPaste: () {}),
          ),
        ),
      );
      await t.pumpAndSettle(); // would time out if still pulsing
    });
  });

  group('how to check (the in-app big button)', () {
    testWidgets('one tap sets up the notification button and the tile', (
      t,
    ) async {
      phoneSize(t);
      final api = FakeScreenApi();
      await t.pumpWidget(
        MaterialApp(
          home: HowToCheckScreen(api: api, onPaste: () {}),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Tap "Start"'), findsOneWidget);
      await t.tap(find.text('Set it up for me'));
      await t.pumpAndSettle();
      expect(api.calls, ['setHelper:true', 'addTile']);
      expect(find.textContaining('is in your notifications'), findsOneWidget);
      expect(find.textContaining('Also add'), findsNothing); // tile added

      await t.tap(find.text('Got it, take me back'));
      expect(api.calls.last, 'leave');
    });

    testWidgets('notifications refused: a calm note, no crash', (t) async {
      phoneSize(t);
      final api = _RefusingApi();
      await t.pumpWidget(
        MaterialApp(
          home: HowToCheckScreen(api: api, onPaste: () {}),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Set it up for me'));
      await t.pumpAndSettle();
      expect(find.textContaining('did not let Pausentry'), findsOneWidget);
      expect(api.calls, ['setHelper:true']); // no tile prompt after a "no"
    });

    testWidgets('not Android: explains, offers paste', (t) async {
      phoneSize(t);
      final api = FakeScreenApi(setup: const ScreenSetup());
      var pasted = 0;
      await t.pumpWidget(
        MaterialApp(
          home: HowToCheckScreen(api: api, onPaste: () => pasted++),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('works on Android'), findsOneWidget);
      expect(find.text('Set it up for me'), findsNothing);
      await t.tap(find.text('Paste a message instead'));
      expect(pasted, 1);
    });
  });

  group('verdict after "Check my screen"', () {
    const scamScreen =
        'Messages\nLinkt\nYour toll account has an unpaid balance. Pay '
        'within 24 hours to avoid a late fee: https://linkt-au-pay.help/pay '
        'or call 0491 570 156\nText message';

    Future<FakeScreenApi> open(WidgetTester t, ScreenRead read) async {
      phoneSize(t);
      final api = FakeScreenApi(read: read);
      await t.pumpWidget(
        MaterialApp(
          home: ScreenVerdictScreen(
            engine: Future.value(engine),
            api: api,
            onPaste: () {},
            animate: false,
          ),
        ),
      );
      await settle(t);
      return api;
    }

    testWidgets('scam on screen → STOP from the real engine; nothing from '
        'the screen is shown back', (t) async {
      final api = await open(t, const ScreenRead.words(scamScreen));
      expect(api.calls, ['take']); // asked once
      expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
      expect(find.textContaining('PROTOTYPE'), findsOneWidget);
      final all = allText(t);
      expect(all, isNot(contains('http')));
      expect(all, isNot(contains('linkt-au-pay')));
      expect(all, isNot(contains('0491')));
      expect(RegExp(r'\d{4,}').hasMatch(all), isFalse);
      expect(all.toLowerCase(), isNot(contains('safe')));
    });

    testWidgets('read aloud says engine sentences only', (t) async {
      final api = await open(t, const ScreenRead.words(scamScreen));
      await t.tap(find.text('Read it to me'));
      expect(api.spoken.single, startsWith('STOP. This looks like a scam.'));
      expect(api.spoken.single, isNot(contains('http')));
      expect(api.spoken.single, isNot(contains('0491')));
    });

    testWidgets('"I already replied or paid" → PROTECT steps', (t) async {
      await open(t, const ScreenRead.words(scamScreen));
      await t.tap(find.text('I already replied or paid'));
      await settle(t);
      expect(find.text('I already replied or paid'), findsNothing);
      expect(find.textContaining('1. '), findsOneWidget);
      expect(allText(t).toLowerCase(), isNot(contains('safe')));
    });

    testWidgets('ordinary screen → grey, never "safe"', (t) async {
      await open(
        t,
        const ScreenRead.words('Mum\nSee you at lunch on Sunday. Love, Jo'),
      );
      expect(find.text('STOP. This looks like a scam.'), findsNothing);
      expect(allText(t).toLowerCase(), isNot(contains('safe')));
    });

    testWidgets('Done goes back to the message app', (t) async {
      final api = await open(t, const ScreenRead.words(scamScreen));
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      expect(api.calls.last, 'leave');
    });

    testWidgets('no words → calm explanation and paste instead', (t) async {
      await open(t, const ScreenRead.problem(ScreenProblem.noWords));
      expect(find.text('We could not find any words'), findsOneWidget);
      expect(find.text('Paste a message instead'), findsOneWidget);
      expect(find.textContaining('PROTOTYPE'), findsNothing);
    });

    testWidgets('opened with nothing waiting → tells how to start', (t) async {
      await open(t, const ScreenRead.problem(ScreenProblem.nothing));
      expect(find.text('There is nothing to check yet'), findsOneWidget);
    });
  });

  group('channel data', () {
    test('screen read: words are trimmed and capped; problems mapped', () {
      final long = ScreenRead.fromMap({'text': '  ${'a' * 6000}  '});
      expect(long.text!.length, ScreenRead.maxChars);
      expect(long.problem, isNull);
      expect(
        ScreenRead.fromMap({'text': '   ', 'problem': null}).problem,
        ScreenProblem.noWords,
      );
      expect(
        ScreenRead.fromMap({'problem': 'no_capture'}).problem,
        ScreenProblem.noCapture,
      );
      expect(ScreenRead.fromMap(null).problem, ScreenProblem.nothing);
    });

    test('the "screen" payload opens the screen check and carries no text', () {
      final p = OpenPayload.fromMap({'open': 'screen', 'sharedText': 'x'})!;
      expect(p.isScreen, isTrue);
      expect(p.isShared, isFalse);
      expect(p.sharedText, isNull);
    });

    test('setup: ready once the notification button or tile is there', () {
      expect(const ScreenSetup().ready, isFalse);
      expect(ScreenSetup.fromMap({'helperOn': true}).ready, isTrue);
      expect(ScreenSetup.fromMap({'tileAdded': true}).ready, isTrue);
    });
  });
}

/// The user says no to notifications.
class _RefusingApi extends FakeScreenApi {
  @override
  Future<ScreenSetup> setHelper(bool on) async {
    calls.add('setHelper:$on');
    return setup;
  }
}
