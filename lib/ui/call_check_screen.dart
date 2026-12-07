// "Check a phone call" (docs/01 §4, docs/03 step 3).
// We never hear the call (AGENTS.md rule 8). The user tells us what the
// caller said IN THEIR OWN WORDS: by voice (on-device speech-to-text, only
// while they tap Talk) or by typing. The REAL deterministic engine checks
// it. The words live only in this screen's memory: never saved, logged or
// sent, and cleared when the screen closes.
import 'package:flutter/material.dart';

import '../engine/engine.dart';
import '../engine/models.dart';
import 'band_style.dart';
import 'inputs_api.dart';
import 'verdict_card.dart';

class CallCheckScreen extends StatefulWidget {
  final Future<PausentryEngine> engine;
  final InputsApi inputs;

  /// Where the check runs, for the privacy line ("this device" on web).
  final String device;
  const CallCheckScreen({
    super.key,
    required this.engine,
    required this.inputs,
    this.device = 'this phone',
  });

  @override
  State<CallCheckScreen> createState() => _CallCheckScreenState();
}

enum _Mic { idle, starting, listening, thinking }

class _CallCheckScreenState extends State<CallCheckScreen> {
  final _text = TextEditingController();
  CallPhase _phase = CallPhase.after;
  bool _acted = false;
  bool _speech = false;
  _Mic _mic = _Mic.idle;
  String _before = ''; // text already in the box when Talk was tapped
  String? _micNote;
  Verdict? _verdict;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    widget.inputs.speechAvailable().then((ok) {
      if (mounted) setState(() => _speech = ok);
    });
    _text.addListener(() {
      if (_verdict != null) setState(() => _verdict = null);
    });
  }

  @override
  void dispose() {
    widget.inputs.cancelListening();
    _text.dispose();
    super.dispose();
  }

  Future<void> _toggleTalk() async {
    if (_mic != _Mic.idle) {
      await widget.inputs.stopListening();
      return;
    }
    _before = _text.text.trim();
    setState(() {
      _mic = _Mic.starting;
      _micNote = null;
    });
    await widget.inputs.startListening(_onSpeech);
  }

  void _onSpeech(SpeechEvent e) {
    if (!mounted) return;
    setState(() {
      switch (e) {
        case SpeechListening():
          _mic = _Mic.listening;
        case SpeechThinking():
          _mic = _Mic.thinking;
        case SpeechWords(:final text, :final done):
          if (text.isNotEmpty) {
            _text.text = _before.isEmpty ? text : '$_before $text';
          }
          if (done) _mic = _Mic.idle;
        case SpeechFailed(:final code):
          _mic = _Mic.idle;
          _micNote = switch (code) {
            'no_words' =>
              "We didn't catch that. Tap Talk and try again, "
                  'or type it instead.',
            'no_mic' =>
              'Pausentry needs the microphone to hear you. You can '
                  'type instead.',
            _ =>
              "Talking isn't working on this phone right now. "
                  'Please type it instead.',
          };
      }
    });
  }

  Future<void> _check() async {
    final text = _text.text.trim();
    if (text.isEmpty && !_acted) return;
    if (_mic != _Mic.idle) await widget.inputs.stopListening();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => _checking = true);
    final input = CheckInput(
      modality: Modality.call,
      channel: Channel.phoneInbound,
      callPhase: _phase,
      text: text,
      userAlreadyActed: _acted,
    );
    Verdict v;
    try {
      v = await (await widget.engine).check(input);
    } catch (_) {
      v = await PausentryEngine().check(input); // never lower: CHECK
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
    const h2 = TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w700,
      color: kInk,
    );
    final v = _verdict;
    final talking = _mic != _Mic.idle;
    return Scaffold(
      appBar: AppBar(title: const Text('Check a phone call')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _PauseScript(),
            const SizedBox(height: 24),
            const Text('Is the call still going?', style: h2),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (p, label) in [
                  (CallPhase.during, "Yes, I'm on the call"),
                  (CallPhase.after, 'No, it ended'),
                ])
                  ChoiceChip(
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(label, style: const TextStyle(fontSize: 18)),
                    ),
                    selected: _phase == p,
                    onSelected: (_) => setState(() {
                      _phase = p;
                      _verdict = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            const Text('What did the caller say or ask for?', style: h2),
            const SizedBox(height: 4),
            Text(
              _speech
                  ? 'Tap Talk and tell us in your own words. Or type it.'
                  : 'Type it in your own words.',
              style: body,
            ),
            const SizedBox(height: 4),
            Text(
              'We never listen to the call. Your words stay on '
              '${widget.device} and are not saved.',
              style: const TextStyle(fontSize: 18, height: 1.4, color: kInk),
            ),
            const SizedBox(height: 12),
            if (_speech) ...[
              SizedBox(
                height: 72,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: talking ? const Color(0xFFB00020) : null,
                  ),
                  onPressed: _mic == _Mic.starting ? null : _toggleTalk,
                  icon: Icon(talking ? Icons.stop : Icons.mic, size: 32),
                  label: Text(switch (_mic) {
                    _Mic.idle => 'Talk',
                    _Mic.starting => 'Starting…',
                    _Mic.listening => "I'm listening. Tap to stop",
                    _Mic.thinking => 'Writing it down…',
                  }, style: const TextStyle(fontSize: 22)),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_micNote != null) ...[
              Text(_micNote!, style: body),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _text,
              minLines: 3,
              maxLines: 8,
              style: body,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText:
                    'For example: "He said he was from my bank and '
                    'wanted me to move my money."',
                hintMaxLines: 3,
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _acted,
              onChanged: (x) => setState(() {
                _acted = x ?? false;
                _verdict = null;
              }),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'I already paid, gave a code or password, or let them onto '
                'my phone or computer',
                style: body,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 64,
              child: ListenableBuilder(
                listenable: _text,
                builder: (_, _) => FilledButton(
                  onPressed: _checking || (_text.text.trim().isEmpty && !_acted)
                      ? null
                      : _check,
                  child: Text(
                    _checking ? 'Checking…' : 'Check this call',
                    style: const TextStyle(fontSize: 22),
                  ),
                ),
              ),
            ),
            if (v != null) ...[
              const SizedBox(height: 24),
              VerdictCard(verdict: v, label: 'PROTOTYPE · on-device check'),
            ],
          ],
        ),
      ),
    );
  }
}

/// The Pause Script (docs/01 §4): friction first, before any analysis.
class _PauseScript extends StatelessWidget {
  const _PauseScript();

  @override
  Widget build(BuildContext context) {
    final style = BandStyle.of(Band.check);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: style.fill,
        border: Border.all(color: style.border, width: 3),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Still on the call? Say this:',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: kInk,
            ),
          ),
          SizedBox(height: 8),
          Text(
            '"I need to check this. I\'ll call you back."',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: kInk,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Then hang up. A real bank or company will be fine with that.',
            style: TextStyle(fontSize: 20, height: 1.4, color: kInk),
          ),
        ],
      ),
    );
  }
}
