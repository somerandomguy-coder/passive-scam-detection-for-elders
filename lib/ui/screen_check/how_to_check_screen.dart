// What the giant button does in the app.
//
// DECISION: Pausentry can't look at the message from inside itself: the
// screen would only show Pausentry. So the big button teaches the real
// one-tap path (check from the messaging app itself) and sets it up in one
// tap: a quiet "Check my screen" button in the notification shade, plus
// Android's own "Add tile?" prompt. Then "Got it" takes the user back out.
import 'package:flutter/material.dart';

import '../band_style.dart';
import 'pulse_circle.dart';
import 'screen_check_api.dart';

class HowToCheckScreen extends StatefulWidget {
  final ScreenCheckApi api;
  final VoidCallback onPaste;
  const HowToCheckScreen({super.key, required this.api, required this.onPaste});

  @override
  State<HowToCheckScreen> createState() => _HowToCheckScreenState();
}

class _HowToCheckScreenState extends State<HowToCheckScreen> {
  ScreenSetup? _setup;
  bool _busy = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    widget.api.getSetup().then((s) {
      if (mounted) setState(() => _setup = s);
    });
  }

  /// One tap: the notification button, then (Android 13+) Android's own
  /// "Add tile?" prompt as a second, optional way in.
  Future<void> _turnOnHelper() async {
    setState(() {
      _busy = true;
      _note = null;
    });
    var s = await widget.api.setHelper(true);
    if (s.helperOn && s.canAddTile && !s.tileAdded) {
      await widget.api.addTile();
      s = await widget.api.getSetup();
    }
    if (!mounted) return;
    setState(() {
      _setup = s;
      _busy = false;
      _note = s.helperOn
          ? null
          : 'Your phone did not let Pausentry show the button. You can '
                'allow notifications for Pausentry in Settings.';
    });
  }

  Future<void> _addTile() async {
    setState(() => _busy = true);
    final r = await widget.api.addTile();
    final s = await widget.api.getSetup();
    if (!mounted) return;
    setState(() {
      _setup = s;
      _busy = false;
      _note = r == 'added' || r == 'already'
          ? null
          : 'The tile was not added. That is fine: the button in your '
                'notifications does the same thing.';
    });
  }

  Future<void> _removeHelper() async {
    final s = await widget.api.setHelper(false);
    if (mounted) setState(() => _setup = s);
  }

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(fontSize: 20, height: 1.4, color: kInk);
    final s = _setup;
    return Scaffold(
      appBar: AppBar(title: const Text('Is this a scam?')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const Text(
              'Check a message right where you read it',
              style: TextStyle(
                fontSize: 26,
                height: 1.25,
                fontWeight: FontWeight.w800,
                color: kInk,
              ),
            ),
            const SizedBox(height: 8),
            const Text('You do not need to copy anything.', style: body),
            const SizedBox(height: 20),
            const _Step(1, 'Open the message you are not sure about.'),
            const _Step(2, 'Swipe down from the top of the screen.'),
            const _Step(
              3,
              'Tap "Check my screen". Or tap the "Is this a scam?" tile.',
            ),
            const _Step(
              4,
              'Your phone asks if Pausentry can see your screen. Tap '
              '"Start". We look once, then stop.',
            ),
            const SizedBox(height: 4),
            const Text(
              'What we see stays on this phone. It is not saved or sent.',
              style: body,
            ),
            const SizedBox(height: 24),
            if (s == null)
              const SizedBox(height: 56)
            else if (!s.supported)
              const Text(
                'This works on Android phones. On this device, paste the '
                'message instead.',
                style: body,
              )
            else ...[
              if (!s.helperOn)
                SizedBox(
                  height: 72,
                  child: FilledButton(
                    onPressed: _busy ? null : _turnOnHelper,
                    style: FilledButton.styleFrom(backgroundColor: kButtonTeal),
                    child: const Text(
                      'Set it up for me',
                      style: TextStyle(fontSize: 22),
                    ),
                  ),
                )
              else ...[
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.check_circle, size: 30, color: kButtonTeal),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'The "Check my screen" button is in your '
                        'notifications.',
                        style: body,
                      ),
                    ),
                  ],
                ),
                if (s.canAddTile && !s.tileAdded) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 56,
                    child: OutlinedButton(
                      onPressed: _busy ? null : _addTile,
                      child: const Text(
                        'Also add an "Is this a scam?" tile',
                        style: TextStyle(fontSize: 20),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  height: 72,
                  child: FilledButton(
                    onPressed: widget.api.leaveApp,
                    style: FilledButton.styleFrom(backgroundColor: kButtonTeal),
                    child: const Text(
                      'Got it, take me back',
                      style: TextStyle(fontSize: 22),
                    ),
                  ),
                ),
              ],
              if (_note != null) ...[
                const SizedBox(height: 12),
                Text(_note!, style: body),
              ],
            ],
            const SizedBox(height: 16),
            Center(
              child: TextButton(
                onPressed: widget.onPaste,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 56),
                  foregroundColor: kButtonTeal,
                ),
                child: const Text(
                  'Paste a message instead',
                  style: TextStyle(
                    fontSize: 20,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
            if (s != null && s.helperOn)
              Center(
                child: TextButton(
                  onPressed: _removeHelper,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 56),
                    foregroundColor: kInk,
                  ),
                  child: const Text(
                    'Take the button out of my notifications',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String text;
  const _Step(this.n, this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: kButtonTeal,
            foregroundColor: Colors.white,
            child: Text(
              '$n',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 20, height: 1.4, color: kInk),
            ),
          ),
        ],
      ),
    );
  }
}
