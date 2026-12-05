// Message checks proof of concept: the verdict a warning notification opens.
// Band, reasons and action come ONLY from the deterministic demo rules
// (assets/data/demo/message_check_rules.json). No LLM involved, and the
// message text itself is never received or shown.
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../engine/models.dart';
import '../band_style.dart';
import 'message_checks_api.dart';

class DemoRule {
  final String id;
  final String band;
  final String plain;
  final String action;
  const DemoRule(this.id, this.band, this.plain, this.action);
}

class DemoRuleBook {
  final Map<String, DemoRule> rules;
  const DemoRuleBook(this.rules);

  factory DemoRuleBook.fromJson(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    return DemoRuleBook({
      for (final r in (j['rules'] as List).cast<Map<String, dynamic>>())
        r['id'] as String: DemoRule(r['id'] as String, r['band'] as String,
            r['plain'] as String, r['action'] as String),
    });
  }

  static const asset = 'assets/data/demo/message_check_rules.json';
}

class SimulatedVerdictScreen extends StatelessWidget {
  final OpenPayload payload;
  final DemoRuleBook rules;
  const SimulatedVerdictScreen(
      {super.key, required this.payload, required this.rules});

  @override
  Widget build(BuildContext context) {
    final hits = [
      for (final id in payload.ruleIds)
        if (rules.rules[id] != null) rules.rules[id]!,
    ];
    // Band = highest band of the matched rules (never lowered, never green).
    var band = BandStyle.bandFromWire(payload.band);
    for (final r in hits) {
      band = maxBand(band, BandStyle.bandFromWire(r.band));
    }
    final headline = band.severity >= Band.stop.severity
        ? 'STOP. This looks like a scam.'
        : 'CHECK before you do anything.';
    final style = BandStyle.of(band);
    final fill = style.fill, border = style.border;
    const ink = Color(0xFF1A1A1A);
    const body = TextStyle(fontSize: 20, height: 1.4, color: ink);
    final action = hits.isEmpty
        ? 'Check it yourself using a number or app you already know.'
        : hits.first.action;

    return Scaffold(
      appBar: AppBar(title: const Text('Message check')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: fill,
                border: Border.all(color: border, width: 3),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SIMULATED CHECK · demo rules',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700, color: border)),
                  const SizedBox(height: 8),
                  Text(headline,
                      style: const TextStyle(
                          fontSize: 28, fontWeight: FontWeight.w800, color: ink)),
                  const SizedBox(height: 8),
                  Text(
                      'About a new message in ${payload.appLabel ?? 'a messaging app'}.',
                      style: body),
                  const SizedBox(height: 12),
                  for (final r in hits.take(3)) Text('• ${r.plain}', style: body),
                  const SizedBox(height: 16),
                  const Text('What to do',
                      style: TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w700, color: ink)),
                  const SizedBox(height: 4),
                  Text(action, style: body),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'This is a trial feature. The result comes from simple demo '
              'rules, not a full check. Pausentry did not save the message.',
              style: TextStyle(fontSize: 18, height: 1.4, color: ink),
            ),
          ],
        ),
      ),
    );
  }
}
