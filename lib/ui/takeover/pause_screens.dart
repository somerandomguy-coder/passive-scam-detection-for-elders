// UX experiment "The Pause" (ux/takeover).
//
// STOP: the whole screen becomes the warning. A short breath first (a ring
// fills for a few seconds; friction to break the scammer's hurry, not a
// game), then exactly three huge choices.
// PROTECT: "I already replied or paid" → numbered recovery steps, at once.
// CHECK: no takeover. A calmer half-sheet.
//
// Every sentence here is either fixed UI copy or an engine / data-file
// sentence from [AlertContent]. Never the message text, never the LLM.
import 'package:flutter/material.dart';

import '../../engine/models.dart';
import '../band_style.dart';
import 'alert_content.dart';
import 'takeover_api.dart';

/// What the user chose on a warning.
enum PauseChoice { wontReply, askedSomeone, alreadyActed, done }

const _white = Colors.white;

/// The full-screen STOP warning.
class PauseTakeoverScreen extends StatefulWidget {
  final AlertContent content;
  final TakeoverApi api;

  /// How long the breath lasts before the choices appear.
  final Duration pause;

  /// Opened from the notification's "Ask someone I trust" button.
  final bool startAsking;

  /// Called as soon as the user makes any choice (to clear the reminder).
  final ValueChanged<PauseChoice>? onChoice;

  const PauseTakeoverScreen({
    super.key,
    required this.content,
    required this.api,
    this.pause = const Duration(seconds: 5),
    this.startAsking = false,
    this.onChoice,
  });

  @override
  State<PauseTakeoverScreen> createState() => _PauseTakeoverScreenState();
}

class _PauseTakeoverScreenState extends State<PauseTakeoverScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ring = AnimationController(
    vsync: this,
    duration: widget.pause,
  );
  bool _ready = false;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    _ring.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _ready = true);
      }
    });
    if (widget.pause == Duration.zero) {
      _ready = true;
    } else {
      _ring.forward();
    }
    if (widget.startAsking) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
    }
  }

  @override
  void dispose() {
    _ring.dispose();
    widget.api.stopSpeaking();
    super.dispose();
  }

  String get _title =>
      'This ${widget.content.appName} message looks like a scam.';

  String get _spoken =>
      'Stop. $_title ${widget.content.reason} ${widget.content.action} '
      'Take a slow breath. Then choose. '
      "I won't reply. Or, ask someone I trust. Or, I already replied or paid.";

  void _wontReply() {
    widget.onChoice?.call(PauseChoice.wontReply);
    Navigator.of(context).pop(PauseChoice.wontReply);
  }

  Future<void> _ask() async {
    widget.onChoice?.call(PauseChoice.askedSomeone);
    setState(() => _asked = true);
    await widget.api.askSomeone();
  }

  Future<void> _acted() async {
    widget.onChoice?.call(PauseChoice.alreadyActed);
    await widget.api.stopSpeaking();
    if (!mounted) return;
    final nav = Navigator.of(context);
    final r = await nav.push<PauseChoice>(
      MaterialPageRoute(
        builder: (_) =>
            ProtectTakeoverScreen(content: widget.content, api: widget.api),
      ),
    );
    if (r == PauseChoice.done && mounted) nav.pop(PauseChoice.alreadyActed);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.content;
    final bg = BandStyle.of(maxBand(c.band, Band.stop)).border;
    // DECISION: during the breath, Back does nothing (it is only a few
    // seconds, and it is the point of the pause). After it, Back works and
    // leaves the warning without a choice; the quiet reminder stays.
    return PopScope(
      canPop: _ready,
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TopRow(
                  label: c.sourceLabel,
                  onRead: () => widget.api.speak(_spoken),
                ),
                const SizedBox(height: 20),
                Semantics(
                  header: true,
                  child: const Text(
                    'STOP',
                    style: TextStyle(
                      fontSize: 72,
                      height: 1.0,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 4,
                      color: _white,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _title,
                  style: const TextStyle(
                    fontSize: 28,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: _white,
                  ),
                ),
                const SizedBox(height: 16),
                Text(c.reason, style: _bodyOnColour),
                const SizedBox(height: 24),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 400),
                  child: _ready ? _choices() : _breath(),
                ),
                const SizedBox(height: 24),
                // The engine's one next step, under the choices so the
                // choices fit on the first screen.
                Text('Next step: ${c.action}', style: _bodyOnColour),
                const SizedBox(height: 16),
                Text(
                  c.fromEngine
                      ? 'This is a trial. Pausentry checked the message on this '
                            'phone. It did not save the message.'
                      : 'This is a trial. Simple demo rules checked the '
                            'message. Pausentry did not save the message.',
                  style: const TextStyle(
                    fontSize: 18,
                    height: 1.4,
                    color: _white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _breath() => Column(
    key: const ValueKey('breath'),
    children: [
      SizedBox(
        width: 140,
        height: 140,
        child: AnimatedBuilder(
          animation: _ring,
          builder: (_, _) => CircularProgressIndicator(
            value: _ring.value,
            strokeWidth: 12,
            color: _white,
            backgroundColor: _white.withValues(alpha: 0.3),
            semanticsLabel: 'Take a slow breath',
          ),
        ),
      ),
      const SizedBox(height: 20),
      const Text(
        'Take a slow breath.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w800,
          color: _white,
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        'There is no rush. Your choices will show in a moment.',
        textAlign: TextAlign.center,
        style: _bodyOnColour,
      ),
    ],
  );

  Widget _choices() => Semantics(
    key: const ValueKey('choices'),
    liveRegion: true,
    container: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_asked) ...[
          const Text(
            "Good idea. While you wait, don't reply to the message.",
            style: _bodyOnColour,
          ),
          const SizedBox(height: 16),
        ],
        _BigChoice(
          icon: Icons.block,
          label: "I won't reply",
          onPressed: _wontReply,
        ),
        const SizedBox(height: 16),
        _BigChoice(
          icon: Icons.people_outline,
          label: 'Ask someone I trust',
          onPressed: _ask,
        ),
        const SizedBox(height: 16),
        _BigChoice(
          icon: Icons.report_outlined,
          label: 'I already replied or paid',
          outlined: true,
          onPressed: _acted,
        ),
      ],
    ),
  );
}

/// Full-screen PROTECT: the user already acted. No pause; steps at once.
class ProtectTakeoverScreen extends StatefulWidget {
  final AlertContent content;
  final TakeoverApi api;
  final ValueChanged<PauseChoice>? onChoice;

  const ProtectTakeoverScreen({
    super.key,
    required this.content,
    required this.api,
    this.onChoice,
  });

  @override
  State<ProtectTakeoverScreen> createState() => _ProtectTakeoverScreenState();
}

class _ProtectTakeoverScreenState extends State<ProtectTakeoverScreen> {
  @override
  void dispose() {
    widget.api.stopSpeaking();
    super.dispose();
  }

  static const _notYourFault =
      'Many people get caught by scams. It is not your fault.';

  @override
  Widget build(BuildContext context) {
    final c = widget.content;
    final steps = c.actedSteps;
    final hasComfort = steps.any(
      (s) => s.toLowerCase().contains('not your fault'),
    );
    final spoken = [
      c.actedHeadline,
      for (final (i, s) in steps.indexed) 'Step ${i + 1}. $s',
      if (!hasComfort) _notYourFault,
    ].join(' ');
    return Scaffold(
      backgroundColor: BandStyle.of(Band.protect).border,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TopRow(
                label: c.sourceLabel,
                onRead: () => widget.api.speak(spoken),
              ),
              const SizedBox(height: 20),
              Semantics(
                header: true,
                child: Text(
                  c.actedHeadline,
                  style: const TextStyle(
                    fontSize: 34,
                    height: 1.2,
                    fontWeight: FontWeight.w900,
                    color: _white,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text('Do these steps now, in order.', style: _bodyOnColour),
              const SizedBox(height: 16),
              for (final (i, step) in steps.indexed)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i + 1}.',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          step,
                          style: const TextStyle(
                            fontSize: 22,
                            height: 1.35,
                            color: kInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!hasComfort) ...[
                const SizedBox(height: 4),
                const Text(_notYourFault, style: _bodyOnColour),
              ],
              const SizedBox(height: 24),
              _BigChoice(
                icon: Icons.people_outline,
                label: 'Ask someone I trust',
                onPressed: () {
                  widget.onChoice?.call(PauseChoice.askedSomeone);
                  widget.api.askSomeone();
                },
              ),
              const SizedBox(height: 16),
              _BigChoice(
                icon: Icons.check,
                label: 'Done',
                outlined: true,
                onPressed: () {
                  widget.onChoice?.call(PauseChoice.done);
                  Navigator.of(context).pop(PauseChoice.done);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// CHECK: a calmer half-sheet, no takeover and no pause.
class CheckSheet extends StatelessWidget {
  final AlertContent content;
  final TakeoverApi api;
  final ValueChanged<PauseChoice>? onChoice;

  const CheckSheet({
    super.key,
    required this.content,
    required this.api,
    this.onChoice,
  });

  @override
  Widget build(BuildContext context) {
    final c = content;
    final style = BandStyle.of(Band.check);
    const title = 'CHECK before you reply';
    final about = 'About a new message in ${c.appName}.';
    final reasons = c.reasons.take(2).toList();
    const body = TextStyle(fontSize: 20, height: 1.4, color: kInk);
    return Container(
      decoration: BoxDecoration(
        color: style.fill,
        border: Border(top: BorderSide(color: style.border, width: 6)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    c.sourceLabel,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: style.border,
                    ),
                  ),
                  _ReadAloudButton(
                    colour: kInk,
                    onPressed: () => api.speak(
                      [title, about, ...reasons, c.action].join(' '),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Semantics(
                header: true,
                child: const Text(
                  title,
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    color: kInk,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(about, style: body),
              const SizedBox(height: 8),
              for (final r in reasons)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('• $r', style: body),
                ),
              const SizedBox(height: 8),
              Text(c.action, style: body.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 20),
              SizedBox(
                height: 72,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: style.border,
                    foregroundColor: _white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () {
                    onChoice?.call(PauseChoice.wontReply);
                    Navigator.of(context).pop(PauseChoice.wontReply);
                  },
                  child: const Text(
                    "OK. I'll check first",
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 72,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kInk,
                    side: BorderSide(color: style.border, width: 2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () async {
                    onChoice?.call(PauseChoice.alreadyActed);
                    final nav = Navigator.of(context);
                    final r = await nav.push<PauseChoice>(
                      MaterialPageRoute(
                        builder: (_) =>
                            ProtectTakeoverScreen(content: c, api: api),
                      ),
                    );
                    if (r == PauseChoice.done) nav.pop(PauseChoice.done);
                  },
                  child: const Text(
                    'I already replied or paid',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _bodyOnColour = TextStyle(fontSize: 22, height: 1.4, color: _white);

class _TopRow extends StatelessWidget {
  final String label;
  final VoidCallback onRead;
  const _TopRow({required this.label, required this.onRead});

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 8,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: _white,
        ),
      ),
      _ReadAloudButton(colour: _white, onPressed: onRead),
    ],
  );
}

class _ReadAloudButton extends StatelessWidget {
  final Color colour;
  final VoidCallback onPressed;
  const _ReadAloudButton({required this.colour, required this.onPressed});

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: const Icon(Icons.volume_up, size: 28),
    label: const Text('Read aloud', style: TextStyle(fontSize: 20)),
    style: OutlinedButton.styleFrom(
      foregroundColor: colour,
      side: BorderSide(color: colour, width: 2),
      minimumSize: const Size(56, 56),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
  );
}

/// One of the three huge choices.
class _BigChoice extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool outlined;
  const _BigChoice({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final child = Row(
      children: [
        Icon(icon, size: 36),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
    );
    const pad = EdgeInsets.symmetric(horizontal: 20, vertical: 18);
    if (outlined) {
      return OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: _white,
          side: const BorderSide(color: _white, width: 3),
          minimumSize: const Size.fromHeight(88),
          padding: pad,
          shape: shape,
        ),
        child: child,
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: _white,
        foregroundColor: kInk,
        minimumSize: const Size.fromHeight(88),
        padding: pad,
        shape: shape,
      ),
      child: child,
    );
  }
}
