// Set and forget, part 2: Home is a single calm status page. On or paused,
// one big Pause/Resume button, today's counts (numbers only), the evening
// summary switch, and a small "More" for everything else.
import 'package:flutter/material.dart';

import '../message_checks/message_checks_controller.dart';
import 'daily_summary.dart';
import 'onboarding.dart';
import 'widgets.dart';

/// Chooses what Home shows: welcome, the setup steps, or the status page.
class ZeroUiHome extends StatefulWidget {
  final MessageChecksController controller;
  final Future<DailySummaryCopy> copy;

  /// Opens Android's full-screen warning setting. Null hides that step.
  final VoidCallback? onAllowFullScreen;
  final VoidCallback onMore;

  const ZeroUiHome({
    super.key,
    required this.controller,
    required this.copy,
    required this.onMore,
    this.onAllowFullScreen,
  });

  @override
  State<ZeroUiHome> createState() => _ZeroUiHomeState();
}

class _ZeroUiHomeState extends State<ZeroUiHome> {
  /// True from "Turn on Pausentry" until the person taps Done.
  bool _settingUp = false;
  bool _fullScreenSkipped = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(title: const Text('Pausentry')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            final s = c.status;
            if (!s.enabled) {
              return WelcomeView(
                controller: c,
                onMore: widget.onMore,
                onTurnOn: () {
                  setState(() => _settingUp = true);
                  c.enable();
                },
              );
            }
            if (_settingUp || !s.setUp) {
              return SetupStepsView(
                controller: c,
                onAllowFullScreen: widget.onAllowFullScreen,
                fullScreenSkipped: _fullScreenSkipped,
                onSkipFullScreen: () =>
                    setState(() => _fullScreenSkipped = true),
                onDone: () => setState(() => _settingUp = false),
              );
            }
            return StatusView(
              controller: c,
              copy: widget.copy,
              onMore: widget.onMore,
            );
          },
        ),
      ),
    );
  }
}

class StatusView extends StatelessWidget {
  final MessageChecksController controller;
  final Future<DailySummaryCopy> copy;
  final VoidCallback onMore;

  const StatusView({
    super.key,
    required this.controller,
    required this.copy,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final s = controller.status;
    final paused = s.paused;
    final busy = controller.busy;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: paused ? zOffFill : zOnFill,
              border: Border.all(
                color: paused ? zOffBorder : zOnBorder,
                width: 3,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Icon(
                  paused ? Icons.pause_circle_outline : Icons.shield_outlined,
                  size: 64,
                  color: paused ? zOffBorder : zOnBorder,
                ),
                const SizedBox(height: 12),
                Text(
                  paused
                      ? 'Pausentry is paused'
                      : 'Pausentry is checking your messages',
                  style: zTitle,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  paused
                      ? 'New messages are not being checked, so no warnings '
                            'will pop up.'
                      : 'You don\'t need to open this app. If a message '
                            'looks like a scam, a warning will pop up.',
                  style: zBody,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        ZBigButton(
          label: paused ? 'Resume checking' : 'Pause checking',
          icon: paused ? Icons.play_arrow : Icons.pause,
          outlined: !paused,
          onPressed: busy
              ? null
              : (paused ? controller.resume : controller.pause),
        ),
        const SizedBox(height: 24),
        FutureBuilder<DailySummaryCopy>(
          future: copy,
          builder: (context, snap) {
            final copy = snap.data;
            if (copy == null) return const SizedBox.shrink();
            final hidden = copy.homeUnreadable(s.today);
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: zOffBorder, width: 1.5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(copy.homeLine(s.today), style: zH2),
                  if (hidden != null) ...[
                    const SizedBox(height: 8),
                    Text(hidden, style: zBody),
                  ],
                  const SizedBox(height: 8),
                  const Text(
                    'Only these numbers are kept, for today. Your messages '
                    'are never saved.',
                    style: zBody,
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 72,
          title: const Text('Evening summary', style: zH2),
          subtitle: const Text(
            'Around 6 pm, a short note with today\'s numbers.',
            style: zBody,
          ),
          value: s.summaryOn,
          onChanged: busy ? null : controller.setSummary,
        ),
        if (!s.fullScreenAllowed) ...[
          const SizedBox(height: 8),
          const Text(
            'Big full-screen warnings are off. You can turn them on in More.',
            style: zBody,
          ),
        ],
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: onMore,
          icon: const Icon(Icons.more_horiz, size: 28),
          label: const Text('More', style: TextStyle(fontSize: 22)),
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 56)),
        ),
        const SizedBox(height: 24),
        const ZTrialNote(
          'Trial version. Warnings come from Pausentry\'s checking rules on '
          'this phone. No AI decides.',
        ),
      ],
    );
  }
}
