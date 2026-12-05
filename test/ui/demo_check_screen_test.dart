import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/ui/demo_check_screen.dart';

void main() {
  late PausentryEngine engine;
  late List<DemoExample> examples;

  setUpAll(() async {
    engine = await PausentryEngine.load((p) => File(p).readAsString());
    examples = DemoExample.listFromJson(
        File(DemoExample.asset).readAsStringSync());
  });

  String allText(WidgetTester t) => t
      .widgetList<Text>(find.byType(Text))
      .map((w) => w.data ?? '')
      .join('\n');

  // A tall phone-sized window so the whole list (button + card) is built.
  void phoneSize(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
  }

  Future<void> checkIt(WidgetTester t) async {
    await t.tap(find.text('Check this message'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
  }

  testWidgets('bank example → real engine STOP card, labelled, no leaks',
      (t) async {
    phoneSize(t);
    await t.pumpWidget(MaterialApp(
        home: DemoCheckScreen(
            engine: Future.value(engine), examples: examples)));
    expect(find.textContaining('PROTOTYPE'), findsWidgets);
    expect(find.text('What to do'), findsNothing);

    await checkIt(t);
    expect(find.text('PROTOTYPE · demo check'), findsOneWidget);
    expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
    expect(find.text('What to do'), findsOneWidget);

    final all = allText(t);
    expect(all.toLowerCase(), isNot(contains('safe')));
    expect(all, isNot(contains('http')));
    expect(RegExp(r'\d{4,}').hasMatch(all), isFalse);
  });

  testWidgets('toll example: link shown only as [link], never the URL',
      (t) async {
    phoneSize(t);
    await t.pumpWidget(MaterialApp(
        home: DemoCheckScreen(
            engine: Future.value(engine), examples: examples)));
    await t.tap(find.text('Unpaid toll'));
    await t.pumpAndSettle();
    await checkIt(t);

    final all = allText(t);
    expect(all, contains('[link]'));
    expect(all, isNot(contains('http')));
    expect(all, isNot(contains('.help')));
    expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
  });

  testWidgets('ordinary example: grey, no "safe", gentle next step', (t) async {
    phoneSize(t);
    await t.pumpWidget(MaterialApp(
        home: DemoCheckScreen(
            engine: Future.value(engine), examples: examples)));
    await t.tap(find.text('Lunch plans'));
    await t.pumpAndSettle();
    await checkIt(t);

    final all = allText(t);
    expect(all, contains('No strong scam signs'));
    expect(all.toLowerCase(), isNot(contains('safe')));
    expect(all, contains('check with them first'));
  });
}
