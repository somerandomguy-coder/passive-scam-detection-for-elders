// The verdict after "Check my screen" (tile or notification).
//
// The words read from the screen arrive once, in memory, and go to the REAL
// deterministic engine (no LLM, no network). They are never shown back,
// saved, logged or sent, and are dropped when this screen closes. The card
// shows only engine/template sentences, so no link or number from the
// screen is ever shown.
import 'package:flutter/material.dart';

import '../../engine/engine.dart';
import '../../engine/models.dart';
import '../band_style.dart';
import '../verdict_card.dart';
import 'pulse_circle.dart';
import 'screen_check_api.dart';

class ScreenVerdictScreen extends StatefulWidget {
  final Future<PausentryEngine> engine;
  final ScreenCheckApi api;
  final VoidCallback onPaste;
  final bool animate;

  const ScreenVerdictScreen({
    super.key,
    required this.engine,
    required this.api,
    required this.onPaste,
    this.animate = true,
  });

  /// What "Read it to me" says: engine sentences only.
  static String spoken(Verdict v) {
    final actions = [...v.actions]
      ..sort((a, b) => a.priority.compareTo(b.priority));
    return [
      v.headline,
      ...v.reasons.take(3),
      if (actions.isNotEmpty) 'What to do. ${actions.first.plain}',
    ].join(' ');
  }

  @override
  State<ScreenVerdictScreen> createState() => _ScreenVerdictScreenState();
}

class _ScreenVerdictScreenState extends State<ScreenVerdictScreen> {
  /// In memory only, dropped in dispose.
  String? _text;
  ScreenProblem? _problem;
  Verdict? _verdict;
  bool _acted = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void dispose() {
    _text = null;
    widget.api.stopSpeaking();
    super.dispose();
  }

  Future<void> _read() async {
    final r = await widget.api.takeScreenText();
    if (!mounted) return;
    if (r.text == null) {
      setState(() => _problem = r.problem ?? ScreenProblem.noWords);
      return;
    }
    _text = r.text;
    await _check();
  }

  Future<void> _check() async {
    final text = _text;
    if (text == null) return;
    // DECISION: the screen may be any app, so the channel is "unknown"
    // (rules that apply to SMS and chat also apply to unknown).
    final input = CheckInput(
      modality: Modality.text,
      channel: Channel.unknown,
      text: text,
      userAlreadyActed: _acted,
    );
    Verdict v;
    try {
      v = await (await widget.engine).check(input);
    } catch (_) {
      v = await PausentryEngine().check(input); // never lower on error: CHECK
    }
    if (mounted) setState(() => _verdict = v);
  }

  Future<void> _alreadyActed() async {
    widget.api.stopSpeaking();
    setState(() {
      _acted = true;
      _verdict = null;
    });
    await _check();
  }

  Future<void> _done() async {
    widget.api.stopSpeaking();
    if (mounted) Navigator.of(context).pop();
    await widget.api.leaveApp(); // back to the message they were reading
  }

  @override
  Widget build(BuildContext context) {
    final v = _verdict;
    final p = _problem;
    return Scaffold(
      backgroundColor: v == null ? null : BandStyle.of(v.band).fill,
      appBar: AppBar(
        title: const Text('Is this a scam?'),
        backgroundColor: v == null ? null : BandStyle.of(v.band).fill,
      ),
      body: SafeArea(
        child: p != null
            ? _ProblemView(problem: p, onPaste: widget.onPaste, onDone: _done)
            : v == null
            ? _Reading(animate: widget.animate)
            : _result(v),
      ),
    );
  }

  Widget _result(Verdict v) {
    const body = TextStyle(fontSize: 20, height: 1.4, color: kInk);
    final words = _text?.split(RegExp(r'\s+')).length ?? 0;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        VerdictCard(verdict: v, label: 'PROTOTYPE · read from your screen'),
        const SizedBox(height: 12),
        Text(
          'We read about $words words on your screen. They stay on this '
          'phone and are not saved.',
          style: const TextStyle(fontSize: 18, height: 1.4, color: kInk),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 56,
          child: OutlinedButton.icon(
            onPressed: () => widget.api.speak(ScreenVerdictScreen.spoken(v)),
            icon: const Icon(Icons.volume_up, size: 28),
            label: const Text('Read it to me', style: TextStyle(fontSize: 20)),
            style: OutlinedButton.styleFrom(
              foregroundColor: kInk,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        if (!_acted && v.band != Band.protect) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 56,
            child: OutlinedButton(
              onPressed: _alreadyActed,
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                backgroundColor: Colors.white,
              ),
              child: const Text(
                'I already replied or paid',
                style: TextStyle(fontSize: 20),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          height: 64,
          child: FilledButton(
            onPressed: _done,
            style: FilledButton.styleFrom(backgroundColor: kButtonTeal),
            child: const Text('Done', style: TextStyle(fontSize: 22)),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Not the message you meant? Go back to it, then tap "Check my '
          'screen" again.',
          style: body,
        ),
      ],
    );
  }
}

class _Reading extends StatelessWidget {
  final bool animate;
  const _Reading({required this.animate});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PulseCircle(label: 'Checking…', animate: animate, maxSize: 240),
            const SizedBox(height: 16),
            const Text(
              'Reading your screen on this phone.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, height: 1.4, color: kInk),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProblemView extends StatelessWidget {
  final ScreenProblem problem;
  final VoidCallback onPaste;
  final VoidCallback onDone;
  const _ProblemView({
    required this.problem,
    required this.onPaste,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(fontSize: 20, height: 1.4, color: kInk);
    final (title, detail) = switch (problem) {
      ScreenProblem.noWords => (
        'We could not find any words',
        'Some apps, like banking apps, hide their screen. Go back to the '
            'message and try again, or paste it instead.',
      ),
      ScreenProblem.noCapture => (
        'We could not see your screen',
        'Go back to the message and try again. Or paste it instead.',
      ),
      ScreenProblem.nothing => (
        'There is nothing to check yet',
        'Open the message, swipe down from the top, and tap "Check my '
            'screen". Or paste the message instead.',
      ),
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: kInk,
          ),
        ),
        const SizedBox(height: 12),
        Text(detail, style: body),
        const SizedBox(height: 8),
        const Text(
          'If it asks for money, a code or your login, do not act until you '
          'have checked it.',
          style: body,
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 64,
          child: FilledButton(
            onPressed: onPaste,
            style: FilledButton.styleFrom(backgroundColor: kButtonTeal),
            child: const Text(
              'Paste a message instead',
              style: TextStyle(fontSize: 22),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 56,
          child: OutlinedButton(
            onPressed: onDone,
            child: const Text(
              'Go back to the message',
              style: TextStyle(fontSize: 20),
            ),
          ),
        ),
      ],
    );
  }
}
