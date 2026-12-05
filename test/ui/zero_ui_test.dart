// Set-and-forget experiment: onboarding steps, the status page, and the
// daily summary wording (never "safe", counts only).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/ui/message_checks/message_checks_api.dart';
import 'package:pausentry/ui/message_checks/message_checks_controller.dart';
import 'package:pausentry/ui/zero_ui/daily_summary.dart';
import 'package:pausentry/ui/zero_ui/more_screen.dart';
import 'package:pausentry/ui/zero_ui/status_home.dart';

/// Pretend Android: the test flips what "Android" reports.
class FakeApi implements MessageChecksApi {
  bool access = false;
  bool notify = false;
  bool fullScreen = false;
  bool enabled = false;
  bool paused = false;
  bool summaryOn = true;
  TodayCounts today = const TodayCounts();
  final calls = <String>[];

  MessageCheckStatus get _s => MessageCheckStatus(
    accessGranted: access,
    notificationsAllowed: notify,
    fullScreenAllowed: fullScreen,
    enabled: enabled,
    paused: paused,
    summaryOn: summaryOn,
    today: today,
  );

  @override
  Future<MessageCheckStatus> getStatus() async => _s;
  @override
  Future<OpenPayload?> takeLaunchPayload() async => null;
  @override
  Future<void> openAccessSettings() async => calls.add('access');
  @override
  Future<bool> requestPostNotifications() async {
    calls.add('notify');
    return notify;
  }

  @override
  Future<MessageCheckStatus> setEnabled(bool on) async {
    calls.add('enabled:$on');
    enabled = on;
    return _s;
  }

  @override
  Future<MessageCheckStatus> setPaused(bool p) async {
    calls.add('paused:$p');
    paused = p;
    return _s;
  }

  @override
  Future<MessageCheckStatus> setApps(List<String> apps) async => _s;
  @override
  Future<MessageCheckStatus> setSummary(bool on) async {
    calls.add('summary:$on');
    summaryOn = on;
    return _s;
  }

  @override
  Future<void> showSummaryNow() async => calls.add('summaryNow');
  @override
  Future<void> alertClosed() async {}
  @override
  void setHandlers({
    required void Function() onStateChanged,
    required void Function(OpenPayload payload) onOpen,
  }) {}
}

void main() {
  final copy = DailySummaryCopy.fromJson(
    File(DailySummaryCopy.asset).readAsStringSync(),
  );

  String allText(WidgetTester t) => t
      .widgetList<Text>(find.byType(Text))
      .map((w) => w.data ?? '')
      .join('\n');

  void phoneSize(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
  }

  Future<(FakeApi, MessageChecksController)> pumpHome(
    WidgetTester t, {
    FakeApi? api,
  }) async {
    phoneSize(t);
    final a = api ?? FakeApi();
    final c = MessageChecksController(a);
    await c.refresh();
    await t.pumpWidget(
      MaterialApp(
        home: ZeroUiHome(
          controller: c,
          copy: Future.value(copy),
          onMore: () {},
          onAllowFullScreen: () => a.calls.add('fullscreen'),
        ),
      ),
    );
    await t.pumpAndSettle();
    return (a, c);
  }

  group('daily summary wording', () {
    final cases = [
      for (final checked in [0, 1, 14])
        for (final stop in [0, 1, 2])
          for (final check in [0, 1, 3])
            for (final unreadable in [0, 1, 2])
              TodayCounts(
                checked: checked + stop + check,
                stop: stop,
                check: check,
                unreadable: unreadable,
              ),
    ];

    test('never says "safe", in any combination, on or paused', () {
      for (final t in cases) {
        for (final paused in [false, true]) {
          final (title, body) = copy.summaryFor(t, paused: paused);
          final all = '$title $body ${copy.homeLine(t)} '
              '${copy.homeUnreadable(t) ?? ''}'.toLowerCase();
          expect(all, isNot(contains('safe')), reason: all);
          expect(all, isNot(contains('{n}')), reason: all);
          expect(RegExp(r'https?:|www\.').hasMatch(all), isFalse);
        }
      }
    });

    test('a quiet day says "No strong scam signs"', () {
      final (title, body) = copy.summaryFor(
        const TodayCounts(checked: 14),
        paused: false,
      );
      expect(title, 'Pausentry today');
      expect(body, contains('Today Pausentry checked 14 messages.'));
      expect(body, contains('No strong scam signs'));
      expect(body, contains('check before you pay'));
    });

    test('a day with a warning says how many, and what if you replied', () {
      final (_, body) = copy.summaryFor(
        const TodayCounts(checked: 14, stop: 1),
        paused: false,
      );
      expect(body, contains('1 looked like a scam.'));
      expect(body, contains('Nothing else needed'));
      expect(body, contains('call your bank'));
      expect(body, isNot(contains('No strong scam signs')));
      // Never a phone number in the summary (rule 3).
      expect(RegExp(r'\d{4,}').hasMatch(body), isFalse);
    });

    test('nothing checked, paused, and hidden messages', () {
      expect(
        copy.summaryFor(const TodayCounts(), paused: false).$2,
        contains('No new messages to check today'),
      );
      final (title, body) = copy.summaryFor(
        const TodayCounts(checked: 3),
        paused: true,
      );
      expect(title, 'Pausentry is paused');
      expect(body, contains('Tap Resume'));
      expect(
        copy.summaryFor(const TodayCounts(unreadable: 2), paused: false).$2,
        contains('2 messages were hidden'),
      );
    });

    test('Home line reads like the brief', () {
      expect(
        copy.homeLine(const TodayCounts(checked: 14, stop: 1)),
        'Today: 14 messages checked · 1 warning',
      );
      expect(
        copy.homeLine(const TodayCounts()),
        'Today: no messages checked yet · no warnings',
      );
      expect(
        copy.homeLine(const TodayCounts(checked: 1, stop: 1, check: 1)),
        'Today: 1 message checked · 2 warnings',
      );
    });

    test('counts from Android: only whole numbers, junk ignored', () {
      final t = TodayCounts.fromMap({
        'checked': 5,
        'stop': -2,
        'check': 'x',
        'text': 'Pay now',
      });
      expect(t.checked, 5);
      expect(t.stop, 0);
      expect(t.check, 0);
    });
  });

  group('onboarding', () {
    testWidgets('one screen, one big button', (t) async {
      final (api, _) = await pumpHome(t);
      expect(find.text('Turn on Pausentry'), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      final size = t.getSize(find.byType(FilledButton));
      expect(size.height, greaterThanOrEqualTo(56));
      await t.tap(find.text('Turn on Pausentry'));
      await t.pumpAndSettle();
      expect(api.calls, contains('enabled:true'));
      expect(find.text('Three quick steps'), findsOneWidget);
      expect(find.text('Allow warnings'), findsOneWidget);
    });

    testWidgets('steps tick off one by one as Android reports them',
        (t) async {
      final (api, c) = await pumpHome(t);
      await t.tap(find.text('Turn on Pausentry'));
      await t.pumpAndSettle();

      // Step 1: notifications.
      api.notify = true;
      await t.tap(find.text('Allow warnings'));
      await t.pumpAndSettle();
      expect(api.calls, contains('notify'));
      expect(find.bySemanticsLabel(RegExp('^Step 1, Done')), findsOneWidget);
      expect(find.text('Open Settings'), findsOneWidget);

      // Step 2: Notification access, granted in Settings, then Back.
      await t.tap(find.text('Open Settings'));
      expect(api.calls, contains('access'));
      api.access = true;
      await c.refresh(); // what onResume does
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('^Step 2, Done')), findsOneWidget);

      // Step 3: optional, can be skipped.
      expect(find.text('Allow big warnings'), findsOneWidget);
      await t.tap(find.text('Skip'));
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('^Step 3, Skipped')), findsOneWidget);
      expect(find.text('All set'), findsOneWidget);

      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      expect(find.text('Pausentry is checking your messages'), findsOneWidget);
    });

    testWidgets('missing access later brings the steps back', (t) async {
      final api = FakeApi()
        ..enabled = true
        ..notify = true
        ..access = false;
      await pumpHome(t, api: api);
      expect(find.bySemanticsLabel(RegExp('^Step 1, Done')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Step 2, Do this now')), findsOneWidget);
    });
  });

  group('status page', () {
    FakeApi ready() => FakeApi()
      ..enabled = true
      ..notify = true
      ..access = true
      ..fullScreen = true
      ..today = const TodayCounts(checked: 14, stop: 1, unreadable: 1);

    testWidgets('calm status, counts, no "safe", no green', (t) async {
      await pumpHome(t, api: ready());
      final all = allText(t);
      expect(all, contains('Pausentry is checking your messages'));
      expect(all, contains('Today: 14 messages checked · 1 warning'));
      expect(all, contains('1 message was hidden'));
      expect(all, contains('Trial version'));
      expect(all.toLowerCase(), isNot(contains('safe')));
      for (final box in t.widgetList<Container>(find.byType(Container))) {
        final d = box.decoration;
        if (d is BoxDecoration && d.color != null) {
          final c = d.color!;
          final greenish = c.g > c.r + 0.15 && c.g > c.b + 0.15;
          expect(greenish, isFalse, reason: '$c');
        }
      }
    });

    testWidgets('one big Pause / Resume toggle', (t) async {
      final (api, _) = await pumpHome(t, api: ready());
      final pause = find.text('Pause checking');
      expect(pause, findsOneWidget);
      expect(
        t.getSize(find.byType(OutlinedButton).first).height,
        greaterThanOrEqualTo(56),
      );
      await t.tap(pause);
      await t.pumpAndSettle();
      expect(api.calls, contains('paused:true'));
      expect(find.text('Pausentry is paused'), findsOneWidget);
      await t.tap(find.text('Resume checking'));
      await t.pumpAndSettle();
      expect(api.calls, contains('paused:false'));
      expect(find.text('Pausentry is checking your messages'), findsOneWidget);
    });

    testWidgets('evening summary can be turned off', (t) async {
      final (api, _) = await pumpHome(t, api: ready());
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      expect(api.calls, contains('summary:false'));
      expect(t.widget<Switch>(find.byType(Switch)).value, isFalse);
    });

    testWidgets('body text is at least 20', (t) async {
      await pumpHome(t, api: ready());
      for (final w in t.widgetList<Text>(find.byType(Text))) {
        final size = w.style?.fontSize;
        if (size != null) {
          expect(size, greaterThanOrEqualTo(20), reason: w.data);
        }
      }
    });
  });

  testWidgets('More holds everything else, and Turn off', (t) async {
    phoneSize(t);
    final api = FakeApi()
      ..enabled = true
      ..notify = true
      ..access = true;
    final c = MessageChecksController(api);
    await c.refresh();
    var pasted = 0;
    await t.pumpWidget(
      MaterialApp(
        home: MoreScreen(
          controller: c,
          onCheckMessage: () => pasted++,
          onCheckCall: () {},
          onTryExample: () {},
          onAppsAndPrivacy: () {},
          onAllowFullScreen: () {},
        ),
      ),
    );
    expect(find.text('Check a message yourself'), findsOneWidget);
    expect(find.text('Check a phone call'), findsOneWidget);
    expect(find.text('Allow big warnings'), findsOneWidget);
    await t.tap(find.text('Check a message yourself'));
    expect(pasted, 1);
    await t.tap(find.text('Show the evening summary now'));
    expect(api.calls, contains('summaryNow'));
    expect(find.text('Turn off Pausentry'), findsOneWidget);
  });
}
