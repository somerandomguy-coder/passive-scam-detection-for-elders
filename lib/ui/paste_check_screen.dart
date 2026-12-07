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
import 'inputs_api.dart';
import 'verdict_card.dart';

class PasteCheckScreen extends StatefulWidget {
  final Future<PausentryEngine> engine;

  /// Set when opened from a "couldn't read this message" reminder.
  final String? fromApp;

  /// Screenshot reading. Null hides the button (desktop, tests).
  final InputsApi? inputs;

  /// Text shared or selected in another app: filled in and checked at once.
  final String? initialText;

  /// Where the check runs, for the privacy line ("this device" on web).
  final String device;
  const PasteCheckScreen({
    super.key,
    required this.engine,
    this.fromApp,
    this.inputs,
    this.initialText,
    this.device = 'this phone',
  });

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
    final t = widget.initialText?.trim();
    if (t != null && t.isNotEmpty) {
      _text.text = t;
      // No extra tap: the user already chose "Check with Pausentry".
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }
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

  String? _note;
  bool _reading = false;

  /// The user picks a screenshot; its text is read on the phone and put in
  /// the box, so they can see and fix it before checking.
  Future<void> _readScreenshot() async {
    setState(() {
      _reading = true;
      _note = null;
    });
    String? text;
    String? note;
    try {
      text = await widget.inputs!.readScreenshot();
      if (text != null && text.trim().isEmpty) {
        note = "We couldn't find any words in that picture. Try another one.";
      }
    } catch (_) {
      note =
          "We couldn't read that picture. Try another one, or paste the "
          'message instead.';
    }
    if (!mounted) return;
    setState(() {
      _reading = false;
      _note = note;
    });
    if (text != null && text.trim().isNotEmpty) _text.text = text.trim();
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
              // Screenshots only where they can be read (not on web).
              widget.fromApp == null
                  ? (widget.inputs == null
                        ? 'Paste or type the message you are not sure about.'
                        : 'Paste the message you are not sure about, or pick a '
                              'screenshot of it.')
                  : 'We could not read your new ${widget.fromApp} message. '
                        'Copy it from ${widget.fromApp} and paste it here'
                        '${widget.inputs == null ? '.' : ', or take a screenshot of it and pick it here.'}',
              style: body,
            ),
            const SizedBox(height: 8),
            Text(
              'It stays on ${widget.device} and is not saved.',
              style: const TextStyle(fontSize: 18, height: 1.4, color: kInk),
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
            if (widget.inputs != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: _reading ? null : _readScreenshot,
                  icon: const Icon(Icons.image_search),
                  label: Text(
                    _reading ? 'Reading the picture…' : 'Read a screenshot',
                    style: const TextStyle(fontSize: 20),
                  ),
                ),
              ),
            ],
            if (_note != null) ...[
              const SizedBox(height: 12),
              Text(_note!, style: body),
            ],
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
