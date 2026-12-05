// UX experiment "A friend in a bubble": the bubble panel and its logic, with
// fake platform channels. Safety checks: no "safe", no green, no message
// text, the band only goes up, big text and tap targets.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/background_check.dart';
import 'package:pausentry/chat/templates.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/engine/models.dart';
import 'package:pausentry/ui/bubble/bubble_api.dart';
import 'package:pausentry/ui/bubble/bubble_chat_screen.dart';
import 'package:pausentry/ui/bubble/bubble_conversation.dart';
import 'package:pausentry/ui/message_checks/message_checks_api.dart';
import 'package:pausentry/ui/message_checks/message_checks_controller.dart';
import 'package:pausentry/ui/message_checks/message_checks_screen.dart';

class FakeBubbleApi implements BubbleApi {
  BubbleContent? content;
  final spoken = <String>[];
  int stops = 0;
  int dones = 0;
  final opened = <bool>[];
  void Function()? speechDone;
  void Function(BubbleContent?)? onContent;

  FakeBubbleApi(this.content);

  @override
  Future<BubbleContent?> getContent() async => content;
  @override
  Future<void> speak(String text) async => spoken.add(text);
  @override
  Future<void> stopSpeaking() async => stops++;
  @override
  Future<void> openFullCheck({required bool acted}) async => opened.add(acted);
  @override
  Future<void> done() async => dones++;
  @override
  void setHandlers({
    required void Function(BubbleContent? content) onContent,
    required void Function() onSpeechDone,
  }) {
    this.onContent = onContent;
    speechDone = onSpeechDone;
  }
}

class FakeChecksApi implements MessageChecksApi {
  MessageCheckStatus status;
  int bubbleSettings = 0;
  int practice = 0;
  FakeChecksApi(this.status);

  @override
  Future<MessageCheckStatus> getStatus() async => status;
  @override
  Future<OpenPayload?> takeLaunchPayload() async => null;
  @override
  Future<void> openAccessSettings() async {}
  @override
  Future<bool> requestPostNotifications() async => true;
  @override
  Future<MessageCheckStatus> setEnabled(bool on) async => status;
  @override
  Future<MessageCheckStatus> setPaused(bool paused) async => status;
  @override
  Future<MessageCheckStatus> setApps(List<String> apps) async => status;
  @override
  Future<void> alertClosed() async {}
  @override
  Future<void> openBubbleSettings() async => bubbleSettings++;
  @override
  Future<bool> showPracticeBubble() async {
    practice++;
    return true;
  }

  @override
  void setHandlers({
    required void Function() onStateChanged,
    required void Function(OpenPayload payload) onOpen,
  }) {}
}

const _stopMap = {
  'open': 'alert',
  'band': 'STOP',
  'appLabel': 'Messenger',
  'headline': 'STOP. This looks like a scam.',
  'reasons': [
    'It asks you to pay a toll through a link.',
    'It says you must act within 24 hours.',
  ],
  'action': 'Do not tap the link. Check your toll account in the Linkt app.',
  'actedHeadline': "Let's protect you now.",
  'actedSteps': [
    'Call your bank now. Use the number on your card.',
    'Tell someone you trust. It is not your fault.',
  ],
};

void main() {
  final templates = Templates.fromYaml(
    File('assets/data/templates/en-AU.yaml').readAsStringSync(),
  );
  BubbleContent stop([Map<String, Object?> extra = const {}]) =>
      BubbleContent.fromMap({..._stopMap, ...extra})!;

  String allText(WidgetTester t) => t
      .widgetList<Text>(find.byType(Text))
      .map((w) => w.data ?? '')
      .join('\n');

  group('BubbleContent', () {
    test('a real engine warning, a practice, or nothing', () {
      expect(stop().practice, isFalse);
      expect(stop().alert!.headline, 'STOP. This looks like a scam.');
      expect(BubbleContent.fromMap({'practice': true})!.practice, isTrue);
      // No engine sentences (token missing on Android) → nothing shown.
      expect(BubbleContent.fromMap({'open': 'alert', 'band': 'STOP'}), isNull);
      expect(BubbleContent.fromMap(null), isNull);
      expect(BubbleContent.fromMap('x'), isNull);
    });

    test('ignores stray message text', () {
      final c = stop({'text': 'Pay now at evil.example'});
      final chat = BubbleConversation(c, templates);
      chat.reply(BubbleReply.why);
      final said = chat.lines.map((l) => l.spoken).join(' ');
      expect(said, isNot(contains('evil.example')));
    });
  });

  group('BubbleConversation', () {
    test('opens with one headline, one reason, one thing to do', () {
      final chat = BubbleConversation(stop(), templates);
      expect(chat.lines, hasLength(1));
      final first = chat.lines.single;
      expect(first.title, 'STOP. This looks like a scam.');
      expect(first.paragraphs, [
        'About a new message in Messenger.',
        'Why: It asks you to pay a toll through a link.',
        'What to do: Do not tap the link. Check your toll account in the Linkt app.',
      ]);
      expect(chat.band, Band.stop);
      expect(chat.replies, BubbleReply.values);
    });

    test('"Why?" gives every reason and the action, from templates', () {
      final chat = BubbleConversation(stop(), templates)
        ..reply(BubbleReply.why);
      expect(chat.lines[1].fromYou, isTrue);
      final answer = chat.lines.last.spoken;
      expect(answer, contains('Here is what we found'));
      expect(answer, contains('within 24 hours'));
      expect(answer, contains('Linkt app'));
      expect(chat.replies, isNot(contains(BubbleReply.why)));
    });

    test('"I already replied or paid" raises to PROTECT with steps', () {
      final chat = BubbleConversation(stop(), templates)
        ..reply(BubbleReply.alreadyReplied);
      expect(chat.band, Band.protect);
      expect(chat.acted, isTrue);
      final last = chat.lines.last;
      expect(last.title, "Let's protect you now.");
      expect(last.steps.first, contains('Call your bank now'));
      expect(last.spoken, contains('Step 1.'));
      expect(last.spoken, contains("It's good you told me"));
      // "Could it be real?" no longer offered once they acted.
      expect(chat.replies, [BubbleReply.why]);
      // Asking "Why?" afterwards never lowers the band.
      chat.reply(BubbleReply.why);
      expect(chat.band, Band.protect);
      expect(chat.lines.last.band, Band.protect);
    });

    test('a CHECK warning says it cannot be sure', () {
      final chat = BubbleConversation(
        stop({'band': 'CHECK', 'headline': 'CHECK before you do anything.'}),
        templates,
      )..reply(BubbleReply.couldBeReal);
      expect(chat.band, Band.check);
      expect(chat.lines.last.spoken, contains('It might be'));
    });

    test('unknown band never goes below CHECK', () {
      final chat = BubbleConversation(stop({'band': 'WHATEVER'}), templates);
      expect(chat.band.severity, greaterThanOrEqualTo(Band.check.severity));
    });

    test('practice: no verdict and no reply chips', () {
      final chat = BubbleConversation(
        const BubbleContent.practice(),
        templates,
      );
      expect(chat.replies, isEmpty);
      expect(chat.lines.single.band, isNull);
      expect(chat.lines.single.spoken, contains('This is a practice'));
    });

    test('never says "safe", whatever is tapped', () {
      for (final band in ['NO_STRONG_SIGNS', 'CHECK', 'STOP', 'PROTECT']) {
        final chat = BubbleConversation(stop({'band': band}), templates);
        for (final r in BubbleReply.values) {
          chat.reply(r);
        }
        final said = chat.lines.map((l) => l.spoken).join(' ').toLowerCase();
        expect(said, isNot(contains('safe')), reason: band);
      }
    });

    test('with the real engine: no link or number from the message', () async {
      final engine = await PausentryEngine.load((p) => File(p).readAsString());
      const text =
          'Linkt: Your toll account has an unpaid balance. Pay within 24 '
          'hours to avoid a late fee: https://linkt-au-pay.help/pay or call '
          '0400 123 456';
      final summary = await checkForAlert(engine, text, Channel.sms);
      final content = BubbleContent.fromMap({
        ...summary,
        'open': 'alert',
        'appLabel': 'Messages',
      })!;
      final chat = BubbleConversation(content, templates);
      for (final r in BubbleReply.values) {
        chat.reply(r);
      }
      final said = chat.lines.map((l) => l.spoken).join(' ');
      expect(chat.band.severity, greaterThanOrEqualTo(Band.stop.severity));
      expect(said, isNot(contains('linkt-au-pay')));
      expect(said, isNot(contains('http')));
      expect(said, isNot(contains('0400')));
      expect(said.toLowerCase(), isNot(contains('safe')));
    });
  });

  group('BubbleChatScreen', () {
    Future<FakeBubbleApi> open(WidgetTester t, BubbleContent? c) async {
      t.view.physicalSize = const Size(1080, 4000);
      t.view.devicePixelRatio = 2.75;
      addTearDown(t.view.reset);
      final api = FakeBubbleApi(c);
      await t.pumpWidget(
        BubbleApp(api: api, templates: Future.value(templates)),
      );
      await t.pumpAndSettle();
      return api;
    }

    testWidgets('shows the warning, answers a chip, reads aloud', (t) async {
      final api = await open(t, stop());
      expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
      expect(find.text('Trial · checked on this phone'), findsOneWidget);

      await t.tap(find.text('Why?'));
      await t.pumpAndSettle();
      expect(find.textContaining('Here is what we found'), findsOneWidget);
      expect(find.text('Why?'), findsOneWidget); // now your line, not a chip

      await t.tap(find.text('Read aloud'));
      await t.pump();
      expect(api.spoken.single, contains('Here is what we found'));
      expect(find.text('Stop'), findsOneWidget);
      api.speechDone!();
      await t.pump();
      expect(find.text('Read aloud'), findsOneWidget);
    });

    testWidgets('"I already replied or paid" then Open Pausentry', (t) async {
      final api = await open(t, stop());
      await t.tap(find.text('I already replied or paid'));
      await t.pumpAndSettle();
      expect(find.textContaining('Call your bank now'), findsOneWidget);
      await t.tap(find.text('Open Pausentry'));
      await t.pump();
      expect(api.opened, [true]);
    });

    testWidgets('"Got it" removes the bubble', (t) async {
      final api = await open(t, stop());
      await t.tap(find.text('Got it'));
      await t.pump();
      expect(api.dones, 1);
    });

    testWidgets('a new warning replaces the old one', (t) async {
      final api = await open(t, const BubbleContent.practice());
      expect(find.text("Hi, I'm Pausentry."), findsOneWidget);
      api.onContent!(stop());
      await t.pumpAndSettle();
      expect(find.text("Hi, I'm Pausentry."), findsNothing);
      expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
    });

    testWidgets('no valid warning: points to the app, shows nothing else', (
      t,
    ) async {
      await open(t, null);
      expect(find.text('Open Pausentry to see this warning.'), findsOneWidget);
      expect(find.text('Why?'), findsNothing);
    });

    testWidgets('big text, big tap targets, no "safe", no green', (t) async {
      await open(t, stop());
      for (final r in BubbleReply.values) {
        if (find.text(r.label).evaluate().isNotEmpty) {
          await t.tap(find.text(r.label));
          await t.pumpAndSettle();
        }
      }
      expect(allText(t).toLowerCase(), isNot(contains('safe')));
      for (final w in t.widgetList<Text>(find.byType(Text))) {
        final size = w.style?.fontSize;
        if (size != null && w.data != 'Trial · checked on this phone') {
          expect(size, greaterThanOrEqualTo(20), reason: w.data);
        }
      }
      for (final b in [
        ...t.widgetList(find.byType(OutlinedButton)),
        ...t.widgetList(find.byType(FilledButton)),
        ...t.widgetList(find.byType(TextButton)),
      ]) {
        final size = t.getSize(find.byWidget(b));
        expect(size.height, greaterThanOrEqualTo(56));
      }
      for (final box in t.widgetList<Container>(find.byType(Container))) {
        final d = box.decoration;
        if (d is BoxDecoration && d.color != null) {
          final c = d.color!;
          // Never green: green clearly above red and blue.
          final g = (c.g * 255).round(), r = (c.r * 255).round();
          final b = (c.b * 255).round();
          expect(g > r + 30 && g > b + 30, isFalse, reason: '$c');
        }
      }
    });
  });

  group('Message checks: bubble setting', () {
    Future<FakeChecksApi> open(WidgetTester t, {required bool allowed}) async {
      t.view.physicalSize = const Size(1080, 9000);
      t.view.devicePixelRatio = 2.75;
      addTearDown(t.view.reset);
      final api = FakeChecksApi(
        MessageCheckStatus(
          enabled: true,
          accessGranted: true,
          notificationsAllowed: true,
          fullScreenAllowed: true,
          bubblesSupported: true,
          bubblesAllowed: allowed,
        ),
      );
      final c = MessageChecksController(api);
      await c.refresh();
      await t.pumpWidget(
        MaterialApp(home: MessageChecksScreen(controller: c)),
      );
      return api;
    }

    testWidgets('not allowed: one tap to the setting, and a practice', (
      t,
    ) async {
      final api = await open(t, allowed: false);
      expect(find.text('Get warnings in a bubble'), findsOneWidget);
      expect(find.textContaining('Floating notifications'), findsOneWidget);
      await t.tap(find.text('Allow bubbles'));
      await t.pump();
      expect(api.bubbleSettings, 1);
      await t.tap(find.text('Show me a practice bubble'));
      await t.pumpAndSettle();
      expect(api.practice, 1);
      expect(find.textContaining('Look for the round'), findsOneWidget);
    });

    testWidgets('allowed: says so, no settings button', (t) async {
      await open(t, allowed: true);
      expect(find.text('Warnings come in a bubble'), findsOneWidget);
      expect(find.text('Allow bubbles'), findsNothing);
    });

    test('status reads the bubble flags', () {
      final s = MessageCheckStatus.fromMap({
        'bubblesSupported': true,
        'bubblesAllowed': true,
      });
      expect(s.bubblesSupported, isTrue);
      expect(s.bubblesAllowed, isTrue);
      expect(MessageCheckStatus.fromMap({}).bubblesAllowed, isFalse);
    });
  });
}
