import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/engine/engine.dart';
import 'package:pausentry/ui/demo_check_screen.dart';

void main() {
  testWidgets('demo: example → Check → real engine card, labelled, no leaks',
      (t) async {
    final engine = await t.runAsync(
        () => PausentryEngine.load((p) => File(p).readAsString()));
    await t.pumpWidget(MaterialApp(
        home: DemoCheckScreen(engine: Future.value(engine!))));

    expect(find.textContaining('PROTOTYPE'), findsWidgets);
    expect(find.text('What to do'), findsNothing);

    await t.ensureVisible(find.text('Check this message'));
    await t.tap(find.text('Check this message'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();

    expect(find.text('PROTOTYPE · demo check'), findsOneWidget);
    expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
    expect(find.text('What to do'), findsOneWidget);

    // No "safe", no link, no long digit runs anywhere on screen.
    final all = t
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data ?? '')
        .join('\n');
    expect(all.toLowerCase(), isNot(contains('safe')));
    expect(all, isNot(contains('http')));
    expect(RegExp(r'\d{4,}').hasMatch(all), isFalse);
  });
}
