// Set-and-forget wording: the Home "Today: ..." line and the evening summary.
// Reads assets/data/templates/daily_summary.en-AU.json, the same file the
// Android side (DailySummary.kt) uses, so both say exactly the same thing.
// Counts only; never a message, sender or link. Never says "safe".
import 'dart:convert';

import '../message_checks/message_checks_api.dart';

class DailySummaryCopy {
  static const asset = 'assets/data/templates/daily_summary.en-AU.json';

  final Map<String, String> home;
  final Map<String, String> summary;
  const DailySummaryCopy(this.home, this.summary);

  factory DailySummaryCopy.fromJson(String json) {
    final root = jsonDecode(json) as Map<String, dynamic>;
    Map<String, String> section(String k) => {
      for (final e in (root[k] as Map<String, dynamic>).entries)
        e.key: '${e.value}',
    };
    return DailySummaryCopy(section('home'), section('summary'));
  }

  static String _count(Map<String, String> c, String base, int n,
      {bool withNone = false}) {
    if (withNone && n == 0) return c['${base}_none']!;
    return (n == 1 ? c['${base}_one']! : c['${base}_many']!)
        .replaceAll('{n}', '$n');
  }

  /// "Today: 14 messages checked · 1 warning".
  String homeLine(TodayCounts t) =>
      '${home['prefix']}'
      '${_count(home, 'checked', t.checked, withNone: true)} · '
      '${_count(home, 'warnings', t.warnings, withNone: true)}';

  /// The "check these yourself" line for hidden messages, or null.
  String? homeUnreadable(TodayCounts t) =>
      t.unreadable == 0 ? null : _count(home, 'unreadable', t.unreadable);

  /// The evening notification's title and body. Mirrors DailySummary.text().
  (String, String) summaryFor(TodayCounts t, {required bool paused}) {
    final c = summary;
    final lines = <String>[];
    if (paused) {
      if (t.checked > 0) lines.add(_count(c, 'checked', t.checked));
      lines.add(c['paused']!);
      if (t.unreadable > 0) lines.add(_count(c, 'unreadable', t.unreadable));
      return (c['title_paused']!, lines.join(' '));
    }
    if (t.checked == 0 && t.unreadable == 0) {
      lines.add(c['none_checked']!);
    } else {
      if (t.checked > 0) lines.add(_count(c, 'checked', t.checked));
      if (t.warnings == 0) {
        if (t.checked > 0) lines.add(c['quiet']!);
      } else {
        if (t.stop > 0) lines.add(_count(c, 'stop', t.stop));
        if (t.check > 0) lines.add(_count(c, 'check', t.check));
        lines.add(c['after_warning']!);
      }
      if (t.unreadable > 0) lines.add(_count(c, 'unreadable', t.unreadable));
    }
    return (c['title']!, lines.join(' '));
  }
}
