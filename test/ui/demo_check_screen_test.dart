import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pausentry/main.dart';

void main() {
  testWidgets('demo: example message → Check → labelled STOP card', (t) async {
    await t.pumpWidget(const PausentryApp());
    await t.tap(find.text('Try a demo message'));
    await t.pumpAndSettle();

    expect(find.textContaining('DEMO'), findsWidgets);
    expect(find.textContaining('STOP'), findsNothing);

    await t.ensureVisible(find.text('Check this message'));
    await t.tap(find.text('Check this message'));
    await t.pumpAndSettle();

    expect(find.text('DEMO RESULT · simulated check'), findsOneWidget);
    expect(find.text('STOP. This looks like a scam.'), findsOneWidget);
    expect(find.textContaining('Open your bank app yourself'), findsOneWidget);

    // No "safe", no message-supplied link or phone number anywhere.
    final all = t
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data ?? '')
        .join('\n');
    expect(all.toLowerCase(), isNot(contains('safe')));
    expect(all, isNot(contains('http')));
    expect(RegExp(r'\d{3,}').hasMatch(all), isFalse);
  });
}
