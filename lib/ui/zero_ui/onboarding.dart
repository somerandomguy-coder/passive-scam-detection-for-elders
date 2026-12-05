// Set and forget, part 1: one screen, one big button, then a step-by-step
// permission walk-through. Each step card shows a tick when Android says it
// is done (checked again whenever the person comes back from Settings).
import 'package:flutter/material.dart';

import '../message_checks/message_checks_controller.dart';
import 'widgets.dart';

/// Before anything is on: what Pausentry does, and one button.
class WelcomeView extends StatelessWidget {
  final MessageChecksController controller;
  final VoidCallback onTurnOn;
  final VoidCallback onMore;
  const WelcomeView({
    super.key,
    required this.controller,
    required this.onTurnOn,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      children: [
        const Icon(Icons.shield_outlined, size: 72, color: zOnBorder),
        const SizedBox(height: 16),
        const Text(
          'A quiet second opinion on your messages',
          style: zTitle,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        const Text(
          'Turn it on once. After that, you don\'t need to open this app. '
          'If a new message looks like a scam, a warning pops up and tells '
          'you what to do.',
          style: zBody,
        ),
        const SizedBox(height: 12),
        const Text(
          'Messages are checked on this phone. They are never saved or sent '
          'anywhere.',
          style: zBody,
        ),
        const SizedBox(height: 28),
        if (controller.supported)
          ZBigButton(
            label: 'Turn on Pausentry',
            icon: Icons.power_settings_new,
            onPressed: controller.busy ? null : onTurnOn,
          )
        else
          const Text(
            'Checking messages works only on Android phones.',
            style: zBody,
          ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed: onMore,
            style: TextButton.styleFrom(minimumSize: const Size(0, 56)),
            child: const Text(
              'More: check a message or a call yourself',
              style: TextStyle(fontSize: 20),
            ),
          ),
        ),
      ],
    );
  }
}

/// The guided walk-through: three big step cards, one at a time.
class SetupStepsView extends StatelessWidget {
  final MessageChecksController controller;
  final VoidCallback? onAllowFullScreen;

  /// The person chose "Skip" on the optional full-screen step.
  final bool fullScreenSkipped;
  final VoidCallback onSkipFullScreen;
  final VoidCallback onDone;

  const SetupStepsView({
    super.key,
    required this.controller,
    required this.onAllowFullScreen,
    required this.fullScreenSkipped,
    required this.onSkipFullScreen,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final s = controller.status;
    final notify = s.notificationsAllowed;
    final access = s.accessGranted;
    final fullDone = s.fullScreenAllowed;
    final requiredDone = notify && access;
    final optionalDone =
        fullDone || fullScreenSkipped || onAllowFullScreen == null;
    final allDone = requiredDone && optionalDone;
    // The highlighted step: the first one not done yet.
    final current = !notify
        ? 1
        : !access
        ? 2
        : !optionalDone
        ? 3
        : 0;
    final busy = controller.busy;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Text(
          allDone ? 'All set' : 'Three quick steps',
          style: zTitle,
        ),
        const SizedBox(height: 8),
        Text(
          allDone
              ? 'Pausentry is now checking your messages.'
              : 'Android asks you to allow each one. We\'ll go one at a time.',
          style: zBody,
        ),
        const SizedBox(height: 20),
        SetupStepCard(
          number: 1,
          title: 'Let Pausentry warn you',
          body:
              'Pausentry needs to show notifications so it can warn you. '
              'Tap the button, then tap Allow. If no box pops up, open '
              'Settings, then Apps, then Pausentry, then Notifications, and '
              'turn them on.',
          done: notify,
          current: current == 1,
          buttonLabel: 'Allow warnings',
          onPressed: busy ? null : controller.allowNotifications,
        ),
        const SizedBox(height: 16),
        SetupStepCard(
          number: 2,
          title: 'Let Pausentry see new messages',
          body:
              'Android will open a Settings page called Notification access. '
              'Find Pausentry, turn it on and tap Allow. Then tap Back to '
              'come here.',
          done: access,
          current: current == 2,
          buttonLabel: 'Open Settings',
          onPressed: controller.openAndroidSettings,
        ),
        if (onAllowFullScreen != null) ...[
          const SizedBox(height: 16),
          SetupStepCard(
            number: 3,
            title: 'Optional: make big warnings',
            body:
                'Let a STOP warning fill the screen, like an alarm, even '
                'when the phone is locked. Find Pausentry, turn it on, then '
                'tap Back.',
            done: fullDone,
            skipped: fullScreenSkipped && !fullDone,
            current: current == 3,
            buttonLabel: 'Allow big warnings',
            onPressed: onAllowFullScreen,
            onSkip: onSkipFullScreen,
          ),
        ],
        const SizedBox(height: 24),
        if (allDone) ...[
          const Text(
            'You can close Pausentry now. You don\'t need to open it again. '
            'Warnings will pop up by themselves.',
            style: zBody,
          ),
          const SizedBox(height: 16),
          ZBigButton(label: 'Done', onPressed: onDone),
        ],
      ],
    );
  }
}

class SetupStepCard extends StatelessWidget {
  final int number;
  final String title;
  final String body;
  final bool done;
  final bool skipped;
  final bool current;
  final String buttonLabel;
  final VoidCallback? onPressed;
  final VoidCallback? onSkip;

  const SetupStepCard({
    super.key,
    required this.number,
    required this.title,
    required this.body,
    required this.done,
    required this.current,
    required this.buttonLabel,
    required this.onPressed,
    this.skipped = false,
    this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final state = done
        ? 'Done'
        : skipped
        ? 'Skipped'
        : current
        ? 'Do this now'
        : 'Next';
    return Semantics(
      container: true,
      label: 'Step $number, $state',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: done ? zOnFill : Colors.white,
          border: Border.all(
            color: current ? zOnBorder : zOffBorder,
            width: current ? 3 : 1.5,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: done ? zOnBorder : zOffFill,
                  child: done
                      ? const Icon(Icons.check, color: Colors.white, size: 28)
                      : Text(
                          '$number',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: zInk,
                          ),
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(title, style: zH2)),
              ],
            ),
            const SizedBox(height: 8),
            Text(done ? 'Done.' : body, style: zBody),
            if (!done && current) ...[
              const SizedBox(height: 12),
              ZBigButton(label: buttonLabel, onPressed: onPressed),
              if (onSkip != null)
                TextButton(
                  onPressed: onSkip,
                  style: TextButton.styleFrom(minimumSize: const Size(0, 56)),
                  child: const Text('Skip', style: TextStyle(fontSize: 20)),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
