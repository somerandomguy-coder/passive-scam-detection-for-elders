// The verdict card: band colour, headline, up to 3 reasons, one next step,
// and a tip. Shows ONLY engine/template sentences, never message text.
import 'package:flutter/material.dart';

import '../engine/models.dart';
import 'band_style.dart';

class VerdictCard extends StatelessWidget {
  final Verdict verdict;

  /// Small label above the headline, e.g. "PROTOTYPE · demo check".
  final String label;
  const VerdictCard({super.key, required this.verdict, required this.label});

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(fontSize: 20, height: 1.4, color: kInk);
    final style = BandStyle.of(verdict.band);
    final actions = [...verdict.actions]
      ..sort((a, b) => a.priority.compareTo(b.priority));
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: style.fill,
          border: Border.all(color: style.border, width: 3),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: style.border,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              verdict.headline,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: kInk,
              ),
            ),
            const SizedBox(height: 12),
            for (final r in verdict.reasons.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $r', style: body),
              ),
            const SizedBox(height: 12),
            const Text(
              'What to do',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: kInk,
              ),
            ),
            const SizedBox(height: 4),
            if (actions.isEmpty)
              const Text(
                'Check with them using a number or app you find yourself.',
                style: body,
              )
            else if (verdict.band == Band.protect)
              // Already acted: the top steps, in order.
              for (final (i, a) in actions.take(3).indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('${i + 1}. ${a.plain}', style: body),
                )
            else
              Text(actions.first.plain, style: body),
            if (verdict.teachBack != null) ...[
              const SizedBox(height: 16),
              Text(
                verdict.teachBack!,
                style: const TextStyle(fontSize: 18, height: 1.4, color: kInk),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
