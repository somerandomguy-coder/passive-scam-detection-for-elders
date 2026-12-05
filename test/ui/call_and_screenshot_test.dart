import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/ui/call_check_screen.dart';
import 'package:pausentry/ui/inputs_api.dart';
import 'package:pausentry/ui/message_checks/message_checks_api.dart';
import 'package:pausentry/ui/paste_check_screen.dart';

/// Stands in for the phone: speech says [words]; a screenshot reads [ocr].
class FakeInputs implements InputsApi {
  String words;
  String? ocr;
  bool ocrFails;
  bool speech;
  int stops = 0, cancels = 0;
  FakeInputs({
    this.words = '',
    this.ocr,
    this.ocrFails = false,
    this.speech = true,
  });

  @override
  Future<String?> readScreenshot() async {
    if (ocrFails) throw PlatformException(code: 'ocr_failed');
    return ocr;
  }

  @override
  Future<bool> speechAvailable() async => speech;
  @override
  Future<void> startListening(void Function(SpeechEvent) onEvent) async {
    onEvent(const SpeechListening());
    onEvent(SpeechWords(words, done: false));
    onEvent(SpeechWords(words, done: true));
  }

  @override
  Future<void> stopListening() async => stops++;
  @override
  Future<void> cancelListening() async => cancels++;
  @override
  Future<bool> canFullScreen() async => true;
  @override
  Future<void> openFullScreenSettings() async {}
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

  group('call check', () {
    testWidgets('pause script first; spoken words → STOP; no call audio talk', (
      t,
    ) async {
      phoneSize(t);
      final inputs = FakeInputs(
        words:
            'A man said he was from my bank and wants me to move my '
            'money to a safe account today',
      );
      await t.pumpWidget(
        MaterialApp(
          home: CallCheckScreen(engine: Future.value(engine), inputs: inputs),
        ),
      );
      await settle(t);
      expect(find.textContaining("I'll call you back"), findsOneWidget);
      expect(
        find.textContaining('We never listen to the call'),
        findsOneWidget,
      );

      await t.tap(find.text('Talk'));
      await settle(t);
      expect(find.textContaining('safe account today'), findsOneWidget);

      await t.tap(find.text('Check this call'));
      await settle(t);
      expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
      expect(find.text('PROTOTYPE · on-device check'), findsOneWidget);
    });

    testWidgets('"I already paid" → PROTECT with numbered steps', (t) async {
      phoneSize(t);
      await t.pumpWidget(
        MaterialApp(
          home: CallCheckScreen(
            engine: Future.value(engine),
            inputs: FakeInputs(speech: false),
          ),
        ),
      );
      await settle(t);
      expect(find.text('Talk'), findsNothing); // no on-device speech: type
      await t.enterText(
        find.byType(TextField),
        'They said they were from the tax office and I paid with gift cards',
      );
      await t.tap(find.byType(Checkbox));
      await t.pump();
      await t.tap(find.text('Check this call'));
      await settle(t);
      final all = allText(t);
      expect(all, contains("Let's protect you now."));
      expect(all, contains('1. '));
      expect(all, contains('2. '));
      expect(all.toLowerCase(), isNot(contains('safe')));
      expect(RegExp(r'\d{4,}').hasMatch(all), isFalse);
    });

    testWidgets('leaving the screen stops the microphone', (t) async {
      final inputs = FakeInputs();
      await t.pumpWidget(
        MaterialApp(
          home: CallCheckScreen(engine: Future.value(engine), inputs: inputs),
        ),
      );
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      expect(inputs.cancels, 1);
    });
  });

  group('screenshot', () {
    testWidgets('text read from a screenshot fills the box, then STOP', (
      t,
    ) async {
      phoneSize(t);
      await t.pumpWidget(
        MaterialApp(
          home: PasteCheckScreen(
            engine: Future.value(engine),
            inputs: FakeInputs(
              ocr:
                  'Linkt: Your toll account has an unpaid balance. Pay '
                  'within 24 hours to avoid a late fee: '
                  'https://linkt-au-pay.help/pay',
            ),
          ),
        ),
      );
      await t.tap(find.text('Read a screenshot'));
      await settle(t);
      expect(find.textContaining('unpaid balance'), findsOneWidget);
      await t.tap(find.text('Check this message'));
      await settle(t);
      expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
    });

    testWidgets('unreadable picture → plain note, no crash', (t) async {
      phoneSize(t);
      await t.pumpWidget(
        MaterialApp(
          home: PasteCheckScreen(
            engine: Future.value(engine),
            inputs: FakeInputs(ocrFails: true),
          ),
        ),
      );
      await t.tap(find.text('Read a screenshot'));
      await settle(t);
      expect(find.textContaining("couldn't read that picture"), findsOneWidget);
    });

    testWidgets('no inputs (desktop) → no screenshot button', (t) async {
      await t.pumpWidget(
        MaterialApp(home: PasteCheckScreen(engine: Future.value(engine))),
      );
      expect(find.text('Read a screenshot'), findsNothing);
    });
  });

  test('status reads fullScreenAllowed', () {
    expect(
      MessageCheckStatus.fromMap({'fullScreenAllowed': true}).fullScreenAllowed,
      isTrue,
    );
    expect(MessageCheckStatus.fromMap({}).fullScreenAllowed, isFalse);
  });
}
