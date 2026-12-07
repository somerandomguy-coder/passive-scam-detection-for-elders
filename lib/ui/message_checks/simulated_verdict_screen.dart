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

  /// Shown when the user says they already replied or paid.
  final String actedHeadline;
  final List<String> actedSteps;
  const DemoRuleBook(
    this.rules, {
    this.actedHeadline = _actedHeadline,
    this.actedSteps = _actedSteps,
  });

  static const _actedHeadline = 'Act now. You can still protect yourself.';
  static const _actedSteps = [
    'If you gave bank details or paid, call your bank now. Use the number on '
        'your card or in your banking app.',
    'Tell someone you trust. This happens to many people. It is not your fault.',
  ];

  factory DemoRuleBook.fromJson(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    final acted = j['already_acted'] as Map<String, dynamic>?;
    final steps = [
      for (final s in (acted?['steps'] as List?) ?? const []) '$s',
    ];
    return DemoRuleBook(
      {
        for (final r in (j['rules'] as List).cast<Map<String, dynamic>>())
          r['id'] as String: DemoRule(
            r['id'] as String,
            r['band'] as String,
            r['plain'] as String,
            r['action'] as String,
          ),
      },
      actedHeadline: (acted?['headline'] as String?) ?? _actedHeadline,
      actedSteps: steps.isEmpty ? _actedSteps : steps,
    );
  }

  static const asset = 'assets/data/demo/message_check_rules.json';
}

class SimulatedVerdictScreen extends StatelessWidget {
  final OpenPayload payload;
  final DemoRuleBook rules;

  /// Opens the paste check, to check the full message with the real engine.
  final VoidCallback? onCheckFully;

  /// Where the check ran, for the labels ("this device" in the web demo).
  final String device;
  const SimulatedVerdictScreen({
    super.key,
    required this.payload,
    required this.rules,
    this.onCheckFully,
    this.device = 'this phone',
  });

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
    // "I already replied or paid" → PROTECT (consequence beats wording).
    if (payload.acted) band = maxBand(band, Band.protect);
    // Checked by the real engine in the background: show its sentences.
    // Otherwise (engine unavailable) the demo rules' sentences.
    final engine = payload.fromEngine;
    final headline = payload.acted
        ? (engine ? payload.actedHeadline : null) ?? rules.actedHeadline
        : engine
        ? payload.headline!
        : band.severity >= Band.stop.severity
        ? 'STOP. This looks like a scam.'
        : 'CHECK before you do anything.';
    final reasons = engine ? payload.reasons : [for (final r in hits) r.plain];
    final actedSteps = engine && payload.actedSteps.isNotEmpty
        ? payload.actedSteps
        : rules.actedSteps;
    final style = BandStyle.of(band);
    final fill = style.fill, border = style.border;
    const ink = kInk;
    const body = TextStyle(fontSize: 20, height: 1.4, color: ink);
    final action =
        (engine ? payload.action : (hits.isEmpty ? null : hits.first.action)) ??
        'Check it yourself using a number or app you already know.';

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
                  Text(
                    engine
                        ? 'PROTOTYPE · checked on $device'
                        : 'SIMULATED CHECK · demo rules',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: border,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    headline,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'About a new message in ${payload.appLabel ?? 'a messaging app'}.',
                    style: body,
                  ),
                  const SizedBox(height: 12),
                  for (final r in reasons.take(3))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('• $r', style: body),
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'What to do',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (payload.acted)
                    for (final (i, step) in actedSteps.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('${i + 1}. $step', style: body),
                      )
                  else
                    Text(action, style: body),
                ],
              ),
            ),
            if (onCheckFully != null) ...[
              const SizedBox(height: 16),
              SizedBox(
                height: 56,
                child: OutlinedButton(
                  onPressed: onCheckFully,
                  child: const Text(
                    'Paste the message for a full check',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              engine
                  ? 'This is a trial feature. Pausentry checked the message on '
                        '$device with its rules. It did not save the message.'
                  : 'This is a trial feature. The result comes from simple demo '
                        'rules, not a full check. Pausentry did not save the message.',
              style: const TextStyle(fontSize: 18, height: 1.4, color: ink),
            ),
          ],
        ),
      ),
    );
  }
}
