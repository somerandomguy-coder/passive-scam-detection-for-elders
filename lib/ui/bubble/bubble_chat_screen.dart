// UX experiment "A friend in a bubble": the small chat panel that opens when
// the user taps Pausentry's bubble (Android Bubbles API, BubbleActivity.kt).
//
// It feels like a calm friend tapping you on the shoulder: one headline, one
// reason, one thing to do, then a few big reply chips. All answers are
// deterministic (engine sentences + templates). No LLM, no network.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../chat/templates.dart';
import '../band_style.dart';
import 'bubble_api.dart';
import 'bubble_conversation.dart';

const _templatesAsset = 'assets/data/templates/en-AU.yaml';
const _teal = Color(0xFF0F4C5C);
const _body = TextStyle(fontSize: 20, height: 1.4, color: kInk);

/// Root widget of the `bubbleMain` Dart entrypoint.
class BubbleApp extends StatelessWidget {
  final BubbleApi api;
  final Future<Templates> templates;
  const BubbleApp({super.key, required this.api, required this.templates});

  static Future<Templates> loadTemplates() async =>
      Templates.fromYaml(await rootBundle.loadString(_templatesAsset));

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Pausentry',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: _teal,
      scaffoldBackgroundColor: const Color(0xFFF7F8FA),
    ),
    home: FutureBuilder<Templates>(
      future: templates,
      builder: (_, snap) => snap.hasData
          ? BubbleChatScreen(api: api, templates: snap.data!)
          : const Scaffold(body: Center(child: CircularProgressIndicator())),
    ),
  );
}

class BubbleChatScreen extends StatefulWidget {
  final BubbleApi api;
  final Templates templates;
  const BubbleChatScreen({
    super.key,
    required this.api,
    required this.templates,
  });

  @override
  State<BubbleChatScreen> createState() => _BubbleChatScreenState();
}

class _BubbleChatScreenState extends State<BubbleChatScreen> {
  BubbleConversation? _chat;
  bool _loading = true;
  bool _speaking = false;
  final _lastKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    widget.api.setHandlers(
      onContent: _show,
      onSpeechDone: () {
        if (mounted) setState(() => _speaking = false);
      },
    );
    widget.api.getContent().then(_show, onError: (_) => _show(null));
  }

  void _show(BubbleContent? c) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _speaking = false;
      _chat = c == null ? null : BubbleConversation(c, widget.templates);
    });
  }

  void _reply(BubbleReply r) {
    setState(() => _chat!.reply(r));
    _stopSpeaking();
    // Bring Pausentry's answer into view (the panel is small).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _lastKey.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0,
          duration: const Duration(milliseconds: 250),
        );
      }
    });
  }

  Future<void> _toggleSpeech() async {
    final chat = _chat;
    if (chat == null) return;
    if (_speaking) return _stopSpeaking();
    setState(() => _speaking = true);
    try {
      await widget.api.speak(chat.lastFromPausentry.spoken);
    } catch (_) {
      if (mounted) setState(() => _speaking = false);
    }
  }

  void _stopSpeaking() {
    if (!_speaking) return;
    setState(() => _speaking = false);
    widget.api.stopSpeaking().catchError((_) {});
  }

  Future<void> _call(Future<void> Function() f) async {
    _stopSpeaking();
    try {
      await f();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final chat = _chat;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              speaking: _speaking,
              onReadAloud: chat == null ? null : _toggleSpeech,
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : chat == null
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Open Pausentry to see this warning.',
                        style: _body,
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                      children: [
                        for (final (i, line) in chat.lines.indexed)
                          _LineBubble(
                            key: i == chat.lines.length - 1 ? _lastKey : null,
                            line: line,
                          ),
                        if (chat.replies.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final r in chat.replies)
                                OutlinedButton(
                                  onPressed: () => _reply(r),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(56, 56),
                                    foregroundColor: _teal,
                                    side: const BorderSide(
                                      color: _teal,
                                      width: 2,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(28),
                                    ),
                                  ),
                                  child: Text(
                                    r.label,
                                    style: const TextStyle(fontSize: 20),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _call(widget.api.done),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                        backgroundColor: _teal,
                      ),
                      child: const Text('Got it', style: TextStyle(fontSize: 20)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _call(
                        () => widget.api.openFullCheck(
                          acted: chat?.acted ?? false,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                        foregroundColor: _teal,
                      ),
                      child: const Text(
                        'Open Pausentry',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 20),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final bool speaking;
  final VoidCallback? onReadAloud;
  const _Header({required this.speaking, required this.onReadAloud});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
    child: Row(
      children: [
        const CircleAvatar(
          radius: 22,
          backgroundColor: _teal,
          child: Icon(Icons.shield_outlined, color: Colors.white, size: 26),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pausentry',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
              Text(
                'Trial · checked on this phone',
                style: TextStyle(fontSize: 16, color: Color(0xFF444444)),
              ),
            ],
          ),
        ),
        TextButton.icon(
          onPressed: onReadAloud,
          style: TextButton.styleFrom(
            minimumSize: const Size(56, 56),
            foregroundColor: _teal,
          ),
          icon: Icon(speaking ? Icons.stop_circle_outlined : Icons.volume_up),
          label: Text(
            speaking ? 'Stop' : 'Read aloud',
            style: const TextStyle(fontSize: 20),
          ),
        ),
      ],
    ),
  );
}

class _LineBubble extends StatelessWidget {
  final BubbleLine line;
  const _LineBubble({super.key, required this.line});

  @override
  Widget build(BuildContext context) {
    if (line.fromYou) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(left: 48, bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: Color(0xFF1F4E79),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(
            line.paragraphs.join(' '),
            style: const TextStyle(fontSize: 20, color: Colors.white),
          ),
        ),
      );
    }
    final band = line.band;
    // The practice isn't a verdict: a calm blue, not a band colour.
    final style = band == null
        ? const BandStyle(Color(0xFFE3EEF9), Color(0xFF1F4E79))
        : BandStyle.of(band);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(right: 24, bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: style.fill,
          border: Border.all(color: style.border, width: 2),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(4),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (line.title != null) ...[
              Text(
                line.title!,
                style: const TextStyle(
                  fontSize: 22,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
              const SizedBox(height: 6),
            ],
            for (final p in line.paragraphs)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(p, style: _body),
              ),
            for (final (i, s) in line.steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('${i + 1}. $s', style: _body),
              ),
          ],
        ),
      ),
    );
  }
}
