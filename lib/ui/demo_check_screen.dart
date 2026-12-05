// DEMO ONLY. Owner of lib/ui: Builder C (karlie). Added by nam (B) for the
// 10-minute Android demo; C's real screens replace this.
//
// A preloaded example message → tap "Check this message" → a plain-English
// warning card with one next step. The result is SIMULATED and labelled so.
// No SMS reading, no notifications, no network, no new packages.
// The example shows no message-supplied link or phone number (AGENTS.md
// rule 3): they are replaced with [link removed] / [overseas number].
import 'package:flutter/material.dart';

class DemoCheckScreen extends StatefulWidget {
  const DemoCheckScreen({super.key});

  @override
  State<DemoCheckScreen> createState() => _DemoCheckScreenState();
}

class _DemoCheckScreenState extends State<DemoCheckScreen> {
  bool _checked = false;

  static const _example = 'From: [overseas number]\n\n'
      'CommBank: Your account is SUSPENDED due to unusual activity. '
      'Verify within 2 hrs to avoid permanent closure: [link removed]';

  // STOP band colours: orange, never green. Dark text on light orange for
  // WCAG AA contrast.
  static const _stopBorder = Color(0xFFB34700);
  static const _stopFill = Color(0xFFFFE8D6);
  static const _ink = Color(0xFF1A1A1A);

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(fontSize: 20, height: 1.4, color: _ink);
    return Scaffold(
      appBar: AppBar(title: const Text('Demo check')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _DemoBanner(),
            const SizedBox(height: 20),
            const Text('Example message',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(_example, style: body),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 64, // tap target ≥ 56dp
              child: FilledButton(
                onPressed: () => setState(() => _checked = true),
                child: const Text('Check this message',
                    style: TextStyle(fontSize: 22)),
              ),
            ),
            if (_checked) ...[
              const SizedBox(height: 24),
              Semantics(
                container: true,
                label: 'Demo result. Simulated check.',
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: _stopFill,
                    border: Border.all(color: _stopBorder, width: 3),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('DEMO RESULT · simulated check',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _stopBorder)),
                      SizedBox(height: 8),
                      Text('STOP. This looks like a scam.',
                          style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: _ink)),
                      SizedBox(height: 12),
                      Text('• The link is not CommBank\'s real website.',
                          style: body),
                      Text('• It came from an overseas number, not from CommBank.',
                          style: body),
                      Text('• It tries to rush you ("2 hrs").', style: body),
                      SizedBox(height: 16),
                      Text('What to do',
                          style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: _ink)),
                      SizedBox(height: 4),
                      Text(
                          'Don\'t tap the link. Open your bank app yourself '
                          'to check your account.',
                          style: body),
                      SizedBox(height: 16),
                      Text(
                          'Tip for next time: anyone can pretend to be your '
                          'bank. Contact them yourself, using a number you '
                          'already know.',
                          style: TextStyle(
                              fontSize: 18, height: 1.4, color: _ink)),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DemoBanner extends StatelessWidget {
  const _DemoBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFE8EEF7),
        border: Border.all(color: const Color(0xFF2F4A73), width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Text(
        'DEMO: this is a made-up example and a simulated result. '
        'It does not read your messages.',
        style: TextStyle(fontSize: 18, height: 1.4, color: Color(0xFF1A1A1A)),
      ),
    );
  }
}
