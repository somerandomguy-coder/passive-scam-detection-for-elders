// DEMO / PROTOTYPE. Owner of lib/ui: Builder C (karlie). Wired by nam for
// the demo sprint; C's real screens replace this.
//
// Pick a made-up example (assets/data/demo/examples.json) → "Check this
// message" → the REAL deterministic engine (rules + offline facts, no LLM, no
// network) → a card with headline, reasons and one next step. Links in the
// example are shown as [link]; the card shows only engine/template sentences.
import 'dart:convert';

import 'package:flutter/material.dart';

import '../engine/engine.dart';
import '../engine/models.dart';
import 'band_style.dart';

class DemoExample {
  final String id;
  final String label;
  final String sender;
  final String text;
  const DemoExample(this.id, this.label, this.sender, this.text);

  /// What the screen shows: links replaced, so no message-supplied URL is
  /// ever displayed (AGENTS.md rule 3).
  String get displayText => text.replaceAll(
      RegExp(r'(https?://\S+|www\.\S+|\b[a-z0-9-]+(\.[a-z0-9-]+)*\.(com|au|help|net|org|info|xyz)(/\S*)?)',
          caseSensitive: false),
      '[link]');

  static List<DemoExample> listFromJson(String source) => [
        for (final e in (jsonDecode(source)['examples'] as List))
          DemoExample('${e['id']}', '${e['label']}', '${e['sender']}',
              '${e['text']}'),
      ];

  static const asset = 'assets/data/demo/examples.json';

  /// Used if the data file can't be read.
  static const fallback = DemoExample(
      'bank_login',
      'Bank login',
      'ANZ Alerts',
      'ANZ: We noticed a sign-in from a new device. Reply with your login ID '
          'and password within 30 minutes or your account will be closed.');
}

class DemoCheckScreen extends StatefulWidget {
  /// The loaded engine (PausentryEngine.load). Created by the caller.
  final Future<PausentryEngine> engine;

  /// Examples to offer. Null = load from [DemoExample.asset].
  final List<DemoExample>? examples;
  const DemoCheckScreen({super.key, required this.engine, this.examples});

  @override
  State<DemoCheckScreen> createState() => _DemoCheckScreenState();
}

class _DemoCheckScreenState extends State<DemoCheckScreen> {
  List<DemoExample> _examples = const [DemoExample.fallback];
  int _selected = 0;
  Verdict? _verdict;
  bool _checking = false;

  DemoExample get _example => _examples[_selected];

  @override
  void initState() {
    super.initState();
    if (widget.examples != null && widget.examples!.isNotEmpty) {
      _examples = widget.examples!;
    } else {
      _loadExamples();
    }
  }

  Future<void> _loadExamples() async {
    try {
      final list = DemoExample.listFromJson(
          await DefaultAssetBundle.of(context).loadString(DemoExample.asset));
      if (mounted && list.isNotEmpty) setState(() => _examples = list);
    } catch (_) {/* keep the built-in fallback */}
  }

  void _select(int i) => setState(() {
        _selected = i;
        _verdict = null;
      });

  Future<void> _check() async {
    setState(() => _checking = true);
    final input = CheckInput(
        modality: Modality.text, channel: Channel.sms, text: _example.text);
    Verdict v;
    try {
      v = await (await widget.engine).check(input);
    } catch (_) {
      // Never lower on error: the plain engine answers CHECK.
      v = await PausentryEngine().check(input);
    }
    if (!mounted) return;
    setState(() {
      _verdict = v;
      _checking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(fontSize: 20, height: 1.4, color: kInk);
    final v = _verdict;
    return Scaffold(
      appBar: AppBar(title: const Text('Demo check')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _DemoBanner(),
            const SizedBox(height: 20),
            const Text('Pick an example',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < _examples.length; i++)
                  ChoiceChip(
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(_examples[i].label,
                          style: const TextStyle(fontSize: 18)),
                    ),
                    selected: i == _selected,
                    onSelected: (_) => _select(i),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('From: ${_example.sender}\n\n${_example.displayText}',
                  style: body),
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
              _ResultCard(verdict: v),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final Verdict verdict;
  const _ResultCard({required this.verdict});

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(fontSize: 20, height: 1.4, color: kInk);
    final style = BandStyle.of(verdict.band);
    final actions = [...verdict.actions]
      ..sort((a, b) => a.priority.compareTo(b.priority));
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: style.fill,
          border: Border.all(color: style.border, width: 3),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('PROTOTYPE · demo check',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: style.border)),
            const SizedBox(height: 8),
            Text(verdict.headline,
                style: const TextStyle(
                    fontSize: 28, fontWeight: FontWeight.w800, color: kInk)),
            const SizedBox(height: 12),
            for (final r in verdict.reasons.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $r', style: body),
              ),
            const SizedBox(height: 12),
            const Text('What to do',
                style: TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w700, color: kInk)),
            const SizedBox(height: 4),
            Text(
                actions.isEmpty
                    ? 'Check with them using a number or app you find yourself.'
                    : actions.first.plain,
                style: body),
            if (verdict.teachBack != null) ...[
              const SizedBox(height: 16),
              Text(verdict.teachBack!,
                  style:
                      const TextStyle(fontSize: 18, height: 1.4, color: kInk)),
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
        'PROTOTYPE: made-up example messages. Pausentry checks them on this '
        'device with simple rules. It does not read your messages.',
        style: TextStyle(fontSize: 18, height: 1.4, color: kInk),
      ),
    );
  }
}
