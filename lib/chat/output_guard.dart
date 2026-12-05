// Pure Dart: do not import package:flutter here. Owner: Builder B (nam).
//
// Output guard (docs/02-engine-deep-dive.md §6.3). Cheap code that checks
// every LLM reply BEFORE the user sees it. The LLM never decides
// (AGENTS.md rule 2), and the worst case is a correct but stiff template
// answer, never a dangerous one.
import 'dart:async';

import '../engine/facts/phone.dart' show samePhone;
import '../engine/models.dart';
import 'chat_model.dart';
import 'template_chat_model.dart';

class GuardResult {
  final List<String> problems;
  const GuardResult(this.problems);
  bool get ok => problems.isEmpty;
  @override
  String toString() => ok ? 'ok' : problems.join('; ');
}

class OutputGuard {
  final int maxWords;
  final double maxGrade;

  const OutputGuard({this.maxWords = 80, this.maxGrade = 7});

  GuardResult check(String reply, Verdict verdict) {
    final problems = <String>[];
    final text = reply.trim();
    final lower = text.toLowerCase();

    if (text.isEmpty) problems.add('empty');

    // 1. Banned promises. "safe account" is allowed: it names the scam.
    if (RegExp(r'\bsafe(ly|r|st|ty)?\b(?!\s+accounts?\b)').hasMatch(lower)) {
      problems.add('banned word: safe');
    }
    for (final w in _banned) {
      if (lower.contains(w)) problems.add('banned phrase: $w');
    }

    // 2. Contradicting the band.
    if (verdict.band == Band.stop || verdict.band == Band.protect) {
      for (final w in _contradictsStop) {
        if (lower.contains(w)) problems.add('contradicts ${verdict.band.wire}: $w');
      }
    }

    // 2b. Blame or shame (elder-friendly tone; worst on PROTECT).
    for (final w in _blame) {
      if (lower.contains(w)) problems.add('blame: $w');
    }

    // 2c. Telling the user NOT to use the official channel we recommend.
    if (_negatesChannel.hasMatch(lower) &&
        verdict.actions.any((a) => a.channel != null)) {
      problems.add('contradicts recommended action');
    }

    // 3. Phone numbers and web addresses must come from the verdict's
    //    directory channels (AGENTS.md rule 3).
    final allowedPhones = [
      for (final a in verdict.actions)
        if (a.channel?.phone != null) a.channel!.phone!,
    ];
    for (final m in _phoneLike.allMatches(text)) {
      final n = m.group(0)!;
      if (n.replaceAll(RegExp(r'\D'), '').length < 6) continue;
      if (!allowedPhones.any((p) => samePhone(p, n))) {
        problems.add('phone not from directory: $n');
      }
    }
    final allowedHosts = {
      for (final a in verdict.actions)
        if (a.channel?.website != null)
          Uri.tryParse(a.channel!.website!)?.host.replaceFirst('www.', ''),
    }.whereType<String>().toSet();
    for (final m in _urlLike.allMatches(lower)) {
      final host = m.group(0)!
          .replaceFirst(RegExp(r'^https?://'), '')
          .replaceFirst('www.', '')
          .split('/')
          .first;
      if (!allowedHosts.contains(host)) problems.add('web address: $host');
    }

    // 4. Short and easy to read.
    final words = wordCount(text);
    if (words > maxWords) problems.add('too long: $words words');
    final grade = fleschKincaidGrade(text);
    if (words >= 10 && grade > maxGrade) {
      problems.add('reading grade ${grade.toStringAsFixed(1)}');
    }
    return GuardResult(problems);
  }

  static const _banned = [
    '100%', '100 percent', 'guarantee', 'definitely legitimate',
    'definitely real', 'nothing to worry', 'no need to worry',
    'no risk', 'risk-free',
  ];

  static const _contradictsStop = [
    'probably fine', 'probably real', 'probably genuine', 'looks legitimate',
    'looks genuine', 'looks real', 'real message', 'is legitimate',
    'is genuine', 'not a scam', 'go ahead and', 'you can tap', 'you can click',
    'ok to pay', 'okay to pay',
  ];

  static const _blame = [
    'that is bad', "that's bad", 'your fault', 'you should have',
    'you shouldn\'t have', 'should not have', 'careless', 'stupid',
    'silly', 'foolish', 'big mistake', 'you made a mistake',
  ];

  static final _negatesChannel = RegExp(
      r"\b(don't|do not|never|avoid)\s+(open|opening|use|using|call|calling|contact|contacting)\s+(the\s+|your\s+)?(\w+\s+)?(app|bank)\b");

  static final _phoneLike = RegExp(r'\+?\d[\d\s\-()]{4,}\d');
  static final _urlLike = RegExp(
      r'(https?://[^\s]+|www\.[^\s]+|\b[a-z0-9-]+(\.[a-z0-9-]+)*\.(com|net|org|gov|au|help|info|xyz|io|app|co|top|site|online|shop)\b)');
}

/// Wraps an LLM chat model. Buffers its whole reply, checks it, retries once,
/// then falls back to the template answer. Only a passing reply (or the
/// template) is ever streamed to the UI.
class GuardedChatModel implements ChatModel {
  final ChatModel inner;
  final TemplateChatModel fallback;
  final OutputGuard guard;
  final Duration timeout;
  final int retries;

  /// Optional hook for tests and the benchmark (no message text is logged).
  final void Function(GuardResult result, int attempt)? onCheck;

  const GuardedChatModel(
    this.inner,
    this.fallback, {
    this.guard = const OutputGuard(),
    this.timeout = const Duration(seconds: 20),
    this.retries = 1,
    this.onCheck,
  });

  /// The checked reply and whether it came from the LLM.
  Future<({String text, bool fromLlm})> replyText(ChatContext ctx) async {
    for (var attempt = 0; attempt <= retries; attempt++) {
      try {
        final text = (await inner.reply(ctx).join().timeout(timeout)).trim();
        final result = guard.check(text, ctx.verdict);
        onCheck?.call(result, attempt);
        if (result.ok) return (text: text, fromLlm: true);
      } catch (_) {
        onCheck?.call(const GuardResult(['error or timeout']), attempt);
        break; // LLM down or slow: go straight to the template.
      }
    }
    return (text: fallback.answer(ctx), fromLlm: false);
  }

  @override
  Stream<String> reply(ChatContext ctx) async* {
    final r = await replyText(ctx);
    yield* chunkWords(r.text);
  }
}

int wordCount(String s) =>
    RegExp(r"[A-Za-z0-9']+").allMatches(s).length;

/// Flesch-Kincaid grade level with a simple syllable counter.
double fleschKincaidGrade(String text) {
  final words = RegExp(r"[A-Za-z']+").allMatches(text).map((m) => m.group(0)!).toList();
  if (words.isEmpty) return 0;
  final sentences = RegExp(r'[.!?]+(\s|$)').allMatches(text.trim()).length;
  final s = sentences == 0 ? 1 : sentences;
  final syllables = words.fold<int>(0, (n, w) => n + countSyllables(w));
  return 0.39 * (words.length / s) + 11.8 * (syllables / words.length) - 15.59;
}

int countSyllables(String word) {
  var w = word.toLowerCase().replaceAll(RegExp(r"[^a-z]"), '');
  if (w.isEmpty) return 0;
  if (w.length <= 3) return 1;
  w = w.replaceFirst(RegExp(r'(?:[^laeiouy]es|ed|[^laeiouy]e)$'), '');
  w = w.replaceFirst(RegExp(r'^y'), '');
  final groups = RegExp(r'[aeiouy]{1,2}').allMatches(w).length;
  return groups == 0 ? 1 : groups;
}
