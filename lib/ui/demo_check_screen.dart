// DEMO / PROTOTYPE. Owner of lib/ui: Builder C (karlie). Wired by nam for
// the demo sprint; C's real screens replace this.
//
// A preloaded example message → tap "Check this message" → the REAL
// deterministic engine (rules + offline facts, no LLM, no network) → a card
// with headline, reasons and one next step. The example contains no link or
// phone number, and the card shows only engine/template sentences.
import 'package:flutter/material.dart';

import '../engine/engine.dart';
import '../engine/models.dart';

const demoText = 'ANZ: We noticed a sign-in from a new device. Reply with your '
    'login ID and password within 30 minutes or your account will be closed.';

class DemoCheckScreen extends StatefulWidget {
  /// The loaded engine (PausentryEngine.load). Created by the caller.
  final Future<PausentryEngine> engine;
  const DemoCheckScreen({super.key, required this.engine});

  @override
  State<DemoCheckScreen> createState() => _DemoCheckScreenState();
}

class _DemoCheckScreenState extends State<DemoCheckScreen> {
  Verdict? _verdict;
  bool _checking = false;

  static const _ink = Color(0xFF1A1A1A);

  Future<void> _check() async {
    setState(() => _checking = true);
    Verdict v;
    try {
      final engine = await widget.engine;
      v = await engine.check(const CheckInput(
          modality: Modality.text, channel: Channel.sms, text: demoText));
    } catch (_) {
      // Never lower on error: show a cautious CHECK.
      v = await PausentryEngine().check(const CheckInput(
          modality: Modality.text, channel: Channel.sms, text: demoText));
    }
    if (!mounted) return;
    setState(() {
      _verdict = v;
      _checking = false;
    });
  }

  // Band colours: grey / amber / orange / red. Never green. Dark text on a
  // light fill for WCAG AA contrast.
  static (Color fill, Color border) _colours(Band b) => switch (b) {
        Band.noStrongSigns => (const Color(0xFFEDEDED), const Color(0xFF555555)),
        Band.check => (const Color(0xFFFFF4D6), const Color(0xFF8A6100)),
        Band.stop => (const Color(0xFFFFE8D6), const Color(0xFFB34700)),
        Band.protect => (const Color(0xFFFDE2E2), const Color(0xFFB00020)),
      };

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(fontSize: 20, height: 1.4, color: _ink);
    final v = _verdict;
    return Scaffold(
      appBar: AppBar(title: const Text('Demo check')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _DemoBanner(),
            const SizedBox(height: 20),
            const Text('Example message',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('From: ANZ Alerts\n\n$demoText', style: body),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 64, // tap target ≥ 56dp
              child: FilledButton(
                onPressed: _checking ? null : _check,
                child: Text(_checking ? 'Checking…' : 'Check this message',
                    style: const TextStyle(fontSize: 22)),
              ),
            ),
            if (v != null) ...[
              const SizedBox(height: 24),
              _ResultCard(verdict: v, colours: _colours(v.band)),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final Verdict verdict;
  final (Color, Color) colours;
  const _ResultCard({required this.verdict, required this.colours});

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF1A1A1A);
    const body = TextStyle(fontSize: 20, height: 1.4, color: ink);
    final (fill, border) = colours;
    final actions = [...verdict.actions]
      ..sort((a, b) => a.priority.compareTo(b.priority));
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: fill,
          border: Border.all(color: border, width: 3),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('PROTOTYPE · demo check',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, color: border)),
            const SizedBox(height: 8),
            Text(verdict.headline,
                style: const TextStyle(
                    fontSize: 28, fontWeight: FontWeight.w800, color: ink)),
            const SizedBox(height: 12),
            for (final r in verdict.reasons.take(3)) Text('• $r', style: body),
            const SizedBox(height: 16),
            const Text('What to do',
                style: TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 4),
            Text(
                actions.isEmpty
                    ? 'Check with them using a number or app you find yourself.'
                    : actions.first.plain,
                style: body),
            if (verdict.teachBack != null) ...[
              const SizedBox(height: 16),
              Text(verdict.teachBack!,
                  style: const TextStyle(fontSize: 18, height: 1.4, color: ink)),
            ],
          ],
        ),
      ),
    );
  }
}

class _DemoBanner extends StatelessWidget {
  const _DemoBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFE8EEF7),
        border: Border.all(color: const Color(0xFF2F4A73), width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Text(
        'PROTOTYPE: a made-up example message. Pausentry checks it on this '
        'phone with simple rules. It does not read your messages.',
        style: TextStyle(fontSize: 18, height: 1.4, color: Color(0xFF1A1A1A)),
      ),
    );
  }
}
