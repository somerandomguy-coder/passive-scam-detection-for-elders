// One-button Home (UX experiment "Shazam for scams"): one giant
// "Is this a scam?" button, one small "Paste a message instead" link, and a
// small "More" menu for everything else.
import 'package:flutter/material.dart';

import '../band_style.dart';
import 'pulse_circle.dart';

/// An entry in the small "More" menu.
class MoreItem {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  const MoreItem(this.icon, this.title, this.onTap);
}

class OneButtonHome extends StatelessWidget {
  final VoidCallback onBigButton;
  final VoidCallback onPaste;
  final List<MoreItem> more;

  /// Shown under the button only when it has something to say (for
  /// example "message checks are on").
  final Widget? footer;
  final bool animate;

  const OneButtonHome({
    super.key,
    required this.onBigButton,
    required this.onPaste,
    this.more = const [],
    this.footer,
    this.animate = true,
  });

  void _openMore(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          for (final m in more)
            ListTile(
              minTileHeight: 64,
              leading: Icon(m.icon, size: 30, color: kInk),
              title: Text(
                m.title,
                style: const TextStyle(fontSize: 20, color: kInk),
              ),
              onTap: () {
                Navigator.of(sheet).pop();
                m.onTap();
              },
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pausentry'),
        actions: [
          if (more.isNotEmpty)
            TextButton.icon(
              onPressed: () => _openMore(context),
              icon: const Icon(Icons.more_horiz, size: 28),
              label: const Text('More', style: TextStyle(fontSize: 20)),
              style: TextButton.styleFrom(
                minimumSize: const Size(88, 56),
                foregroundColor: kInk,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'PROTOTYPE',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: Color(0xFF55717A),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'A second opinion before you act.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, height: 1.3, color: kInk),
                ),
                const SizedBox(height: 16),
                PulseCircle(
                  label: 'Is this a scam?',
                  onPressed: onBigButton,
                  animate: animate,
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: onPaste,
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
                if (footer != null) ...[const SizedBox(height: 16), footer!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
