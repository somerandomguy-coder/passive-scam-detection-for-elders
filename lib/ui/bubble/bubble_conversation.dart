// UX experiment "A friend in a bubble": what the friend says.
//
// Deterministic, no LLM. Every sentence is either an engine sentence that
// came with the warning (headline, reasons, action, "already acted" steps)
// or a template from assets/data/templates/en-AU.yaml (the same chip
// answers the chat uses). Never the message text, never a phone number or
// link that isn't already in the engine's (directory-sourced) action.
import '../../chat/templates.dart';
import '../../engine/models.dart';
import '../band_style.dart';
import '../message_checks/message_checks_api.dart';
import 'bubble_api.dart';

/// The reply chips. Labels are short so they fit a small panel.
enum BubbleReply {
  why('Why?', 'why_scam'),
  couldBeReal('Could it be real?', 'could_be_real'),
  alreadyReplied('I already replied or paid', 'already_did_it');

  final String label;
  final String chipId;
  const BubbleReply(this.label, this.chipId);
}

/// One chat line: from Pausentry (with a band colour) or from you.
class BubbleLine {
  final bool fromYou;
  final String? title;
  final List<String> paragraphs;
  final List<String> steps;

  /// The band this line is about. Null for your lines and the practice.
  final Band? band;

  const BubbleLine({
    this.fromYou = false,
    this.title,
    this.paragraphs = const [],
    this.steps = const [],
    this.band,
  });

  /// What "Read aloud" says for this line.
  String get spoken => [
    ?title,
    ...paragraphs,
    for (final (i, s) in steps.indexed) 'Step ${i + 1}. $s',
  ].join(' ');
}

class BubbleConversation {
  final BubbleContent content;
  final Templates templates;
  final List<BubbleLine> lines = [];
  final Set<BubbleReply> _used = {};

  /// The band right now. "I already replied or paid" raises it to PROTECT;
  /// nothing here ever lowers it.
  Band band;

  /// The user said they already acted (passed on to the full check).
  bool acted = false;

  static const _fallbackAction =
      'Check it yourself using a number or app you already know.';

  BubbleConversation(this.content, this.templates)
    : band = content.practice
          ? Band.check
          : BandStyle.bandFromWire(content.alert!.band) {
    lines.add(_opening());
    if (content.alert?.acted == true) reply(BubbleReply.alreadyReplied);
  }

  OpenPayload get _a => content.alert!;

  String get _action => _a.action ?? _fallbackAction;

  /// Replies the user hasn't tapped yet. None for the practice bubble.
  List<BubbleReply> get replies => content.practice
      ? const []
      : [
          for (final r in BubbleReply.values)
            if (!_used.contains(r) &&
                // After "I already replied", "Could it be real?" no longer helps.
                !(acted && r == BubbleReply.couldBeReal))
              r,
        ];

  /// The newest thing Pausentry said.
  BubbleLine get lastFromPausentry => lines.lastWhere((l) => !l.fromYou);

  BubbleLine _opening() {
    if (content.practice) {
      return const BubbleLine(
        title: "Hi, I'm Pausentry.",
        paragraphs: [
          'This is a practice. Nothing is wrong.',
          'When a message looks like a scam, I pop up here, like a friend '
              'tapping you on the shoulder.',
          'Tap me to see why and what to do.',
        ],
      );
    }
    final app = _a.appLabel ?? 'a messaging app';
    return BubbleLine(
      band: band,
      title: _a.headline,
      paragraphs: [
        'About a new message in $app.',
        if (_a.reasons.isNotEmpty) 'Why: ${_sentence(_a.reasons.first)}',
        'What to do: ${_sentence(_action)}',
      ],
    );
  }

  /// The user tapped [r]: add their line and Pausentry's answer.
  void reply(BubbleReply r) {
    if (content.practice || _used.contains(r)) return;
    _used.add(r);
    lines.add(BubbleLine(fromYou: true, paragraphs: [r.label]));
    switch (r) {
      case BubbleReply.why:
      case BubbleReply.couldBeReal:
        lines.add(
          BubbleLine(band: band, paragraphs: [_chipAnswer(r.chipId, _action)]),
        );
      case BubbleReply.alreadyReplied:
        acted = true;
        band = maxBand(band, Band.protect); // consequence beats wording
        final steps = _a.actedSteps.isNotEmpty ? _a.actedSteps : [_action];
        lines.add(
          BubbleLine(
            band: band,
            title: _a.actedHeadline ?? "Let's protect you now.",
            // The template's kind words; the steps follow as a list.
            paragraphs: [_chipAnswer(r.chipId, '')],
            steps: steps,
          ),
        );
    }
  }

  /// The chip's template for this band, filled with engine sentences.
  String _chipAnswer(String chipId, String action) {
    final chip = templates.chipById(chipId);
    final template =
        chip?.answers[band.wire] ?? chip?.answers['default'] ?? '{action}';
    final reasons = _a.reasons.map(_sentence).join(' ');
    return Templates.fill(template, {
      'action': action,
      'reasons': reasons,
    }).replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _sentence(String s) {
    final t = s.trim();
    if (t.isEmpty) return t;
    return RegExp(r'[.!?]$').hasMatch(t) ? t : '$t.';
  }
}
