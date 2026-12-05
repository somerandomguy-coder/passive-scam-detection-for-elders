// "Check a message": the user pastes or types a message, and the REAL
// deterministic engine checks it on this device (no LLM, no network).
// The text lives only in this screen's memory: it is never saved, logged or
// sent, and it is cleared when the screen closes. The card shows only
// engine/template sentences, never links or numbers from the message.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/engine.dart';
import '../engine/models.dart';
import 'band_style.dart';
import 'verdict_card.dart';

class PasteCheckScreen extends StatefulWidget {
  final Future<PausentryEngine> engine;

  /// Set when opened from a "couldn't read this message" reminder.
  final String? fromApp;
  const PasteCheckScreen({super.key, required this.engine, this.fromApp});

  @override
  State<PasteCheckScreen> createState() => _PasteCheckScreenState();
}

class _PasteCheckScreenState extends State<PasteCheckScreen> {
  final _text = TextEditingController();
  Verdict? _verdict;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      if (_verdict != null) setState(() => _verdict = null);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text?.trim();
    if (t == null || t.isEmpty || !mounted) return;
    _text.text = t;
  }

  Future<void> _check() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _checking = true);
    final input = CheckInput(
      modality: Modality.text,
      channel: Channel.sms,
      text: text,
    );
    Verdict v;
    try {
      v = await (await widget.engine).check(input);
    } catch (_) {
      v = await PausentryEngine().check(input); // never lower on error: CHECK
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
      appBar: AppBar(title: const Text('Check a message')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              widget.fromApp == null
                  ? 'Copy the message you are not sure about, then paste it here.'
                  : 'We could not read your new ${widget.fromApp} message. '
                        'Copy it from ${widget.fromApp}, then paste it here.',
              style: body,
            ),
            const SizedBox(height: 8),
            const Text(
              'It stays on this phone and is not saved.',
              style: TextStyle(fontSize: 18, height: 1.4, color: kInk),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _text,
              minLines: 4,
              maxLines: 10,
              style: body,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Paste or type the message here',
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 56,
              child: OutlinedButton.icon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste),
                label: const Text('Paste', style: TextStyle(fontSize: 20)),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 64,
              child: ListenableBuilder(
                listenable: _text,
                builder: (_, _) => FilledButton(
                  onPressed: _checking || _text.text.trim().isEmpty
                      ? null
                      : _check,
                  child: Text(
                    _checking ? 'Checking…' : 'Check this message',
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
