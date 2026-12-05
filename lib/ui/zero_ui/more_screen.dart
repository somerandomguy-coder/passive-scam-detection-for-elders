// Set and forget: everything that isn't the status lives here, one tap
// behind "More". Nothing here is needed day to day.
import 'package:flutter/material.dart';

import '../message_checks/message_checks_controller.dart';
import 'widgets.dart';

class MoreScreen extends StatelessWidget {
  final MessageChecksController controller;
  final VoidCallback onCheckMessage;
  final VoidCallback onCheckCall;
  final VoidCallback onTryExample;
  final VoidCallback onAppsAndPrivacy;
  final VoidCallback? onAllowFullScreen;

  const MoreScreen({
    super.key,
    required this.controller,
    required this.onCheckMessage,
    required this.onCheckCall,
    required this.onTryExample,
    required this.onAppsAndPrivacy,
    this.onAllowFullScreen,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final s = controller.status;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                _Row(
                  icon: Icons.content_paste_search,
                  title: 'Check a message yourself',
                  detail: 'Paste a message or pick a screenshot of it.',
                  onTap: onCheckMessage,
                ),
                _Row(
                  icon: Icons.phone_in_talk_outlined,
                  title: 'Check a phone call',
                  detail: 'Tell us what the caller said. We never listen to '
                      'calls.',
                  onTap: onCheckCall,
                ),
                _Row(
                  icon: Icons.play_circle_outline,
                  title: 'Try an example',
                  detail: 'A made-up message. It does not read your messages.',
                  onTap: onTryExample,
                ),
                _Row(
                  icon: Icons.apps,
                  title: 'Apps and privacy',
                  detail: 'Choose which apps are checked, and what Pausentry '
                      'can see.',
                  onTap: onAppsAndPrivacy,
                ),
                if (s.enabled &&
                    !s.fullScreenAllowed &&
                    onAllowFullScreen != null)
                  _Row(
                    icon: Icons.fullscreen,
                    title: 'Allow big warnings',
                    detail: 'Let a STOP warning fill the screen, even when '
                        'the phone is locked.',
                    onTap: onAllowFullScreen!,
                  ),
                if (s.enabled && s.summaryOn)
                  _Row(
                    icon: Icons.notifications_none,
                    title: 'Show the evening summary now',
                    detail: 'Trial: see what tonight\'s note will say.',
                    onTap: controller.showSummaryNow,
                  ),
                const SizedBox(height: 16),
                if (s.enabled)
                  ZBigButton(
                    label: 'Turn off Pausentry',
                    outlined: true,
                    onPressed: controller.busy
                        ? null
                        : () async {
                            await controller.turnOff();
                            if (context.mounted) Navigator.of(context).pop();
                          },
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
  const _Row({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: zOffBorder, width: 1.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, size: 32, color: zInk),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: zH2),
                      const SizedBox(height: 4),
                      Text(detail, style: zBody),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, size: 28, color: zInk),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
